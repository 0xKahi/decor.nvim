local tui = dofile('tests/tui.lua')
local function screen(name, fn, opts)
  test(name, function()
    tui(function(t)
      t.lua([[
        vim.api.nvim_set_hl(0, 'One', { fg = '#000001' })
        vim.api.nvim_set_hl(0, 'Two', { fg = '#000002' })]])
      fn(t)
    end, opts)
  end)
end
local code = { 'a', '  b', '    c', '', '    d', '  end', 'e', '', '' }
local drawn = { 'a', '▎ b', '▎ ▎ c', '▎ ▎', '▎ ▎ d', '▎ end', 'e', '', '' }
local plain = { 'a', '  b', '    c', '', '    d', '  end', 'e', '', '' }

test('the screen helper reports wrong cells and cleans up', function()
  local pids
  local ok, err = pcall(tui, function(t)
    pids = t.pids
    t.lua('setup()')
    t.buf(code, 'text')
    t.cells({ 'a', '▎ x' })
  end)
  eq(ok, false)
  assert(err:find('▎ b', 1, true) and err:find('▎ x', 1, true), err)
  eq(#pids, 2)
  for _, pid in ipairs(pids) do
    eq(vim.uv.kill(pid, 0) == 0, false)
  end
end)

screen('float setup invalidates guides without flushing intermediate frames', function(t)
  local requests = t.lua([[
    setup({ scope = { enable = false } })
    local a = vim.api
    local buf = a.nvim_create_buf(false, true)
    local win = a.nvim_open_win(buf, false, { relative = 'cursor', row = 1, col = 0, width = 8, height = 1 })
    local redraw, requests = a.nvim__redraw, {}
    a.nvim__redraw = function(opts)
      requests[#requests + 1] = opts
      return redraw(opts)
    end
    local ok, err = pcall(function()
      vim.wo[win].wrap = false
      vim.wo[win].foldenable = false
      vim.bo[buf].filetype = 'completion'
      a.nvim_win_set_config(win, { relative = 'editor', row = 3, col = 5 })
    end)
    a.nvim__redraw = redraw
    a.nvim_win_close(win, true)
    assert(ok, err)
    return { buf, requests }
  ]])
  eq(requests[2], {
    { valid = false, flush = false },
    { valid = false, flush = false },
    { buf = requests[1], valid = false, flush = false },
  })
end)

screen('guides leave the buffer alone', function(t)
  t.lua('setup()')
  t.buf(code)
  t.cells(drawn)
  eq(t.lua('return vim.bo.modified'), false)
  eq(t.lua('return vim.api.nvim_buf_get_lines(0, 0, -1, false)'), code)
  eq(t.lua('return #vim.api.nvim_buf_get_extmarks(0, -1, 0, -1, {})'), 0)
  t.lua('vim.bo.shiftwidth = 4')
  t.cells({ 'a', '▎ b', '▎ ▎ c' }) -- the first continues at the level of b
  t.lua('setup({ smart_cap = false })')
  t.buf({ 'a', '        b', '\tc', '  \t \td' }, 'text', 'set sw=4 ts=8')
  t.cells({ 'a', '▎   ▎   b', '▎       c', '▎ ▎     ▎▎      d' })
  t.lua('vim.bo.tabstop = 4')
  t.cells({ 'a', '▎   ▎   b', '▎   c', '▎ ▎ ▎▎  d' })
  t.lua('vim.bo.vartabstop = "3,5"')
  t.cells({ 'a', '▎   ▎   b', '▎  c', '▎ ▎▎▎   d' })
end)

screen('characters and highlight groups cycle by level', function(t)
  t.lua([[setup({ char = { '1', '2' }, tab_char = 't', highlight = { 'One', 'Two' }, scope = { enable = false } })]])
  t.buf({ 'a', '  b', '    c', '      d', '\t\te' }, 'text', 'set ts=2')
  t.cells({ 'a', '1 b', '1 2 c', '1 2 1 d', 't t e' })
  eq(t.hl(4, 1).foreground, 1)
  eq(t.hl(4, 3).foreground, 2)
  eq(t.hl(4, 5).foreground, 1)
  eq(t.hl(5, 3).foreground, 2)
end)

screen('highlight defaults', function(t)
  local function fg(name)
    return t.lua('return vim.api.nvim_get_hl(0, { name = ..., link = false }).fg', name)
  end
  local function guide(color)
    t.settle()
    eq(t.hl(2, 1).foreground, color)
  end
  t.lua('vim.api.nvim_set_hl(0, "Whitespace", { fg = "#000010", italic = true }) setup()')
  t.buf(code)
  guide(16)
  -- Styles below a guide do not show through.
  t.lua([[vim.api.nvim_set_hl(0, 'Loud', { underline = true, bold = true })
    vim.api.nvim_buf_set_extmark(0, vim.api.nvim_create_namespace('x'), 1, 0, { end_col = 2, hl_group = 'Loud' })]])
  t.settle()
  eq({ t.hl(2, 1).underline, t.hl(2, 1).bold, t.hl(2, 1).italic }, { nil, nil, true })
  -- Existing Ibl groups win over the colorscheme.
  t.lua('vim.api.nvim_set_hl(0, "IblIndent", { fg = "#000011" }) setup()')
  guide(17)
  t.lua('vim.cmd.colorscheme("habamax")')
  guide(fg('Whitespace'))
  local old = fg('Whitespace')
  t.lua('vim.cmd.colorscheme("blue")')
  assert(fg('Whitespace') ~= old)
  guide(fg('Whitespace'))
  -- Other plugins may define their groups after ours.
  t.lua([[vim.api.nvim_create_autocmd('ColorScheme', { callback = function()
    vim.api.nvim_set_hl(0, 'IblIndent', { fg = '#000012' }) end }) vim.cmd.colorscheme('habamax')]])
  guide(18)
  t.lua('vim.api.nvim_set_hl(0, "DecorIndent", { fg = "#000013" })')
  guide(19)
  t.lua('setup()')
  guide(19)
end)

screen('ignored buffers', function(t)
  t.lua('setup()')
  t.buf(code, '')
  t.cells(plain)
  t.lua('vim.bo.filetype = "text"')
  t.cells(drawn)
  for _, ft in ipairs({ 'help', 'man', 'text.help', 'TelescopePrompt' }) do
    t.lua('vim.bo.filetype = ...', ft)
    t.cells(plain)
  end
  t.lua('vim.bo.filetype = "text.lua"')
  t.cells(drawn)
  for _, bt in ipairs({ 'nofile', 'quickfix', 'prompt' }) do
    t.lua('vim.cmd("set buftype=" .. ...)', bt)
    t.cells(plain)
  end
  t.lua('vim.cmd("set buftype=")')
  t.cells(drawn)
  t.lua([[setup({ ignore = { filetype = { 'markdown', help = false } } })]])
  t.lua('vim.bo.filetype = "markdown"')
  t.cells(plain)
  t.lua('vim.bo.filetype = "help"')
  t.cells(drawn)
  t.lua('vim.bo.filetype = "man"')
  t.cells(plain)
  -- A buffer in another window.
  t.lua([[setup() vim.bo.filetype = 'text' _G.buf = vim.api.nvim_get_current_buf() vim.cmd('new | resize 3')]])
  t.settle()
  local row = t.lua('return vim.fn.win_screenpos(2)[1]')
  eq(t.row(row + 1), '▎ b')
  t.lua('vim.bo[buf].filetype = "man"')
  t.settle()
  eq(t.row(row + 1), '  b')
  t.lua('vim.bo[buf].filetype = "text"')
  t.settle()
  eq(t.row(row + 1), '▎ b')
end)

screen('disabling and repeating setup', function(t)
  t.buf(code)
  local keymaps = t.lua('return #vim.api.nvim_get_keymap("")')
  t.lua('setup() setup()')
  t.cells(drawn)
  local events = t.lua('return #vim.api.nvim_get_autocmds({ group = "Decor" })')
  t.lua('setup()')
  eq(t.lua('return #vim.api.nvim_get_autocmds({ group = "Decor" })'), events)
  eq(t.lua('return #vim.api.nvim_get_keymap("")'), keymaps)
  eq(t.lua('return pcall(setup, { char = {} })'), false)
  t.lua('vim.cmd("redraw!")')
  t.cells(drawn)
  eq(t.lua('return #vim.api.nvim_get_autocmds({ group = "Decor" })'), events)
  t.lua('setup({ enable = false })')
  t.cells(plain)
  eq(t.lua('return vim.api.nvim_get_autocmds({ group = "Decor" })'), {})
  eq(t.lua('return require("decor.indent").retained()'), { buffers = 0, windows = 0 })
end)

screen('listchars', function(t)
  t.lua('setup({ smart_cap = false, scope = { enable = false } })')
  t.buf({ 'a', '        b', 'c', '\td', '    ', '', 'e' }, 'text', 'set sw=4 ts=4 list')
  t.lua('vim.cmd([[set listchars=lead:.,trail:-,tab:>~<]])')
  t.cells({ 'a', '▎...▎...b', 'c', '>~~<d', '▎---', '', 'e' })
  t.lua([[setup({ tab_char = '|', smart_cap = false, scope = { enable = false } })]])
  t.cells({ 'a', '▎...▎...b', 'c', '|~~<d', '▎---', '', 'e' })
  t.lua('vim.cmd("vsplit") vim.opt_local.listchars = { lead = "x", tab = "> " }')
  t.settle()
  eq(t.row(2, 1, 9), '▎xxx▎xxxb')
  eq(t.row(2, 22, 30), '▎...▎...b')
end)

-- With empty guide characters every cell must look as if the plugin were off.
screen('cells between guides match Neovim', function(t)
  math.randomseed(3)
  local lines = { 'x' }
  for i = 2, 13 do
    local space = {}
    for _ = 1, math.random(0, 7) do
      space[#space + 1] = math.random(4) == 1 and '\t' or ' '
    end
    lines[i] = table.concat(space) .. (i % 4 == 0 and '' or 'x')
  end
  for i = 1, 4 do
    lines[#lines + 1] = (' '):rep(i) .. (i % 2 == 0 and 'x' or '')
  end
  t.buf(lines, 'text', 'set list ts=4')
  t.lua('vim.api.nvim_win_set_cursor(0, { 1, 0 })')
  for _, chars in ipairs({
    'tab:> ',
    'tab:>~<,space:_',
    'lead:.,trail:-,tab:>-',
    'multispace:abc,space:_,tab:>-',
    'leadmultispace:abc,lead:.,tab:>-',
    'leadmultispace:abc,space:_,trail:-',
    'leadtab:123,tab:456,lead:.',
    'leadtab:12,tab:456,multispace:ab',
    'eol:$,nbsp:+',
    [[space:\u00b7,tab:\u2192\x2d]],
  }) do
    for _, view in ipairs({ 'nowrap | normal! 0', 'nowrap sidescroll=1 | normal! 3zl' }) do
      t.lua('vim.o.listchars = ... setup({ enable = false })', chars)
      t.lua('vim.cmd("set " .. ...)', view)
      t.settle()
      local native = {}
      for i = 1, 13 do
        native[i] = t.row(i)
      end
      t.lua([[setup({ char = '', tab_char = '', scope = { enable = false } })]])
      t.cells(native)
    end
  end
end)

screen('horizontal scroll', function(t)
  t.lua('setup({ smart_cap = false })')
  t.buf({ 'abcdefgh', '      bcdefghi', '    cdefghijk', '' }, 'text')
  t.lua('vim.cmd("set sidescrolloff=0 | normal! j$") vim.fn.winrestview({ leftcol = 3 })')
  t.cells({ 'defgh', ' ▎ bcdefghi', ' cdefghijk' })
  t.lua('vim.fn.winrestview({ leftcol = 2 })')
  t.cells({ 'cdefgh', '▎ ▎ bcdefghi', '▎ cdefghijk' })
  t.lua('vim.fn.winrestview({ leftcol = 9 })')
  t.cells({ '', 'efghi', 'hijk' })
end)

screen('wrapped lines', function(t)
  local text = ('word '):rep(14)
  t.lua('setup({ smart_cap = false })')
  t.buf({ 'a', '    ' .. text, '  b' }, 'text', 'set wrap breakindent')
  local repeated = {
    'a',
    '▎ ▎ word word word word word word word w',
    '▎ ▎ ord word word word word word word',
    '▎ b',
  }
  t.cells(repeated)
  for _, value in ipairs({ 'sbr', 'column:4', 'shift:-2' }) do
    t.lua('vim.wo.breakindentopt = ...', value)
    t.settle()
    eq(t.row(2, 1, 4), '▎ ▎')
    assert(not t.row(3):find('▎'), value .. ': ' .. t.row(3))
  end
  t.lua('vim.wo.breakindentopt = "shift:2"')
  t.settle()
  eq(t.row(3), '▎ ▎   ord word word word word word word')
  -- Text would take the place of indentation that 'min' cuts short.
  t.lua('vim.wo.breakindentopt = "min:38"')
  t.settle()
  assert(not t.row(3):find('▎'), t.row(3))
  t.lua('vim.wo.breakindentopt = "" vim.wo.breakindent = false')
  t.settle()
  assert(not t.row(3):find('▎'), t.row(3))
  t.lua('vim.wo.breakindent = true setup({ smart_cap = false, repeat_linebreak = false })')
  t.settle()
  assert(not t.row(3):find('▎'), t.row(3))
  -- The first row of the window starts in the middle of a line.
  t.lua('setup({ smart_cap = false }) vim.wo.smoothscroll = true')
  t.buf({ '      ' .. text .. text, '  b' }, 'text')
  t.keys('gg<C-e>')
  t.settle()
  eq(t.row(2, 1, 6), '▎ ▎ ▎')
  eq(t.row(1, 4, 6), ' ▎')
  t.lua('vim.wo.breakindent = false')
  t.settle()
  assert(not t.row(1):find('▎') and not t.row(2):find('▎'), t.row(1))
end)

screen('closed folds', function(t)
  t.lua('setup({ scope = { enable = false } })')
  t.buf(code, 'text', [[set foldmethod=manual foldtext='\ \ folded' fillchars+=fold:\ ]])
  t.lua('vim.cmd("2,5fold")')
  t.cells({ 'a', '  folded', '▎ end', 'e' })
  t.lua('vim.wo.foldtext = ""')
  t.cells({ 'a', '▎ b', '▎ end', 'e' })
  -- In a window that is not current.
  t.lua([[vim.wo.foldtext = "'  folded'" vim.cmd('vnew')]])
  t.settle()
  eq(t.row(2, 22), '  folded')
  eq(t.row(3, 22), '▎ end')
  t.lua('vim.wo[vim.fn.win_getid(2)].foldtext = ""')
  t.settle()
  eq(t.row(2, 22), '▎ b')
  t.lua('vim.cmd("wincmd l | normal! zR")')
  t.settle()
  eq(t.row(4, (t.lua('return vim.fn.win_screenpos(0)[2]'))), '▎ ▎')
end)

screen('edits elsewhere leave closed folds alone', function(t)
  t.lua('setup({ smart_cap = false, scope = { enable = false } })')
  t.buf({ 'a', '  b', '', '  c', '  d', 'e', 'f', 'g' }, 'text', 'set foldmethod=manual')
  t.settle()
  t.lua('vim.cmd("2,5fold")')
  t.settle()
  -- Rows inside the fold change their guides without being shown.
  t.lua([[_G.asked = 0
    local redraw = vim.api.nvim__redraw
    vim.api.nvim__redraw = function(...) asked = asked + 1 return redraw(...) end
    vim.bo.shiftwidth = 1]])
  t.settle()
  t.lua('asked = 0 vim.api.nvim_buf_set_lines(0, 7, 8, false, { "h" })')
  t.settle()
  eq(t.lua('return asked'), 0)
end)

screen('a long closed fold is cheap', function(t)
  t.lua('setup()')
  local lines = {}
  for i = 1, 20000 do
    lines[i] = '    x'
  end
  t.buf(lines, 'text')
  local read = t.lua([[
    local get, n = vim.api.nvim_buf_get_lines, 0
    vim.api.nvim_buf_get_lines = function(...) local out = get(...) n = n + #out return out end
    vim.wo.foldtext = ''
    vim.cmd('5,19990fold | redraw!')
    return n]])
  assert(read < 1500, read)
  t.settle()
  eq(t.row(6), '▎ ▎ x')
end)

screen('rows that depend on an edit', function(t)
  t.lua('setup()')
  t.buf(code)
  t.cells(drawn)
  local function set(first, last, lines)
    t.lua('vim.api.nvim_buf_set_lines(buf, ...)', first, last, false, lines)
  end
  t.lua('_G.buf = vim.api.nvim_get_current_buf()')
  set(4, 5, { '      d' })
  t.cells({ 'a', '▎ b', '▎ ▎ c', '▎ ▎ ▎', '▎ ▎ ▎ d', '▎ end', 'e' })
  set(1, 1, { '', '' })
  t.cells({ 'a', '▎', '▎', '▎ b', '▎ ▎ c', '▎ ▎ ▎', '▎ ▎ ▎ d', '▎ end', 'e' })
  set(1, 3, {})
  t.cells({ 'a', '▎ b', '▎ ▎ c', '▎ ▎ ▎', '▎ ▎ ▎ d', '▎ end', 'e' })
  set(4, 5, {})
  t.cells({ 'a', '▎ b', '▎ ▎ c', '▎ ▎', '▎ end', 'e', '', '' })
  -- Insertion and a dependent change in one redraw.
  set(0, -1, { 'a', '    b', '', '', '    c', 'd' })
  t.cells({ 'a', '▎   b', '▎', '▎', '▎   c', 'd' })
  t.lua([[vim.api.nvim_buf_set_lines(buf, 0, 0, false, { 'x' })
    vim.api.nvim_buf_set_lines(buf, 5, 6, false, { '  c' })]])
  t.cells({ 'x', 'a', '▎   b', '▎', '▎', '▎ c', 'd' })
  t.lua('vim.cmd("undo")')
  t.settle()
  -- The change is below the view, the blank line in it.
  local long = { 'a' }
  for i = 2, 40 do
    long[i] = i > 11 and i < 20 and '' or '  x'
  end
  t.buf(long)
  t.settle()
  eq(t.row(14), '')
  eq(t.row(13), '▎')
  t.lua('vim.api.nvim_buf_set_lines(buf, 19, 20, false, { "x" })')
  t.settle()
  eq(t.row(13), '')
  -- Typing in a real terminal.
  t.buf({ 'a', '  b', '', 'c' })
  t.keys('4GI    ')
  t.cells({ 'a', '▎ b', '▎ ▎', '▎ ▎ c' })
  t.keys('\127\127x<CR>  z<Esc>')
  t.cells({ 'a', '▎ b', '', 'x', '▎ zc' })
  t.lua('_G.before = redraws')
  vim.wait(100)
  eq(t.lua('return redraws - before'), 0)
end)

screen('visible non-current guides update without further input', function(t)
  t.lua('setup({ smart_cap = false, scope = { enable = false } })')
  t.buf({ 'a', '        b' })
  t.lua([[_G.buf = vim.api.nvim_get_current_buf()
    vim.cmd('rightbelow vnew')]])
  t.cells({ 'a', '▎ ▎ ▎ ▎ b' }, 1, 9)
  t.lua('vim.bo[buf].shiftwidth = 4')
  t.cells({ 'a', '▎   ▎   b' }, 1, 9)
  t.lua('vim.bo[buf].filetype = "help"')
  t.cells({ 'a', '        b' }, 1, 9)
  t.lua('vim.bo[buf].filetype = "text"')
  t.cells({ 'a', '▎   ▎   b' }, 1, 9)
end)

screen('edits outside the current window', function(t)
  t.lua('setup()')
  t.buf(code, 'text', 'set noequalalways')
  t.lua([[_G.buf = vim.api.nvim_get_current_buf() vim.cmd('vsplit | wincmd h | vnew')
    vim.api.nvim_buf_set_lines(buf, 4, 5, false, { '      d' })]])
  t.settle()
  local cols = t.lua('return { vim.fn.win_screenpos(2)[2], vim.fn.win_screenpos(3)[2] }')
  eq(#cols, 2)
  for _, col in ipairs(cols) do
    eq(t.row(4, col, col + 5), '▎ ▎ ▎')
  end
  t.lua('vim.bo[buf].shiftwidth = 3')
  t.settle()
  for _, col in ipairs(cols) do
    eq(t.row(2, col, col + 5), '▎ b')
    eq(t.row(5, col, col + 5), '▎ ▎ ▎')
  end
  t.lua('setup({ smart_cap = false }) vim.bo[buf].shiftwidth = 3')
  t.settle()
  for _, col in ipairs(cols) do
    eq(t.row(5, col, col + 5), '▎ ▎ ▎')
  end
end, { columns = 90 })

screen('nothing is retained', function(t)
  local function timers()
    return t.lua([[local n = 0
      vim.uv.walk(function(h) if h:get_type() == 'timer' and h:is_active() then n = n + 1 end end)
      return n]])
  end
  local before = timers()
  t.lua('setup()')
  t.buf(code)
  t.settle()
  t.lua('vim.cmd("vsplit | split | vnew")')
  t.buf(code)
  t.settle()
  eq(t.lua('return require("decor.indent").retained()'), { buffers = 2, windows = 4 })
  t.lua('vim.cmd("only! | %bwipeout!")')
  t.settle()
  -- The unnamed buffer that is left has no filetype, so no layout.
  eq(t.lua('return require("decor.indent").retained()'), { buffers = 0, windows = 1 })
  eq(timers(), before)
end)
