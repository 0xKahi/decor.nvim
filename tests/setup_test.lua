local p = require('decor')
test('fresh nested options', function()
  local overrides = {
    windows = { autowidth = { padding = 8 }, ignore = { filetype = { 'side' } } },
    smooth_scroll = { animation = { duration = { page = 120 } } },
  }
  p.setup(overrides)
  eq(p.config.windows.autowidth, { enable = true, padding = 8, filetype = { help = 3 } })
  eq(p.config.smooth_scroll.animation.duration, { page = 120, half_page = 250, scroll = 100 })
  eq(p.config.windows.ignore.filetype.side, true)
  eq(overrides.windows.ignore.filetype, { 'side' })
  p.setup()
  eq(p.config.windows.autowidth.padding, 5)
  eq(p.config.windows.ignore.filetype.side, nil)
  eq(p.config.smooth_scroll.animation.duration.page, 450)
end)
test('illumination options', function()
  p.setup({ illuminate = { delay = 0, under_cursor = false, ignore = { filetype = { 'side' }, buftype = { 'help' } } } })
  local old = p.config
  eq(old.illuminate.ignore, { filetype = { side = true }, buftype = { help = true } })
  for key, values in pairs({ delay = { -1, math.huge, 0 / 0, '100' }, under_cursor = { 1, 'yes' } }) do
    for _, value in ipairs(values) do
      local ok, msg = pcall(p.setup, { illuminate = { [key] = value } })
      assert(not ok and msg:find('illuminate.' .. key, 1, true) and p.config == old)
    end
  end
  p.setup({ illuminate = { ignore = { filetype = {} } } })
  eq(p.config.illuminate.ignore.filetype, {})
  p.setup()
  local i = p.config.illuminate
  eq({ i.enable, i.delay, i.under_cursor }, { true, 100, true })
  eq(i.ignore, { filetype = { dirbuf = true, dirvish = true, fugitive = true }, buftype = {} })
end)
test('registration', function()
  for i = 1, 2 do
    p.setup({
      illuminate = { enable = false },
      windows = { enable = false },
      smooth_scroll = { animation = { duration = { half_page = 12 } } },
    })
  end
  assert(vim.fn.maparg('<C-D>', 'n') ~= '')
  eq(vim.fn.maparg('<C-W>z', 'n'), '')
  eq(#vim.api.nvim_get_autocmds({ group = 'Decor', event = 'WinEnter' }), 0)
  eq(vim.fn.maparg('<a-n>', 'n'), '')
  p.setup({ illuminate = { enable = false }, smooth_scroll = { enable = false } })
  eq(vim.fn.maparg('<a-i>', 'o'), '')
  eq(vim.fn.maparg('<C-D>', 'n'), '')
  assert(vim.fn.maparg('<C-W>z', 'n') ~= '')
  local has = vim.fn.has
  vim.fn.has = function()
    return 0
  end
  eq(pcall(p.setup), false)
  vim.fn.has = has
  eq(p.config.smooth_scroll.enable, false)
  p.setup()
  eq(p.config.smooth_scroll.animation.duration.half_page, 250)
end)
test('illumination registration and ownership', function()
  local function setup(keys)
    p.setup({ windows = { enable = false }, smooth_scroll = { enable = false }, illuminate = { keymaps = keys } })
  end
  setup()
  setup({})
  eq(#vim.api.nvim_get_autocmds({ group = 'Decor', event = 'CursorMoved' }), 1)
  eq(vim.fn.maparg('<C-D>', 'n') .. vim.fn.maparg('<C-W>z', 'n'), '')
  for key, mode in pairs({ ['<a-n>'] = 'n', ['<a-p>'] = 'n', ['<a-i>'] = 'o' }) do
    assert(vim.fn.maparg(key, mode) ~= '')
  end
  assert(vim.fn.maparg('<a-i>', 'x') ~= '')
  eq(p.config.illuminate.keymaps.toggle, false)
  setup({ next = 'gn', prev = false, textobject = 'ir', toggle = 'gT' })
  eq(vim.fn.maparg('<a-p>', 'n') .. vim.fn.maparg('<a-n>', 'n') .. vim.fn.maparg('<a-i>', 'o'), '')
  assert(vim.fn.maparg('gn', 'n') ~= '' and vim.fn.maparg('ir', 'x') ~= '' and vim.fn.maparg('gT', 'n') ~= '')
  vim.keymap.set('o', 'ir', 'iw')
  setup(false)
  eq(vim.fn.maparg('ir', 'o'), 'iw')
  eq(vim.fn.maparg('ir', 'x') .. vim.fn.maparg('gn', 'n') .. vim.fn.maparg('gT', 'n'), '')
  vim.keymap.del('o', 'ir')
end)
test('repeated combinations', function()
  vim.cmd('vsplit')
  for _, flags in ipairs({ { false, true }, { true, false }, { true, true } }) do
    for _ = 1, 2 do
      p.setup({
        windows = { enable = flags[1], animation = { enable = false } },
        smooth_scroll = { enable = flags[2], animation = { enable = false } },
      })
    end
    if flags[1] then
      vim.api.nvim_feedkeys(vim.keycode('<C-W>='), 'xt', false)
      eq(vim.fn.winwidth(0), 70)
    end
    if flags[2] then
      local prev = vim.fn.winsaveview().topline
      vim.api.nvim_feedkeys(vim.keycode('<C-E>'), 'xt', false)
      eq(vim.fn.winsaveview().topline, prev + math.floor(vim.fn.winheight(0) / 10))
    end
  end
end)
test('invalid easing', function()
  for _, feature in ipairs({ 'windows', 'smooth_scroll' }) do
    local ok, err = pcall(p.setup, { [feature] = { animation = { easing = 'unknown' } } })
    eq(ok, false)
    assert(tostring(err):find('animation.easing', 1, true))
  end
end)
test('invalid fps', function()
  for _, fps in ipairs({ 0, -1, math.huge, 0 / 0 }) do
    eq(pcall(p.setup, { smooth_scroll = { animation = { fps = fps } } }), false)
    eq(pcall(p.setup, { windows = { animation = { fps = fps } } }), false)
  end
end)
