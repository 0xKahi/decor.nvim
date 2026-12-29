local layout = require('decor.indent.layout')
local a = vim.api
local function options(extra)
  local out = vim.tbl_extend('force', {
    shiftwidth = 2,
    tabstop = 4,
    vartabstop = {},
    smart_cap = true,
    tabs = false,
    preproc = false,
  }, extra or {})
  out.key = vim.inspect(out)
  return out
end
local function rows(opts, first, last)
  opts = opts or options()
  last = last or a.nvim_buf_line_count(0) - 1
  local out = layout.rows(0, opts, first or 0, last)
  local list = {}
  for row = first or 0, last do
    list[#list + 1] = out.cells[row]
  end
  return list
end
local function lines(text)
  a.nvim_buf_set_lines(0, 0, -1, false, text)
end

-- The feature is off here, so nothing clears the cache when `enew` reuses a buffer.
local function check(name, fn)
  test(name, function()
    layout.clear()
    fn()
  end)
end

-- Cases from specs/features/indent_spec.lua in indent-blankline.nvim 241f445.
check('indent parsing', function()
  local zero = { stack = { 0 } }
  for _, case in ipairs({
    { '', nil, '' },
    { '  ', zero, 'is' },
    { '\t', zero, 'tffe' },
    { '\t', zero, '1', { tabstop = 1 } },
    { '\t', zero, 'te', { tabstop = 2 } },
    { '\t\t\t', zero, '1tfetfe', { vartabstop = { 1, 3 } } },
    { '  \t', zero, 'istffffffe', { vartabstop = { 2, 8 } } },
    { '  \t', { stack = { 1 } }, 'iitffffffe', { vartabstop = { 2, 8 } } },
    { '  \t \t', zero, 'istestfe' },
    { '\t \t ', zero, '1stes', { vartabstop = { 1, 3 } } },
    { '        ', { stack = { 0, 4 } }, 'isisisss' },
    { '        ', { stack = { 0, 4 }, cap = true }, 'isssisss' },
    { '        ', nil, 'isisisis' },
    { '        ', { stack = { 0, 4 } }, 'isisisis', { smart_cap = false } },
    -- Not in ibl: shiftwidth 0, levels after odd alignment, tabs shown as ^I.
    { '        ', nil, 'isssisss', { shiftwidth = 0 } },
    { (' '):rep(12), nil, 'isisssisssis', { shiftwidth = 0, vartabstop = { 2, 4 } } },
    { (' '):rep(6), nil, 'isisis', { vartabstop = { 2, 4 } } },
    { '         ', { stack = { 0, 3, 9 } }, 'ississsis', { shiftwidth = 4 } },
    { ' \t\t', nil, 'itete', { caret = true } },
  }) do
    local state = case[2] and vim.tbl_extend('keep', { cells = '' }, case[2])
    eq({ case[1], (layout.parse(case[1], options(case[4]), state)) }, { case[1], case[3] })
  end
  eq(layout.levels('istfe1'), 3)
end)

check('smart cap follows preceding lines', function()
  lines({ 'f(', '  a = g(', '            x,', '            y', '  )', ')' })
  eq(rows(), { '', 'is', 'isisssssssss', 'isisssssssss', 'is', '' })
  eq(rows(options({ smart_cap = false }))[3], 'isisisisisis')
end)

check('blank lines and closing delimiters', function()
  lines({ 'a', '  b', '', '  c', '', '', 'd', '', '' })
  eq(rows(), { '', 'is', 'is', 'is', '', '', '', '', '' })
  for _, close in ipairs({ 'end', '}', ']', ')' }) do
    lines({ 'a {', '  b {', '    c', '', '  ' .. close, '', close })
    eq(rows(), { '', 'is', 'isis', 'isi', 'is', 'i', '' })
    lines({ 'a {', '  b {', '', '  ' .. close, close })
    eq(rows()[3], 'isi')
    lines({ 'a {', '', close })
    eq(rows()[2], 'i')
    eq(rows(options({ tabs = true }))[2], 't')
  end
  lines({ '\ta {', '', '\t}' })
  eq(rows()[2], 'tffet')
  -- The line after a gap keeps the levels shown in it.
  lines({ 'a', '    b', '', '        c' })
  eq(rows()[3], rows()[4])
  -- Lines holding only whitespace are laid out as written.
  lines({ 'a', '  b', '    ', '  c' })
  eq(rows()[3], 'isis')
  eq(layout.rows(0, options(), 0, 3).kinds[2], 'w')
end)

check('preprocessor lines', function()
  local code = { 'void f() {', '  if (x) {', '    a();', '', '    b();', '  }', '}' }
  lines(code)
  local plain = rows()
  for i = 1, #code do
    for _, directive in ipairs({ '#ifdef X', '  # pragma once' }) do
      local with = vim.list_slice(code)
      table.insert(with, i + 1, directive)
      lines(with)
      local got = rows(options({ preproc = true }))
      eq(table.remove(got, i + 1), '')
      eq(got, plain)
    end
  end
  lines({ 'f:', '  a', '#x', '    b' })
  eq(rows()[4], 'isss')
  eq(rows(options({ preproc = true }))[4], 'isis')
end)

check('levels match what >> indents to', function()
  vim.cmd('set shiftwidth=0 tabstop=8 vartabstop=2,4,3 expandtab')
  lines({ 'x' })
  local expected = 'i'
  for _ = 1, 5 do
    vim.cmd('normal! >>')
    local col = #vim.fn.getline(1) - 1
    expected = expected .. ('s'):rep(col - #expected) .. 'i'
  end
  vim.cmd('set shiftwidth& tabstop& vartabstop& expandtab&')
  local opts = options({ shiftwidth = 0, tabstop = 8, vartabstop = { 2, 4, 3 } })
  eq((layout.parse((' '):rep(#expected), opts)), expected)
end)

check('context missing at the start', function()
  lines({ '  ', '  b', '    c' })
  eq(rows(), { 'is', 'is', 'isis' })
  -- Rows above a truncated scan are not kept, even if it ends at a directive.
  local text = {}
  for i = 1, 700 do
    text[i] = i == 89 and '#ifdef X' or '    x'
  end
  lines(text)
  eq(layout.rows(0, options({ preproc = true }), 600, 600).n, 1)
end)

local function sample(count)
  math.randomseed(7)
  local out = {}
  for i = 1, count do
    local depth = i % 90 == 1 and 0 or math.random(1, 12)
    local kind = math.random(10)
    out[i] = kind == 1 and depth > 0 and '' or (' '):rep(depth) .. (kind == 2 and '}' or 'x')
  end
  return out
end

check('layout does not depend on the way there', function()
  lines(sample(1500))
  local all = rows()
  for _, step in ipairs({ 1, 7, 40 }) do
    layout.clear()
    for first = 0, 1499, step do
      local last = math.min(1499, first + step - 1)
      eq(rows(nil, first, last), vim.list_slice(all, first + 1, last + 1))
    end
    layout.clear()
    for last = 1499, 0, -step do
      local first = math.max(0, last - step + 1)
      eq(rows(nil, first, last), vim.list_slice(all, first + 1, last + 1))
    end
  end
  for _ = 1, 300 do
    layout.clear()
    local first = math.random(0, 1480)
    eq(rows(nil, first, first + 10), vim.list_slice(all, first + 1, first + 11))
  end
end)

check('cache invalidation', function()
  lines({ 'a', '  b', '', '  c' })
  eq(rows()[3], 'is')
  a.nvim_buf_set_lines(0, 3, 4, false, { '      c' })
  eq(rows()[3], 'isisss')
  eq(rows(options({ smart_cap = false }))[3], 'isisis')
  eq(rows()[3], 'isisss')
  a.nvim_buf_set_lines(0, 0, 1, false, { 'a', '    n' })
  eq(#rows(), 5)
  eq(rows()[4], 'isisss')
end)

check('bounded reads', function()
  local text = {}
  for i = 1, 100000 do
    text[i] = i % 3 == 0 and '' or '    x'
  end
  local get, read = a.nvim_buf_get_lines, 0
  for _, blank in ipairs({ false, true }) do
    if blank then
      for i = 1, #text do
        text[i] = ''
      end
    end
    lines(text)
    layout.clear()
    read = 0
    a.nvim_buf_get_lines = function(...)
      local out = get(...)
      read = read + #out
      return out
    end
    local ok, err = pcall(function()
      rows(nil, 50000, 50040)
      assert(read <= 2 * layout.limit + 100, read)
      read = 0
      rows(nil, 50001, 50041)
      assert(read <= (blank and layout.limit + 50 or 20), read)
      read = 0
      rows(nil, 50001, 50041)
      eq(read, 0)
      -- Beyond the lookback the basic levels stay.
      eq(rows(nil, 50000, 50000)[1], blank and '' or 'isis')
    end)
    a.nvim_buf_get_lines = get
    assert(ok, err)
  end
end)
