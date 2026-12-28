vim.opt.rtp:prepend('.')
vim.cmd('set lines=42 columns=141 laststatus=2 nowrap scrolloff=0')
local a = vim.api
local light = require('decor.illuminate')
local source = require('decor.illuminate.source')
local now = vim.uv.hrtime
local tick, scanned
light.clock = {
  schedule = function(fn)
    fn()
  end,
  timer = function()
    return {
      start = function(_, _, _, fn)
        tick = fn
      end,
      stop = function()
        tick = nil
      end,
      close = function() end,
    }
  end,
}
local scan = source.scan
source.scan = function(...)
  local refs = scan(...)
  scanned = now()
  return refs
end

require('decor').setup({ windows = { enable = false }, smooth_scroll = { enable = false } })
assert(not source.supported(0))
for _, size in ipairs({ 1000, 10000, 100000 }) do
  a.nvim_buf_set_lines(0, 0, -1, false, vim.fn['repeat']({ 'foo bar foo' }, size))
  vim.cmd('normal! ' .. size / 2 .. 'Gzt')
  local lookup, draw = {}, {}
  for i = 1, 550 do
    light.event()
    local start = now()
    tick()
    local finish = now()
    if i > 50 then
      table.insert(lookup, (scanned - start) / 1e6)
      table.insert(draw, (finish - scanned) / 1e6)
    end
  end
  table.sort(lookup)
  table.sort(draw)
  local marks = a.nvim_buf_get_extmarks(0, a.nvim_get_namespaces().DecorIlluminate, 0, -1, {})
  assert(#marks == 2 * a.nvim_win_get_height(0))
  print(('%d lines, %d marks: lookup %.4f ms, draw %.4f ms'):format(size, #marks, lookup[250], draw[250]))
end
