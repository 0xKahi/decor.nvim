-- Lists with exceptions, such as { 'markdown', help = false }, become sets.
local function set(path, defaults, value)
  assert(value == nil or type(value) == 'table', path .. ' must be a table')
  local out = {}
  for _, name in ipairs(defaults or {}) do
    out[name] = true
  end
  for k, v in pairs(value or {}) do
    if type(k) == 'number' then
      assert(type(v) == 'string', path .. ' entries must be strings')
      out[v] = true
    else
      assert(type(v) == 'boolean', path .. '.' .. tostring(k) .. ' must be boolean')
      out[k] = v or nil
    end
  end
  -- An explicit false wins over the same name in the list.
  for k, v in pairs(value or {}) do
    if v == false then
      out[k] = nil
    end
  end
  return out
end

local function sets(path, defaults, value)
  assert(value == nil or type(value) == 'table', path .. ' must be a table')
  local out = {}
  for name in pairs(vim.tbl_extend('keep', {}, value or {}, defaults)) do
    out[name] = set(path .. '.' .. tostring(name), defaults[name], (value or {})[name])
  end
  return out
end

-- A string, or a nonempty list of strings, passing `check`.
local function strings(path, value, check, message)
  local list = type(value) == 'table' and value or { value }
  assert(vim.islist(list) and #list > 0, path .. ' must be a string or a nonempty list')
  for _, item in ipairs(list) do
    assert(type(item) == 'string' and check(item), path .. ' ' .. message)
  end
end

local function tbl(path, value)
  assert(type(value) == 'table', path .. ' must be a table')
  return value
end

local function boolean(path, value)
  assert(type(value) == 'boolean', path .. ' must be boolean')
end

local function amount(path, value)
  -- NaN fails both comparisons.
  assert(type(value) == 'number' and value >= 0 and value < math.huge, path .. ' must be non-negative and finite')
end

-- Checks the shape of windows, smooth_scroll and illuminate options.
local function features(c)
  for _, name in ipairs({ 'windows', 'smooth_scroll', 'illuminate' }) do
    boolean(name .. '.enable', tbl(name, c[name]).enable)
  end
  for _, name in ipairs({ 'windows', 'smooth_scroll' }) do
    boolean(name .. '.animation.enable', tbl(name .. '.animation', c[name].animation).enable)
  end
  amount('windows.animation.duration', c.windows.animation.duration)
  local duration = tbl('smooth_scroll.animation.duration', c.smooth_scroll.animation.duration)
  for _, key in ipairs({ 'half_page', 'page', 'scroll' }) do
    amount('smooth_scroll.animation.duration.' .. key, duration[key])
  end
  local autowidth = tbl('windows.autowidth', c.windows.autowidth)
  boolean('windows.autowidth.enable', autowidth.enable)
  amount('windows.autowidth.padding', autowidth.padding)
  for k, v in pairs(tbl('windows.autowidth.filetype', autowidth.filetype)) do
    assert(type(k) == 'string', 'windows.autowidth.filetype keys must be strings')
    amount('windows.autowidth.filetype.' .. k, v)
  end
  for _, name in ipairs({ 'windows', 'illuminate' }) do
    local ignore = tbl(name .. '.ignore', c[name].ignore)
    for _, key in ipairs({ 'filetype', 'buftype' }) do
      local path = name .. '.ignore.' .. key
      assert(type(ignore[key]) == 'table' and vim.islist(ignore[key]), path .. ' must be a list of strings')
      for _, item in ipairs(ignore[key]) do
        assert(type(item) == 'string', path .. ' must be a list of strings')
      end
    end
  end
end

local function indent(user)
  assert(user == nil or type(user) == 'table', 'ibl must be a table')
  local c = vim.tbl_deep_extend('force', {
    enable = true,
    char = '▎',
    tab_char = nil,
    highlight = 'DecorIndent',
    smart_cap = true,
    repeat_linebreak = true,
    whitespace = { highlight = 'DecorIndentWhitespace', remove_blankline_trail = true },
    scope = {
      enable = true,
      char = nil,
      highlight = 'DecorIndentScope',
      injected_languages = true,
      include = {},
      exclude = {},
    },
    ignore = {},
  }, user or {})
  for _, path in ipairs({ 'whitespace', 'scope', 'ignore', 'scope.include', 'scope.exclude' }) do
    assert(
      type(vim.tbl_get(c, unpack(vim.split(path, '.', { plain = true })))) == 'table',
      'ibl.' .. path .. ' must be a table'
    )
  end
  for path, value in pairs({
    enable = c.enable,
    smart_cap = c.smart_cap,
    repeat_linebreak = c.repeat_linebreak,
    ['whitespace.remove_blankline_trail'] = c.whitespace.remove_blankline_trail,
    ['scope.enable'] = c.scope.enable,
    ['scope.injected_languages'] = c.scope.injected_languages,
  }) do
    assert(type(value) == 'boolean', 'ibl.' .. path .. ' must be boolean')
  end
  local function glyph(path, value)
    strings('ibl.' .. path, value, function(char)
      return vim.fn.strdisplaywidth(char) <= 1
    end, 'must be at most one cell wide')
  end
  glyph('char', c.char)
  -- Only nil means unset; false and other values are rejected.
  if c.tab_char ~= nil then
    glyph('tab_char', c.tab_char)
  end
  if c.scope.char ~= nil then
    glyph('scope.char', c.scope.char)
  end
  for path, value in pairs({
    highlight = c.highlight,
    ['whitespace.highlight'] = c.whitespace.highlight,
    ['scope.highlight'] = c.scope.highlight,
  }) do
    strings('ibl.' .. path, value, function(name)
      return name ~= ''
    end, 'must name highlight groups')
  end
  c.ignore = {
    filetype = set('ibl.ignore.filetype', {
      'lspinfo',
      'packer',
      'checkhealth',
      'help',
      'man',
      'gitcommit',
      'TelescopePrompt',
      'TelescopeResults',
      '',
    }, c.ignore.filetype),
    buftype = set('ibl.ignore.buftype', { 'terminal', 'nofile', 'quickfix', 'prompt' }, c.ignore.buftype),
  }
  c.scope.include = { node_type = sets('ibl.scope.include.node_type', {}, c.scope.include.node_type) }
  c.scope.exclude = {
    language = set('ibl.scope.exclude.language', {}, c.scope.exclude.language),
    node_type = sets('ibl.scope.exclude.node_type', {
      ['*'] = { 'source_file', 'program' },
      lua = { 'chunk' },
      python = { 'module' },
    }, c.scope.exclude.node_type),
  }
  return c
end

return function(opts)
  local c = vim.tbl_deep_extend('force', {
    illuminate = {
      enable = true,
      delay = 100,
      under_cursor = true,
      ignore = { buftype = {}, filetype = { 'dirbuf', 'dirvish', 'fugitive' } },
      keymaps = { next = '<a-n>', prev = '<a-p>', textobject = '<a-i>', toggle = false },
    },
    windows = {
      enable = true,
      keymaps = {
        maximize = '<C-w>z',
        maximize_vertically = '<C-w>_',
        maximize_horizontally = '<C-w>|',
        equalize = '<C-w>=',
      },
      autowidth = { enable = true, padding = 5, filetype = { help = 3 } },
      ignore = { buftype = {}, filetype = {} },
      animation = { enable = true, duration = 300, fps = 60, easing = 'in_out_sine' },
    },
    smooth_scroll = {
      enable = true,
      repeat_limit = 2,
      hide_cursor = false,
      ignored_events = {},
      keymaps = {
        half_page_down = '<C-d>',
        half_page_up = '<C-u>',
        page_down = '<C-f>',
        page_up = '<C-b>',
        scroll_down = '<C-e>',
        scroll_up = '<C-y>',
        top = 'zt',
        center = 'zz',
        bottom = 'zb',
      },
      animation = {
        enable = true,
        fps = 120,
        easing = 'linear',
        duration = { half_page = 250, page = 450, scroll = 100 },
      },
    },
  }, opts or {})
  features(c)
  for _, feature in ipairs({ c.windows, c.smooth_scroll }) do
    local easing = feature.animation.easing
    assert(easing == 'linear' or easing == 'in_out_sine', 'animation.easing must be linear or in_out_sine')
    local fps = feature.animation.fps
    assert(type(fps) == 'number' and fps > 0 and fps < math.huge, 'animation.fps must be positive and finite')
  end
  assert(type(c.smooth_scroll.hide_cursor) == 'boolean', 'hide_cursor must be boolean')
  local events = c.smooth_scroll.ignored_events
  assert(type(events) == 'table' and vim.islist(events), 'ignored_events must be a list')
  for _, event in ipairs(events) do
    assert(event == 'WinScrolled' or event == 'CursorMoved', 'ignored_events supports only WinScrolled and CursorMoved')
  end
  local limit = c.smooth_scroll.repeat_limit
  assert(
    limit == false or (type(limit) == 'number' and limit > 0 and limit % 1 == 0),
    'repeat_limit must be a positive integer or false'
  )
  local delay = c.illuminate.delay
  assert(
    type(delay) == 'number' and delay >= 0 and delay < math.huge,
    'illuminate.delay must be non-negative and finite'
  )
  assert(type(c.illuminate.under_cursor) == 'boolean', 'illuminate.under_cursor must be boolean')
  for _, ignore in ipairs({ c.windows.ignore, c.illuminate.ignore }) do
    for _, k in ipairs({ 'filetype', 'buftype' }) do
      local list = ignore[k]
      ignore[k] = {}
      for _, v in ipairs(list) do
        ignore[k][v] = true
      end
    end
  end
  c.ibl = indent((opts or {}).ibl)
  return c
end
