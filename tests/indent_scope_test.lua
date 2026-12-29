local tui = dofile('tests/tui.lua')
local RED = 0xff0000
local function screen(name, fn, opts)
  test(name, function()
    tui(function(t)
      t.lua([[vim.api.nvim_set_hl(0, 'DecorIndentScope', { fg = '#ff0000' })
        vim.api.nvim_set_hl(0, 'Other', { fg = '#00ff00' })
        -- Every buffer row painted, by window.
        _G.painted = {}
        vim.api.nvim_set_decoration_provider(vim.api.nvim_create_namespace('test_rows'), {
          on_range = function(_, win, _, first, _, last, stop)
            for row = first + 1, stop == 0 and last or last + 1 do
              table.insert(painted, row)
            end
          end,
        })]])
      function t.at(row, col)
        t.lua('vim.api.nvim_win_set_cursor(0, { ... })', row, col or 0)
      end
      -- Screen rows whose guide has the scope color, and its column.
      function t.scope(color, left, width)
        t.settle()
        return t.lua(
          [[local color, left, width = ...
          local rows, at = {}, nil
          for row = 1, vim.o.lines - 1 do
            for col = left, left + width - 1 do
              local cell = vim.api.nvim__inspect_cell(1, row - 1, col - 1)
              if cell[1] ~= ' ' and cell[2] and cell[2].foreground == color then
                assert(not at or at == col - left, 'scope in two columns')
                rows[#rows + 1], at = row, col - left
              end
            end
          end
          return { rows, at }]],
          color or RED,
          left or 1,
          width or opts and opts.columns or 40
        )
      end
      -- Loading a parser for the first time can outlast settle().
      function t.expect(expected, ...)
        local args, got = { ... }, nil
        vim.wait(1000, function()
          got = t.scope(unpack(args, 1, 3))
          return vim.deep_equal(got, expected)
        end)
        eq(got, expected)
      end
      fn(t)
    end, opts)
  end)
end
local nested = {
  'local function a(x)', -- 1
  '  if x then',
  '    print(1)', -- 3
  '',
  '    print(2)', -- 5
  '  end',
  '  return x', -- 7
  'end',
  'local y = 1', -- 9
}

screen('innermost scope around the cursor', function(t)
  t.lua('setup()')
  t.buf(nested, 'lua')
  t.at(3, 4)
  t.expect({ { 3, 4, 5 }, 2 })
  t.at(7, 2)
  t.expect({ { 2, 3, 4, 5, 6, 7 }, 0 })
  t.at(4)
  t.expect({ { 3, 4, 5 }, 2 })
  t.at(9)
  t.expect({ {} })
  t.cells({ 'local function a(x)', '▎ if x then', '▎ ▎ print(1)', '▎ ▎', '▎ ▎ print(2)' })
  -- Real keys, without scrolling.
  t.keys('gg2j')
  t.expect({ { 3, 4, 5 }, 2 })
end)

screen('repaints only what changes', function(t)
  t.lua('setup()')
  t.buf(nested, 'lua')
  t.at(3, 4)
  t.expect({ { 3, 4, 5 }, 2 })
  local function painted(row, col)
    t.lua('painted = {}')
    t.at(row, col)
    t.settle()
    return t.lua('return painted')
  end
  eq(painted(5, 6), {})
  eq(painted(4), {})
  eq(painted(7, 2), { 2, 3, 4, 5, 6, 7 })
  eq(painted(7, 4), {})
  eq(painted(9), { 2, 3, 4, 5, 6, 7 })
end)

screen('scope appearance', function(t)
  t.lua([[setup({ scope = { char = { '1', '2' }, highlight = { 'DecorIndentScope', 'Other' } } })]])
  t.buf(nested, 'lua')
  t.at(3, 4)
  t.expect({ { 3, 4, 5 }, 2 }, 0x00ff00)
  t.cells({ 'local function a(x)', '▎ if x then', '▎ 2 print(1)', '▎ 2', '▎ 2 print(2)', '▎ end' })
  t.at(7, 2)
  t.expect({ { 2, 3, 4, 5, 6, 7 }, 0 })
  t.cells({ 'local function a(x)', '1 if x then', '1 ▎ print(1)' })
  t.lua('setup({ scope = { enable = false } }) package.loaded["decor.indent.scope"] = nil')
  t.at(3, 4)
  t.expect({ {} })
  t.cells({ 'local function a(x)', '▎ if x then', '▎ ▎ print(1)' })
  eq(t.lua('return package.loaded["decor.indent.scope"] == nil'), true)
  -- Only the scope is visible.
  t.lua([[setup({ char = '', scope = { char = '|' } })]])
  t.settle()
  t.cells({ 'local function a(x)', '  if x then', '  | print(1)', '  |', '  | print(2)' })
end)

screen('scope column and gaps', function(t)
  t.lua('setup()')
  -- The smaller indentation of the first and last line.
  t.buf({ 'if x then', '      y = function()', '', '          z()', '', '  end', 'end' }, 'lua')
  t.at(4, 10)
  t.expect({ { 3, 4, 5 }, 2 })
  t.buf({ 'do', '\tif x then', '', '\t\ty()', '\tend', 'end' }, 'lua', 'set ts=4 sw=4 noet')
  t.at(4, 2)
  t.expect({ { 3, 4 }, 4 })
end)

screen('scope beyond the window', function(t)
  t.lua('setup()')
  local lines = { 'function f()' }
  for i = 2, 99 do
    lines[i] = i % 5 == 0 and '' or '  x()'
  end
  lines[100] = 'end'
  t.buf(lines, 'lua')
  t.at(50)
  t.lua('vim.cmd("normal! zt")')
  t.expect({ { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13 }, 0 })
end)

screen('scope in each window', function(t)
  t.lua('setup()')
  t.buf({ 'function f()', '  x()', 'end', 'function g()', '  y()', 'end' }, 'lua')
  t.at(2)
  t.lua('vim.cmd("vsplit")')
  t.at(5)
  local right = t.lua('return vim.fn.win_screenpos(2)[2]')
  t.expect({ { 5 }, 0 }, RED, 1, 19)
  t.expect({ { 2 }, 0 }, RED, right, 19)
  t.lua('vim.cmd("wincmd l")')
  t.at(5)
  t.lua('vim.cmd("wincmd h")')
  t.at(2)
  right = t.lua('return vim.fn.win_screenpos(2)[2]')
  t.expect({ { 2 }, 0 }, RED, 1, 19)
  t.expect({ { 5 }, 0 }, RED, right, 19)
end)

screen('scope follows edits', function(t)
  t.lua('setup()')
  t.buf(nested, 'lua')
  t.at(3, 4)
  t.settle()
  t.keys('o  more()<CR>again()<Esc>')
  t.expect({ { 3, 4, 5, 6, 7 }, 2 })
  t.keys('ggO<CR><Esc>5j')
  t.settle()
  t.at(6, 4)
  t.expect({ { 5, 6, 7, 8, 9 }, 2 })
  t.lua('vim.api.nvim_buf_set_lines(0, 3, 4, false, { "  foo()" })')
  t.settle()
  t.keys('u')
  t.settle()
  t.at(6, 4)
  t.expect({ { 5, 6, 7, 8, 9 }, 2 })
end)

screen('node type rules', function(t)
  t.lua([[setup({ scope = { exclude = { node_type = { lua = { 'if_statement' } } } } })]])
  t.buf(nested, 'lua')
  t.at(3, 4)
  t.expect({ { 2, 3, 4, 5, 6, 7 }, 0 })
  t.lua([[setup({ scope = { exclude = { node_type = { ['*'] = { 'if_statement', 'function_declaration' } } } } })]])
  t.expect({ {} })
  t.lua([[setup({ scope = { exclude = { language = { 'lua' } } } })]])
  t.expect({ {} })
  t.buf({ 'x = {', '  a = {', '    1,', '  },', '}' }, 'lua')
  for _, include in ipairs({ "lua = { 'field' }", "['*'] = { 'field' }", "lua = { '*' }" }) do
    t.lua(([[setup({ scope = { exclude = { node_type = { lua = { 'table_constructor' } } },
        include = { node_type = { %s } } } })]]):format(include))
    t.at(3, 4)
    t.expect({ { 3 }, 2 })
  end
end)

screen('embedded languages', function(t)
  local lines = {
    'local function f()',
    '  vim.cmd([[',
    '    function! G()',
    '      if x',
    '        echo 1',
    '      endif',
    '    endfunction',
    '  ]])',
    'end',
  }
  t.lua([[setup({ scope = { include = { node_type = { vim = { 'if_statement' } } } } })]])
  t.buf(lines, 'lua')
  t.at(5, 8)
  t.expect({ { 5 }, 6 })
  t.lua([[setup({ scope = { injected_languages = false } })]])
  t.expect({ { 2, 3, 4, 5, 6, 7, 8 }, 0 })
  -- An embedded language without a scope falls back to the one around it.
  t.lua([[setup({ scope = { exclude = { language = { 'vim' } } } })]])
  t.expect({ { 2, 3, 4, 5, 6, 7, 8 }, 0 })
end)

screen('no parser', function(t)
  t.lua([[setup() _G.searches = 0
    local add = vim.treesitter.language.add
    vim.treesitter.language.add = function(...) searches = searches + 1 return add(...) end]])
  t.buf({ 'def f():', '  x', '', '  y' }, 'python')
  for row = 1, 4 do
    t.at(row)
    t.settle()
  end
  t.cells({ 'def f():', '▎ x', '▎', '▎ y' })
  t.expect({ {} })
  assert(t.lua('return searches') <= 1)
  t.lua('vim.bo.filetype = "lua"')
  t.buf(nested, 'lua')
  t.at(3, 4)
  t.expect({ { 3, 4, 5 }, 2 })
end)

screen('slow and interrupted parses', function(t)
  t.lua([[setup()
    -- Hold back the end of parsing.
    _G.held = {}
    local tree = require('vim.treesitter.languagetree')
    local parse = tree.parse
    tree.parse = function(self, range, done)
      if not done then return parse(self, range) end
      parse(self, range)
      table.insert(held, done)
    end
    function _G.release(err)
      local list = held
      held = {}
      for _, done in ipairs(list) do done(err) end
    end]])
  t.buf(nested, 'lua')
  t.at(3, 4)
  t.cells({ 'local function a(x)', '▎ if x then', '▎ ▎ print(1)' })
  t.expect({ {} })
  -- The cursor moves on before parsing ends.
  t.at(7, 2)
  t.settle()
  eq(t.lua('return #held'), 1)
  t.lua('release()')
  t.expect({ {} })
  t.lua('release()')
  t.expect({ { 2, 3, 4, 5, 6, 7 }, 0 })
  -- The old scope stays until the new one is known.
  t.at(3, 4)
  t.expect({ { 2, 3, 4, 5, 6, 7 }, 0 })
  t.lua('release()')
  t.expect({ { 3, 4, 5 }, 2 })
  -- The cursor leaves and is back before the retry.
  t.at(7, 2)
  t.settle()
  t.at(5, 4)
  t.settle()
  t.lua('release() vim.api.nvim_win_set_cursor(0, { 7, 2 })')
  t.settle()
  t.lua('release()')
  t.expect({ { 2, 3, 4, 5, 6, 7 }, 0 })
  t.at(3, 4)
  t.settle()
  t.lua('release()')
  t.expect({ { 3, 4, 5 }, 2 })
  -- A failed parse leaves plain guides and is not repeated.
  t.keys('x')
  t.settle()
  t.lua('release("TIMEOUT")')
  t.expect({ {} })
  t.at(5, 4)
  t.settle()
  eq(t.lua('return #held'), 0)
  -- Wiped, closed or reconfigured while parsing.
  for _, action in ipairs({
    'local b = vim.api.nvim_get_current_buf() vim.cmd("enew!") vim.cmd("bwipeout! " .. b)',
    'vim.cmd("vsplit | wincmd p | close!")',
    'setup({ enable = false })',
  }) do
    t.lua('setup() held = {} vim.cmd("enew!")')
    t.buf(nested, 'lua')
    t.at(3, 4)
    t.settle()
    assert(t.lua('return #held') > 0)
    t.lua(action)
    t.lua('release()')
    t.settle()
  end
end)

screen('large file', function(t)
  local lines = {}
  for i = 1, 30000 do
    lines[i] = ('if x%d then print(%d) end'):format(i, i)
  end
  vim.list_extend(lines, { 'if x then', '  print(1)', 'end' })
  t.lua('setup()')
  t.buf(lines, 'lua')
  t.keys('Gk')
  assert(vim.wait(5000, function()
    return t.scope()[2] == 0
  end))
end)

screen('scope after animated scrolling', function(t)
  local lines = {}
  for i = 1, 400, 4 do
    vim.list_extend(lines, { ('function f%d()'):format(i), '  x()', '  y()', 'end' })
  end
  t.lua([[function _G.scroll(opts)
      require('decor').setup({ illuminate = { enable = false }, windows = { enable = false }, smooth_scroll = vim.tbl_deep_extend('force', {
        ignored_events = { 'WinScrolled', 'CursorMoved' }, animation = { duration = { half_page = 120 } } }, opts or {}) })
    end
    -- The rows of the function around the cursor, on the screen.
    function _G.expected()
      local out, first = {}, math.floor((vim.fn.line('.') - 1) / 4) * 4 + 1
      for row = first + 1, first + 2 do
        if row >= vim.fn.line('w0') and row <= vim.fn.line('w$') then out[#out + 1] = row - vim.fn.line('w0') + 1 end
      end
      return out
    end
    scroll()]])
  t.buf(lines, 'lua')
  local function check(what)
    assert(
      vim.wait(2000, function()
        return t.lua('return require("decor.animate").current() == nil')
      end),
      what
    )
    local want = t.lua('return expected()')
    local ok, err = pcall(t.expect, { want, want[1] and 0 })
    assert(ok, what .. ': ' .. tostring(err))
    -- No stale guide anywhere on the screen.
    t.lua([[for row = 1, vim.fn.line('w$') - vim.fn.line('w0') + 1 do
      local text = vim.fn.getline(vim.fn.line('w0') + row - 1)
      local cell = vim.api.nvim__inspect_cell(1, row - 1, 0)[1]
      assert(cell == (text:sub(1, 1) == ' ' and '▎' or text:sub(1, 1)), row .. ': ' .. cell .. ' ' .. text)
    end]])
    eq(t.lua('return vim.o.eventignore'), '')
  end
  for _, start in ipairs({ 101, 102, 103, 104 }) do
    t.at(start)
    t.keys('<C-d>')
    vim.wait(30)
    check('completed')
  end
  t.keys('<C-d>')
  vim.wait(50)
  t.lua('require("decor.animate").cancel()')
  check('cancelled')
  t.keys('<C-d>')
  vim.wait(50)
  t.keys('<C-u>')
  vim.wait(30)
  check('reversed')
  t.keys('<C-d>')
  vim.wait(50)
  t.keys('v')
  check('interrupted')
  t.keys('<Esc>')
  t.lua('vim.cmd("normal! Gzb12k")')
  t.settle()
  t.keys('<C-d>')
  vim.wait(30)
  check('cursor only')
  t.at(202)
  t.lua('vim.cmd("normal! zt")')
  t.settle()
  local failed = t.lua([[
    local animate = require('decor.animate')
    require('decor.scroll').move('<C-D>', 0)
    animate.current().apply = function() vim.api.nvim_win_set_cursor(0, { 207, 0 }) error('frame') end
    local job = animate.current()
    vim.wait(60, function() return animate.current() ~= job end)
    return vim.v.errmsg]])
  assert(failed:find('frame') or t.lua('return vim.fn.execute("messages")'):find('frame'))
  check('failed')
  t.lua('vim.cmd("messages clear") vim.v.errmsg = ""')
end)

-- Whatever happens, partial repaints must add up to what a full one shows.
screen('partial repaints match a full redraw', function(t)
  t.lua('setup()')
  t.buf({}, 'lua', 'set noequalalways scrolloff=0')
  t.lua([[
    math.randomseed(11)
    local pool = { 'if x then', '  y()', '', '    z()', 'end', '  end', 'local function f()', '      a = {', '  }', '\tb()', '' }
    local function some()
      local out = {}
      for i = 1, math.random(0, 4) do out[i] = pool[math.random(#pool)] end
      return out
    end
    _G.buf = vim.api.nvim_get_current_buf()
    local start = {}
    for i = 1, 60 do start[i] = pool[math.random(#pool)] end
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, start)
    vim.cmd('vsplit | wincmd l | normal! 20Gzt')
    vim.cmd('wincmd h')
    function _G.edit()
      for _ = 1, math.random(3) do
        local count = vim.api.nvim_buf_line_count(buf)
        local kind = math.random(6)
        if kind == 1 then
          vim.cmd('silent! undo')
        elseif kind == 2 then
          vim.api.nvim_win_set_cursor(0, { math.random(count), 0 })
        elseif kind == 3 then
          vim.cmd('normal! ' .. math.random(5) .. (math.random(2) == 1 and '\5' or '\25'))
        else
          local first = math.random(0, math.min(count, 40))
          vim.api.nvim_buf_set_lines(buf, first, math.min(count, first + math.random(0, 3)), false, some())
        end
      end
    end
    function _G.screen()
      local out = {}
      for row = 1, vim.o.lines - 1 do
        local cells = {}
        for col = 1, vim.o.columns do
          local cell = vim.api.nvim__inspect_cell(1, row - 1, col - 1)
          cells[col] = cell[1] .. ((cell[2] or {}).foreground == 0xff0000 and '!' or '')
        end
        out[row] = table.concat(cells)
      end
      return out
    end]])
  for i = 1, 80 do
    t.lua('edit()')
    t.settle()
    local partial = t.lua('return screen()')
    t.lua('vim.cmd("redraw!")')
    t.settle()
    local ok, err = pcall(eq, partial, t.lua('return screen()'))
    assert(ok, 'step ' .. i .. ': ' .. tostring(err))
  end
end)

screen('deleting across the start of the scope drops it', function(t)
  t.lua([[setup()
    -- Hold back the end of parsing, so only the old scope is known.
    _G.hold = false
    local tree = require('vim.treesitter.languagetree')
    local parse = tree.parse
    tree.parse = function(self, range, done)
      if done and hold then return parse(self, range, function() end) end
      return parse(self, range, done)
    end]])
  t.buf(nested, 'lua')
  t.at(3, 4)
  t.expect({ { 3, 4, 5 }, 2 })
  t.lua('hold = true vim.api.nvim_buf_set_lines(0, 0, 3, false, {})')
  t.expect({ {} })
end)

screen('a disabled ColorScheme callback defines nothing', function(t)
  t.lua('setup()')
  t.lua([[vim.cmd.colorscheme('default')
    setup({ enable = false })
    vim.cmd('highlight clear DecorIndent')]])
  t.settle()
  eq(t.lua('return vim.api.nvim_get_hl(0, { name = "DecorIndent" })'), {})
end)

screen('options set without OptionSet', function(t)
  t.lua('setup({ smart_cap = false, scope = { enable = false } })')
  t.buf({ 'a', '    b' }, 'text', 'set sw=4')
  t.cells({ 'a', '▎   b' })
  t.lua([[vim.api.nvim_create_autocmd('User', { callback = function() vim.bo.shiftwidth = 2 end })
    vim.cmd('doautocmd User CustomIndent')]])
  t.settle()
  t.lua('vim.cmd("redraw!")')
  t.cells({ 'a', '▎ ▎ b' })
end)
