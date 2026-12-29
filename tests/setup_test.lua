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
      ibl = { enable = false },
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
    p.setup({
      windows = { enable = false },
      smooth_scroll = { enable = false },
      ibl = { enable = false },
      illuminate = { keymaps = keys },
    })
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

test('ibl options', function()
  local overrides = {
    highlight = { 'One', 'Two' },
    ignore = { filetype = { 'markdown', help = false }, buftype = { 'acwrite' } },
    scope = { exclude = { language = { 'vim' }, node_type = { lua = { 'block', chunk = false }, c = { 'x' } } } },
  }
  local copy = vim.deepcopy(overrides)
  p.setup({ ibl = overrides })
  eq(overrides, copy)
  local c = p.config.ibl
  eq({ c.char, c.tab_char, c.highlight, c.smart_cap }, { '▎', nil, { 'One', 'Two' }, true })
  eq(
    { c.ignore.filetype.markdown, c.ignore.filetype.help, c.ignore.filetype.man, c.ignore.filetype[''] },
    { true, nil, true, true }
  )
  eq(c.ignore.buftype, { acwrite = true, terminal = true, nofile = true, quickfix = true, prompt = true })
  eq(c.scope.exclude.language, { vim = true })
  eq(c.scope.exclude.node_type, {
    ['*'] = { source_file = true, program = true },
    lua = { block = true },
    python = { module = true },
    c = { x = true },
  })
  p.setup()
  c = p.config.ibl
  eq({ c.highlight, c.ignore.filetype.markdown, c.ignore.filetype.help }, { 'DecorIndent', nil, true })
  eq(c.scope.exclude.node_type.lua, { chunk = true })
end)
test('invalid ibl options', function()
  p.setup({ ibl = { char = '|' } })
  local events = #vim.api.nvim_get_autocmds({ group = 'Decor' })
  for name, options in pairs({
    ['ibl.char'] = { { char = {} }, { char = 'ab' }, { char = { 'a', '界' } }, { char = 1 } },
    ['ibl.tab_char'] = { { tab_char = {} }, { tab_char = '->' } },
    ['ibl.scope.char'] = { { scope = { char = 'ab' } } },
    ['ibl.highlight'] = { { highlight = {} }, { highlight = '' }, { highlight = { 1 } } },
    ['ibl.enable'] = { { enable = 1 } },
    ['ibl.scope'] = { { scope = false } },
    ['ibl.smart_cap'] = { { smart_cap = 'yes' } },
    ['ibl.ignore.filetype'] = { { ignore = { filetype = 'help' } }, { ignore = { filetype = { help = 1 } } } },
    ['ibl.scope.exclude.node_type.lua'] = { { scope = { exclude = { node_type = { lua = 'chunk' } } } } },
  }) do
    for _, option in ipairs(options) do
      local ok, err = pcall(p.setup, { ibl = option })
      eq(ok, false)
      assert(tostring(err):find(name, 1, true), err)
    end
  end
  eq(pcall(p.setup, { ibl = true }), false)
  eq(p.config.ibl.char, '|')
  eq(#vim.api.nvim_get_autocmds({ group = 'Decor' }), events)
  assert(vim.fn.maparg('<C-D>', 'n') ~= '')
end)
test('invalid feature options', function()
  p.setup()
  local old = p.config
  local function registrations()
    local maps = {}
    for _, mode in ipairs({ 'n', 'x', 'o' }) do
      for _, map in ipairs(vim.api.nvim_get_keymap(mode)) do
        table.insert(maps, mode .. map.lhs .. tostring(map.callback or map.rhs))
      end
    end
    table.sort(maps)
    local ids = vim.tbl_map(function(a)
      return a.id
    end, vim.api.nvim_get_autocmds({ group = 'Decor' }))
    table.sort(ids)
    return { maps, ids }
  end
  local before = registrations()
  local function reject(path, value)
    local options = value
    local keys = vim.split(path, '.', { plain = true })
    for i = #keys, 1, -1 do
      options = { [keys[i]] = options }
    end
    local ok, err = pcall(p.setup, options)
    assert(not ok, path .. ' accepted ' .. vim.inspect(value))
    assert(tostring(err):find(path, 1, true), err)
    assert(p.config == old, path .. ' replaced the config')
    eq(registrations(), before)
  end
  for _, feature in ipairs({ 'windows', 'smooth_scroll', 'illuminate' }) do
    reject(feature, false)
    for _, value in ipairs({ 1, 'yes' }) do
      reject(feature .. '.enable', value)
    end
  end
  reject('windows.animation.enable', 1)
  reject('smooth_scroll.animation.enable', 'yes')
  for _, value in ipairs({ -1, 0 / 0, math.huge, '100', false }) do
    reject('windows.animation.duration', value)
    for _, key in ipairs({ 'half_page', 'page', 'scroll' }) do
      reject('smooth_scroll.animation.duration.' .. key, value)
    end
    reject('windows.autowidth.padding', value)
    reject('windows.autowidth.filetype.help', value)
  end
  reject('windows.autowidth.enable', 1)
  reject('windows.autowidth.filetype', 'help')
  reject('windows.autowidth.filetype', { 3 })
  for _, feature in ipairs({ 'windows', 'illuminate' }) do
    reject(feature .. '.ignore', false)
    for _, key in ipairs({ 'filetype', 'buftype' }) do
      for _, value in ipairs({ 'help', false, { 1 }, { help = true }, { 'help', false } }) do
        reject(feature .. '.ignore.' .. key, value)
      end
    end
  end
  reject('ibl.tab_char', false)
  reject('ibl.scope.char', false)
  p.setup({ windows = { animation = { duration = 0 }, autowidth = { padding = 0, filetype = { help = 0 } } } })
end)
test('indent loads on demand', function()
  package.loaded['decor.indent'] = nil
  local maps = #vim.api.nvim_get_keymap('') -- the fixture disables every feature
  p.setup({ illuminate = { enable = false }, ibl = { enable = false } })
  eq(package.loaded['decor.indent'], nil)
  p.setup({ illuminate = { enable = false }, windows = { enable = false }, smooth_scroll = { enable = false } })
  assert(package.loaded['decor.indent'])
  eq(#vim.api.nvim_get_keymap(''), maps)
  p.setup({
    illuminate = { enable = false },
    windows = { enable = false },
    smooth_scroll = { enable = false },
    ibl = { enable = false },
  })
  eq(vim.api.nvim_get_autocmds({ group = 'Decor' }), {})
end)
