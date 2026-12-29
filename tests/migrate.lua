local old = vim.env.ROLLBACK == '1'
vim.cmd('set winwidth=10 winminwidth=10 noequalalways nowrap scrolloff=8')
vim.api.nvim_buf_set_lines(0, 0, -1, false, vim.split(('text\n'):rep(500), '\n'))
vim.cmd('vsplit | split | normal! 200Gzz')
if old then
  for _, p in ipairs({ 'middleclass', 'animation.nvim', 'windows.nvim', 'neoscroll.nvim' }) do
    vim.opt.rtp:prepend(vim.fn.stdpath('data') .. '/lazy/' .. p)
  end
  require('windows').setup({
    autowidth = { enable = true, winwidth = 5, filetype = { help = 3 } },
    animation = {
      enable = true,
    },
  })
  require('neoscroll').setup({})
  for key, cmd in pairs({
    z = 'Maximize',
    ['_'] = 'MaximizeVertically',
    ['|'] = 'MaximizeHorizontally',
    ['='] = 'Equalize',
  }) do
    vim.keymap.set('n', '<C-W>' .. key, '<Cmd>Windows' .. cmd .. '<CR>')
  end
  assert(not package.loaded['decor'])
else
  vim.opt.rtp:prepend('.')
  local readme = table.concat(vim.fn.readfile('README.md'), '\n')
  local plugin = require('decor')
  local function setup(example)
    local spec = assert(loadstring(example))()
    plugin.setup(spec.opts)
  end
  setup(readme:match('```lua(.-)```'))
  local defaults = vim.deepcopy(plugin.config)
  assert(loadstring(readme:match('<summary>All default options</summary>.-```lua(.-)```')))()
  assert(vim.deep_equal(plugin.config, defaults), 'README defaults differ from empty opts')
  assert(not package.loaded.windows and not package.loaded.neoscroll)
end
for _, key in ipairs({
  '<C-D>',
  '<C-U>',
  '<C-F>',
  '<C-B>',
  '<C-E>',
  '<C-Y>',
  'zt',
  'zz',
  'zb',
  '<C-W>z',
  '<C-W>_',
  '<C-W>|',
  '<C-W>=',
}) do
  assert(vim.fn.maparg(key, 'n') ~= '', key)
  vim.v.errmsg = ''
  vim.api.nvim_feedkeys(vim.keycode(key), 'xt', false)
  local finished = vim.wait(old and 550 or 1500, function()
    if old then
      return false
    end
    return not require('decor.animate').current()
  end)
  assert(old or finished, key .. ': timed out')
  assert(vim.v.errmsg == '', key .. ': ' .. vim.v.errmsg)
end
print(old and 'rollback ok' or 'migration ok')
