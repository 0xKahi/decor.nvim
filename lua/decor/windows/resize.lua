local a = vim.api
local motion = require('decor.animate')
local layout = require('decor.windows.layout')
-- Interpolated size, or -1 to leave an unchanged dimension alone.
local function value(from, to, current, t)
  local v = math.floor(from + (to - from) * t + 0.5)
  if current == v then
    return -1
  end
  return v
end
local function apply(s, target, t)
  local function visit(node)
    if node[1] ~= 'leaf' then
      for _, child in ipairs(node[2]) do
        visit(child)
      end
      return
    end
    local w = node[2]
    local from, to = s.sizes[w], target[w]
    local width = value(from.w, to.w, a.nvim_win_get_width(w), t)
    -- Snapshot heights exclude the winbar row; the API height includes it.
    local height = value(from.h, to.h, a.nvim_win_get_height(w) - s.bar[w], t)
    if width ~= -1 or height ~= -1 then
      a.nvim_win_resize(w, width, height, {})
    end
  end
  visit(s.tree)
  -- A nested boundary may have moved an already processed sibling.
  if t == 1 then
    visit(s.tree)
  end
end
return function(s, target, duration)
  local job = motion.current()
  if job and job.kind == 'scroll' then
    motion.finish()
  end
  local steps = 0
  for w, size in pairs(s.sizes) do
    for axis, v in pairs(size) do
      steps = math.max(steps, math.abs(target[w][axis] - v))
    end
  end
  local tab = a.nvim_get_current_tabpage()
  local win = a.nvim_get_current_win()
  local buf = a.nvim_get_current_buf()
  motion.start({
    kind = 'resize',
    duration = duration,
    steps = steps,
    valid = function()
      return tab == a.nvim_get_current_tabpage()
        and win == a.nvim_get_current_win()
        and buf == a.nvim_get_current_buf()
        and s.signature == layout.signature()
    end,
    apply = function(t)
      apply(s, target, t)
    end,
  })
end
