local a = vim.api
local source = require('decor.illuminate.source')
local M = { clock = { timer = vim.uv.new_timer, schedule = vim.schedule } }
local ns = a.nvim_create_namespace('DecorIlluminate')
local groups = { 'Text', 'Read', 'Write' }
local highlights = {}
for i, kind in ipairs(groups) do
  highlights[i] = 'DecorIlluminate' .. kind
end
-- Per refs table: the furthest-ending ref among the first i, so overlaps stay searchable.
local reaches = setmetatable({}, { __mode = 'k' })
local state = { generation = 0, refs = {} }
local timer
-- Generation and buffer of the armed timer; `fired` is consumed by one scheduled expiry.
local armed, armed_buf, fired

function M.groups()
  for _, kind in ipairs(groups) do
    a.nvim_set_hl(0, 'DecorIlluminate' .. kind, { default = true, link = 'LspReference' .. kind })
  end
end

local function options()
  return require('decor').config.illuminate
end

function M.enabled()
  local opts = options()
  return opts.enable
    and not state.off
    and not opts.ignore.filetype[vim.bo.filetype]
    and not opts.ignore.buftype[vim.bo.buftype]
end

local function invalidate()
  state.generation = state.generation + 1
  if timer then
    timer:stop()
  end
  if state.cancel then
    state.cancel()
    state.cancel = nil
  end
end

local function clear()
  if state.buf and a.nvim_buf_is_loaded(state.buf) then
    a.nvim_buf_clear_namespace(state.buf, ns, 0, -1)
  end
  state.buf, state.current, state.visible, state.refs = nil, nil, nil, {}
end

function M.reset()
  invalidate()
  clear()
  require('decor.animate').on_scroll_end.illuminate = nil
  local jump = package.loaded['decor.illuminate.jump']
  if jump then
    jump.reset()
  end
  state.off = false
  if timer then
    timer:close()
    timer = nil
  end
end

function M.toggle()
  local config = require('decor').config
  if config and config.illuminate.enable then
    state.off = not state.off
    M.event()
  end
end

local function before(row, col, end_row, end_col)
  return row < end_row or (row == end_row and col < end_col)
end

local function reach(refs)
  local far = reaches[refs]
  if not far then
    far = {}
    local best
    for i, r in ipairs(refs) do
      if not best or before(best[3], best[4], r[3], r[4]) then
        best = r
      end
      far[i] = best
    end
    reaches[refs] = far
  end
  return far
end

-- First ref in start order containing the cursor.
function M.index(refs)
  local pos = a.nvim_win_get_cursor(0)
  local row, col = pos[1] - 1, pos[2]
  local far = reach(refs)
  local low, high = 1, #refs + 1
  while low < high do
    local mid = math.floor((low + high) / 2)
    if before(row, col, far[mid][3], far[mid][4]) then
      high = mid
    else
      low = mid + 1
    end
  end
  local r = refs[low]
  if r and not before(row, col, r[1], r[2]) then
    return low
  end
end

function M.server_refs()
  if state.buf == a.nvim_get_current_buf() and state.tick == vim.b.changedtick and not state.visible then
    return state.refs
  end
  return {}
end

local function draw()
  a.nvim_buf_clear_namespace(state.buf, ns, 0, -1)
  local under_cursor = options().under_cursor
  for i, r in ipairs(state.refs) do
    if under_cursor or i ~= state.current then
      a.nvim_buf_set_extmark(state.buf, ns, r[1], r[2], {
        end_row = r[3],
        end_col = r[4],
        hl_group = highlights[r[5]],
        priority = 199,
      })
    end
  end
end

local function scrolling()
  local job = require('decor.animate').current()
  return job and job.kind == 'scroll'
end

local function lookup(generation)
  local buf = a.nvim_get_current_buf()
  local tick = vim.b.changedtick
  local function show(refs, visible)
    clear()
    state.buf, state.tick, state.refs, state.visible = buf, tick, refs, visible
    state.current = M.index(refs)
    draw()
  end
  if source.supported(buf) then
    local pos = a.nvim_win_get_cursor(0)
    state.cancel = source.request(buf, function(results)
      if generation ~= state.generation then
        return
      end
      state.cancel = nil
      if
        buf == a.nvim_get_current_buf()
        and tick == vim.b.changedtick
        and vim.deep_equal(pos, a.nvim_win_get_cursor(0))
        and M.enabled()
        and not scrolling()
      then
        show(source.merge(buf, results))
      end
    end)
    return
  end
  local pattern = source.word()
  local visible = source.visible(buf)
  show(pattern and source.scan(buf, pattern, visible) or {}, visible)
end

local function expire()
  local generation = fired
  fired = nil
  if generation == state.generation and armed_buf == a.nvim_get_current_buf() and M.enabled() then
    timer:stop()
    if not scrolling() then
      lookup(generation)
    end
  end
end

local function tick()
  fired = armed
  M.clock.schedule(expire)
end

-- Animation release precedes the final frame: sample the cursor only at expiry.
function M.settle()
  if not M.enabled() then
    return
  end
  invalidate()
  armed, armed_buf = state.generation, a.nvim_get_current_buf()
  timer = timer or M.clock.timer()
  timer:start(math.ceil(options().delay), 0, tick)
end

function M.event(e)
  local event = e and e.event
  local buf = a.nvim_get_current_buf()
  if (event == 'LspAttach' or event == 'LspDetach' or event == 'FileType') and e.buf ~= buf then
    return
  end
  if not M.enabled() then
    invalidate()
    clear()
    return
  end
  if (event == 'CursorMoved' or event == 'CursorMovedI' or event == 'WinScrolled') and scrolling() then
    return
  end
  if state.buf ~= buf or state.tick ~= vim.b.changedtick then
    clear()
  elseif event == 'WinScrolled' then
    if not state.visible or vim.deep_equal(state.visible, source.visible(buf)) then
      return
    end
  else
    local current = M.index(state.refs)
    if not current then
      clear()
    elseif current ~= state.current then
      state.current = current
      if not options().under_cursor then
        draw()
      end
    elseif (event == 'CursorMoved' or event == 'CursorMovedI') and not state.cancel then
      return
    end
  end
  M.settle()
end

return M
