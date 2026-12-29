local p = require('decor')
local f = vim.fn
local function feed(keys)
  vim.api.nvim_feedkeys(vim.keycode(keys), 'xt', false)
end
test('named defaults and empty tables', function()
  for _, opts in ipairs({ {}, { windows = { keymaps = {} }, smooth_scroll = { keymaps = {} } } }) do
    p.setup(opts)
    for _, key in ipairs({ '<C-w>z', '<C-w>_', '<C-w>|', '<C-w>=' }) do
      assert(f.maparg(key, 'n') ~= '', key)
    end
    for _, key in ipairs({ '<C-d>', '<C-u>', '<C-f>', '<C-b>', '<C-e>', '<C-y>', 'zt', 'zz', 'zb' }) do
      for _, mode in ipairs({ 'n', 'x' }) do
        assert(f.maparg(key, mode) ~= '', key)
      end
    end
  end
end)
test('remapped actions and ownership', function()
  vim.cmd('vsplit')
  p.setup({
    windows = { keymaps = { maximize = '<leader>wz', equalize = false }, animation = { enable = false } },
    smooth_scroll = { keymaps = { half_page_down = '<leader>d', scroll_down = false }, animation = { enable = false } },
  })
  eq(f.maparg('<C-w>z', 'n'), '')
  eq(f.maparg('<C-w>=', 'n'), '')
  assert(f.maparg('<C-w>_', 'n') ~= '')
  local before = f.winwidth(0)
  feed('<leader>wz')
  assert(f.winwidth(0) > before)
  feed('<leader>wz')
  eq(f.winwidth(0), before)
  for _, mode in ipairs({ 'n', 'x' }) do
    eq(f.maparg('<C-d>', mode), '')
    eq(f.maparg('<C-e>', mode), '')
    assert(f.maparg('<C-u>', mode) ~= '')
  end
  feed('gg3<leader>d')
  eq(f.line('.'), 4)
  eq(vim.wo.scroll, 3)
  feed('ggv<leader>d')
  eq(f.mode(), 'v')
  eq(f.line('v'), 1)
  eq(f.line('.'), 4)
  feed('<Esc>')
  local called = false
  vim.keymap.set('n', '<leader>d', function()
    called = true
  end, { buffer = true })
  feed('<leader>d')
  eq(called, true)
  vim.keymap.del('n', '<leader>d', { buffer = true })
  vim.keymap.set('n', '<leader>d', '<Nop>')
  p.setup({ windows = { keymaps = false, animation = { enable = false } }, smooth_scroll = { keymaps = false } })
  eq(f.maparg('<leader>d', 'n'), '<Nop>')
  vim.keymap.del('n', '<leader>d')
  eq(f.maparg('<leader>d', 'x'), '')
  eq(f.maparg('<C-u>', 'n'), '')
  eq(f.maparg('<leader>wz', 'n'), '')
  eq(f.maparg('<C-w>_', 'n'), '')
  vim.cmd('wincmd l')
  assert(vim.wait(50, function()
    return not require('decor.windows').state().pending
  end))
  eq(f.winwidth(0), 85)
end)
