local M = {}
local a = vim.api
function M.ignored(w, opts)
  local b = a.nvim_win_get_buf(w)
  return a.nvim_win_get_config(w).relative ~= ''
    or vim.fn.getcmdwintype() ~= ''
    or opts.ignore.filetype[vim.bo[b].filetype]
    or opts.ignore.buftype[vim.bo[b].buftype]
end
function M.signature()
  return vim.o.columns .. ':' .. vim.o.lines .. ':' .. vim.json.encode(vim.fn.winlayout())
end
function M.snapshot(opts)
  local s = {
    tree = vim.fn.winlayout(),
    signature = M.signature(),
    sizes = {},
    fixed = {},
    bar = {},
    pos = {},
    min = { w = vim.o.winminwidth, h = vim.o.winminheight },
  }
  local function visit(node)
    if node[1] ~= 'leaf' then
      for _, child in ipairs(node[2]) do
        visit(child)
      end
      return
    end
    local w = node[2]
    local skip = M.ignored(w, opts)
    s.sizes[w] = { w = a.nvim_win_get_width(w), h = vim.fn.winheight(w) }
    s.pos[w] = a.nvim_win_get_position(w)
    s.bar[w] = vim.fn.getwininfo(w)[1].winbar
    s.fixed[w] = { w = skip or vim.wo[w].winfixwidth, h = skip or vim.wo[w].winfixheight }
  end
  visit(s.tree)
  return s
end

-- Bounds are outer spans: include winbars and internal separators.
local function measure(node, s, axis, focus, want)
  local kind, id = unpack(node)
  if kind == 'leaf' then
    local bar = axis == 'h' and s.bar[id] or 0
    local size = s.sizes[id][axis] + bar
    local fixed = s.fixed[id][axis]
    local min = fixed and size or math.min(size, s.min[axis] + bar)
    if id == focus and not fixed and want then
      min = math.max(min, want + bar)
    end
    return {
      id = id,
      size = size,
      min = min,
      max = fixed and size or math.huge,
      bar = bar,
    }
  end
  local divides = kind == (axis == 'w' and 'row' or 'col')
  local gap = divides and #id - 1 or 0
  local n = {
    children = {},
    divides = divides,
    size = gap,
    min = gap,
    max = divides and gap or math.huge,
  }
  for _, child in ipairs(id) do
    local c = measure(child, s, axis, focus, want)
    table.insert(n.children, c)
    for _, k in ipairs({ 'size', 'min', 'max' }) do
      if divides then
        n[k] = n[k] + c[k]
      elseif k == 'max' then
        n.max = math.min(n.max, c.max)
      else
        n[k] = math.max(n[k], c[k])
      end
    end
    if c.invalid or c.min > c.max then
      n.invalid = true
    end
  end
  return n
end
-- Shared axes need the largest complete child span, not separate
-- maxima for fixed overhead and flexible leaf count.
local function share(n, x)
  if n.min == n.max then
    return n.min
  end
  if n.id then
    return math.max(n.min, n.bar + x)
  end
  local span = n.divides and #n.children - 1 or 0
  for _, c in ipairs(n.children) do
    local child = share(c, x)
    span = n.divides and span + child or math.max(span, child)
  end
  return math.min(n.max, span)
end
local function allocate(n, size, out, axis)
  if n.id then
    out[n.id][axis] = size - n.bar
    return
  end
  if not n.divides then
    for _, c in ipairs(n.children) do
      allocate(c, size, out, axis)
    end
    return
  end
  local left = size - #n.children + 1
  -- Find an equal per-flexible-leaf span, clamped to branch bounds.
  local lo, hi = 0, size
  for _ = 1, 32 do
    local mid = (lo + hi) / 2
    local total = 0
    for _, c in ipairs(n.children) do
      total = total + share(c, mid)
    end
    if total <= left then
      lo = mid
    else
      hi = mid
    end
  end
  for _, c in ipairs(n.children) do
    c.target = math.floor(share(c, lo) + 1e-6)
    left = left - c.target
  end
  for _, c in ipairs(n.children) do
    if left > 0 and c.target < c.max and share(c, lo) > c.target then
      c.target = c.target + 1
      left = left - 1
    end
    allocate(c, c.target, out, axis)
  end
end
function M.plan(s, focus, axes, want, base)
  local out = vim.deepcopy(base or s.sizes)
  for axis in pairs(axes) do
    local root = measure(s.tree, s, axis)
    allocate(root, root.size, out, axis)
    if focus then
      local lo, hi = out[focus][axis], math.min(root.size, want or root.size)
      while hi > lo do
        local mid = math.ceil((hi + lo) / 2)
        local trial = measure(s.tree, s, axis, focus, mid)
        if trial.invalid or trial.min > math.min(trial.max, trial.size) then
          hi = mid - 1
        else
          lo = mid
        end
      end
      root = measure(s.tree, s, axis, focus, lo)
      allocate(root, root.size, out, axis)
    end
  end
  return out
end
return M
