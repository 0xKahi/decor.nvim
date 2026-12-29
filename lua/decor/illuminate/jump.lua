local a = vim.api
local source = require('decor.illuminate.source')
local light = require('decor.illuminate')
local M = {}
local cache = {}

local function group()
  return a.nvim_create_augroup('DecorIlluminateJump', { clear = true })
end

function M.reset()
  cache = {}
  group()
end

function M.cached()
  return cache.buf
end

local function references(local_only)
  if not light.enabled() then
    return {}
  end
  local buf = a.nvim_get_current_buf()
  if source.supported(buf) then
    return light.server_refs()
  end
  local pattern = source.word()
  if not pattern then
    return {}
  end
  if local_only then
    local row = a.nvim_win_get_cursor(0)[1]
    return source.scan(buf, pattern, { { row, row } })
  end
  if cache.buf ~= buf or cache.tick ~= vim.b.changedtick or cache.pattern ~= pattern then
    cache = {
      buf = buf,
      tick = vim.b.changedtick,
      pattern = pattern,
      refs = source.scan(buf, pattern, { { 1, a.nvim_buf_line_count(buf) } }),
    }
    a.nvim_create_autocmd('BufWipeout', { group = group(), buffer = buf, callback = M.reset })
  end
  return cache.refs
end

function M.move(direction)
  if not light.enabled() then
    return
  end
  local motion = require('decor.animate')
  local job = motion.current()
  if job and job.kind == 'scroll' then
    motion.cancel()
  end
  local refs = references()
  local current = light.index(refs)
  if not current then
    return
  end
  local target = current + direction * vim.v.count1
  if not vim.o.wrapscan and not refs[target] then
    a.nvim_echo({ { direction > 0 and 'No following reference' or 'No preceding reference', 'WarningMsg' } }, false, {})
    return
  end
  local r = refs[(target - 1) % #refs + 1]
  local dest = { r[1] + 1, r[2] }
  if not vim.deep_equal(dest, a.nvim_win_get_cursor(0)) then
    vim.cmd("normal! m'")
    a.nvim_win_set_cursor(0, dest)
  end
end

function M.select()
  local refs = references(true)
  local r = refs[light.index(refs)]
  if not r then
    a.nvim_feedkeys(vim.keycode('<Esc>'), 'ni', false)
    return
  end
  if vim.fn.mode() ~= 'n' then
    vim.cmd('normal! ' .. vim.keycode('<Esc>'))
  end
  a.nvim_win_set_cursor(0, { r[1] + 1, r[2] })
  vim.cmd('normal! v')
  local row, col = r[3], r[4]
  if vim.o.selection ~= 'exclusive' then
    if col == 0 then
      row = row - 1
      col = #a.nvim_buf_get_lines(0, row, row + 1, false)[1]
    else
      local line = a.nvim_buf_get_lines(0, row, row + 1, false)[1]
      col = col - 1 + vim.str_utf_start(line, col)
    end
  end
  a.nvim_win_set_cursor(0, { row + 1, col })
end

return M
