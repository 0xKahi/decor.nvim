-- Turn leading whitespace into one letter per display cell:
--   i  guide on a space          s  other space
--   t  guide on a tab            f  tab filler    e  last cell of a tab
--   1  guide on a one-cell tab
-- Rows are strings, so equal layouts compare by identity.
local M = { limit = 512 }
local a = vim.api
local cache = {}
local MAX_ROWS = 4096

-- Cells from a column to the next tab stop.
local function tabWidth(col, opts)
  local stop, last = 0, opts.tabstop
  for _, width in ipairs(opts.vartabstop) do
    stop, last = stop + width, width
    if stop > col then
      return stop - col
    end
  end
  return last - (col - stop) % last
end

-- Whether a level starts at a column, counting from the last guide at `shift`.
local function starts(at, shift, width, stops, opts)
  if stops then
    return at == 0 or tabWidth(at - 1, opts) == 1
  end
  return (at - shift) % width == 0
end

-- `state` describes the lines above: the indentation of enclosing lines and
-- whether the previous one was capped. Without it, every level is drawn.
function M.parse(space, opts, state, blank)
  local cells, col, shift = {}, 0, 0
  local stack = state and state.stack or {}
  local width = opts.shiftwidth > 0 and opts.shiftwidth or opts.tabstop
  local stops = opts.shiftwidth == 0 and #opts.vartabstop > 0
  local limit = state and not state.fresh and opts.smart_cap and (stack[state.cap and 1 or #stack] or 0) or math.huge
  local cap = false
  local si = 1 -- `stack` and `col` both only increase
  for i = 1, #space do
    if space:byte(i) == 9 then
      local n = opts.caret and 2 or tabWidth(col, opts) -- ^I takes two cells
      cells[#cells + 1] = n == 1 and '1' or 't' .. ('f'):rep(n - 2) .. 'e'
      col = col + n
    else
      local kind = 's'
      while stack[si] and stack[si] < col do
        si = si + 1
      end
      if stack[si] == col then
        kind, shift = 'i', col -- levels continue from here
      elseif starts(col, shift, width, stops, opts) then
        if col < limit then
          kind = 'i'
        else
          cap = true
        end
      end
      cells[#cells + 1] = kind
      col = col + 1
    end
  end
  local text, after = table.concat(cells), {}
  for _, indent in ipairs(stack) do
    if indent < col then
      after[#after + 1] = indent
    end
  end
  if not blank then
    after[#after + 1] = col
  end
  -- A line of whitespace says nothing about the lines around it.
  local fresh = blank and state and state.fresh or nil
  return text, { stack = after, cap = cap, cells = text, fresh = fresh }
end

function M.levels(cells)
  local n = 0
  for i = 1, #cells do
    local cell = cells:byte(i)
    if cell == 105 or cell == 116 or cell == 49 then -- i t 1
      n = n + 1
    end
  end
  return n
end

-- Read lines in chunks so a scan touches little more than it needs.
local function reader(buf, count)
  local lines = {}
  return function(row, before, after)
    if not lines[row] then
      local first = math.max(0, row - (before or 0))
      for i, line in ipairs(a.nvim_buf_get_lines(buf, first, math.min(count, row + (after or 0) + 1), false)) do
        lines[first + i - 1] = line
      end
    end
    return lines[row]
  end
end

-- An empty line continues the next line, plus the level that line closes.
local function gap(line, opts, state)
  local cells, after = M.parse(line:match('^[ \t]*'), opts, state)
  if line:find('^[ \t]*[%]})]') or line:find('^[ \t]*end') then
    local col = after.stack[#after.stack]
    local inner = state.cells:sub(col + 1, col + 1):gsub('[fe]', 't')
    if inner == '' and #state.cells == col and not state.fresh then
      local ref = state.cells:sub(-1)
      inner = (ref == '' and opts.tabs or ref:find('[tfe1]')) and 't' or 'i'
    end
    cells = cells .. inner
  end
  return cells
end

local function compute(rows, buf, opts, first, last)
  local count = a.nvim_buf_line_count(buf)
  local read = reader(buf, count)
  local function skipped(line)
    return opts.preproc and line:find('^[ \t]*#') ~= nil
  end
  -- Start from an unindented line: nothing above it affects what follows.
  local start, state, anchored = first, rows.after[first - 1], false
  if not state then
    local floor = math.max(0, first - M.limit)
    while true do
      local line = read(start, start - math.max(floor, start - 31))
      if line:find('^[^ \t]') and not skipped(line) then
        anchored = true
        break
      end
      state = rows.after[start - 1]
      if state or start == floor then
        break
      end
      start = start - 1
    end
  end
  local partial = not state and not anchored and start > 0
  state = state or { stack = {}, cells = '', fresh = true }
  local nextRow -- the next line with text, or false past the lookahead
  for row = start, last do
    local line = read(row, 0, last - row)
    local cells, kind, after = '', nil, state
    if line == '' then
      kind = 'b'
      if not nextRow or nextRow < row then
        nextRow = row + 1
        -- Rows up to `last` may each look `limit` lines ahead.
        while nextRow < math.min(count, last + M.limit + 1) do
          local ahead = read(nextRow, 0, 15)
          if ahead ~= '' and not skipped(ahead) then
            break
          end
          nextRow = nextRow + 1
        end
        if nextRow >= math.min(count, last + M.limit + 1) then
          nextRow = math.huge
        end
      end
      if nextRow - row <= M.limit then
        cells = gap(read(nextRow), opts, state)
      end
    elseif skipped(line) then
      kind = 'p'
    else
      local space = line:match('^[ \t]*')
      kind = #space == #line and 'w' or 'n'
      cells, after = M.parse(space, opts, state, kind == 'w')
      if kind == 'w' then
        after.cells = state.cells
      end
    end
    state = after
    -- Rows above a truncated scan had less context than they are entitled to.
    if not partial or row >= first then
      if not rows.cells[row] then
        rows.n = rows.n + 1
      end
      rows.cells[row], rows.kinds[row], rows.after[row] = cells, kind, state
    end
  end
end

-- Return the layout of 0-based rows first..last as { cells = {}, kinds = {} }.
-- Kinds: n(ormal), b(lank), w(hitespace only), p(reprocessor).
function M.rows(buf, opts, first, last)
  local entry, tick = cache[buf], a.nvim_buf_get_changedtick(buf)
  if not entry or entry.tick ~= tick then
    for other in pairs(cache) do
      if not a.nvim_buf_is_valid(other) then
        cache[other] = nil
      end
    end
    entry = { tick = tick, views = {} }
    cache[buf] = entry
  end
  local rows = entry.views[opts.key]
  if not rows or rows.n > MAX_ROWS then
    rows = { n = 0, cells = {}, kinds = {}, after = {} }
    entry.views[opts.key] = rows
  end
  last = math.min(last, a.nvim_buf_line_count(buf) - 1)
  while first <= last and rows.cells[first] do
    first = first + 1
  end
  while last >= first and rows.cells[last] do
    last = last - 1
  end
  if first <= last then
    compute(rows, buf, opts, first, last)
  end
  return rows
end

function M.clear(buf)
  if buf then
    cache[buf] = nil
  else
    cache = {}
  end
end

function M.cached()
  return vim.tbl_count(cache)
end
return M
