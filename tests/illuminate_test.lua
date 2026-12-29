local source = require('decor.illuminate.source')

local function set(lines, row, col)
  vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
  vim.api.nvim_win_set_cursor(0, { row or 1, col or 0 })
end

local function scan()
  local buf = vim.api.nvim_get_current_buf()
  return source.scan(buf, source.word(), source.visible(buf))
end

test('word matches are case sensitive with ignorecase', function()
  local ignorecase = vim.o.ignorecase
  vim.o.ignorecase = true
  set({ 'foo Foo FOO foo' })
  eq(scan(), { { 0, 0, 0, 3, 1 }, { 0, 12, 0, 15, 1 } })
  vim.o.ignorecase = ignorecase
end)

test('word matches whole keywords', function()
  set({ 'foobar foo barfoo foo_ (foo) foo', 'foo' }, 1, 9)
  eq(scan(), { { 0, 7, 0, 10, 1 }, { 0, 24, 0, 27, 1 }, { 0, 29, 0, 32, 1 }, { 1, 0, 1, 3, 1 } })
  vim.bo.iskeyword = vim.bo.iskeyword .. ',-,\\'
  set({ [[a\b-c a a\b-c]] }, 1, 4)
  eq(source.word(), [[\C\V\<a\\b-c\>]])
  eq(scan(), { { 0, 0, 0, 5, 1 }, { 0, 8, 0, 13, 1 } })
end)

test('word matches multibyte text in byte columns', function()
  set({ 'é café cafés café' }, 1, 6)
  eq(scan(), { { 0, 3, 0, 8, 1 }, { 0, 16, 0, 21, 1 } })
end)

test('no keyword under cursor', function()
  for _, case in ipairs({ { '', 0 }, { 'foo bar', 3 }, { 'foo, bar', 3 }, { 'é → é', 3 } }) do
    set({ case[1] }, 1, case[2])
    eq(source.word(), nil)
  end
end)

test('visible lines merge two windows on one buffer', function()
  local buf = vim.api.nvim_get_current_buf()
  vim.cmd('split')
  local height = vim.api.nvim_win_get_height(0)
  vim.cmd('normal! gg')
  vim.cmd('wincmd w')
  vim.cmd('normal! 200Gzt')
  local other = vim.api.nvim_win_get_height(0)
  eq(source.visible(buf), { { 1, height }, { 200, 199 + other } })
  vim.cmd('normal! 5Gzt')
  eq(source.visible(buf), { { 1, 4 + other } })
  eq(source.visible(0), source.visible(buf))
  vim.cmd('tabnew')
  eq(source.visible(buf), {})
  vim.cmd('tabclose')
end)

test('visible lines include a partly displayed wrapped line', function()
  vim.wo.wrap = true
  local height = vim.api.nvim_win_get_height(0)
  local lines = vim.fn['repeat']({ 'foo' }, height - 1)
  table.insert(lines, 'foo ' .. ('x'):rep(vim.o.columns * 2))
  table.insert(lines, 'foo')
  set(lines)
  eq(source.visible(0), { { 1, height } })
  eq(#scan(), height)
end)

test('closed folds are not scanned', function()
  set(vim.fn['repeat']({ 'foo' }, 5000))
  vim.wo.foldmethod = 'manual'
  vim.cmd('3,4000fold')
  local height = vim.api.nvim_win_get_height(0)
  local intervals = source.visible(0)
  eq(intervals, { { 1, 2 }, { 4001, 3997 + height } })
  eq(#scan(), height - 1)
  vim.cmd('normal! zE')
end)

test('scan is limited to visible lines of a large buffer', function()
  set(vim.fn['repeat']({ 'foo' }, 100000))
  vim.cmd('normal! 50000Gzt')
  local height = vim.api.nvim_win_get_height(0)
  eq(source.visible(0), { { 50000, 49999 + height } })
  local refs = scan()
  eq(#refs, height)
  eq(refs[1], { 49999, 0, 49999, 3, 1 })
  eq(refs[height], { 49998 + height, 0, 49998 + height, 3, 1 })
end)

local a = vim.api
local light = require('decor.illuminate')
local function start(opts)
  local c = clock()
  light.clock = c
  require('decor').setup({ windows = { enable = false }, smooth_scroll = { enable = false }, illuminate = opts })
  return c
end
local function marks(buf)
  return a.nvim_buf_get_extmarks(buf or 0, a.nvim_get_namespaces().DecorIlluminate, 0, -1, { details = true })
end
local function fire(event)
  a.nvim_exec_autocmds(event, {})
end
local function move(col)
  a.nvim_win_set_cursor(0, { 1, col })
  fire('CursorMoved')
end

test('debounce, stable references and edit invalidation', function()
  set({ 'foo bar foo' })
  local c = start()
  eq({ c.delay, c.interval }, { 100, 0 })
  c.tick()
  move(4)
  move(8)
  eq(#marks(), 0)
  c.advance(100)
  local before = marks()
  eq(#before, 2)
  eq(before[1][4].priority, 199)
  eq(c.tick, nil)
  move(9)
  eq(c.tick, nil)
  move(0)
  eq(marks(), before)
  assert(c.tick)
  move(4)
  eq(#marks(), 0)
  c.advance(100)
  eq(#marks(), 1)
  a.nvim_set_current_line('bar bar')
  fire('TextChanged')
  eq(#marks(), 0)
  c.advance(100)
  eq(#marks(), 2)
  vim.bo.filetype = 'dirbuf'
  eq(#marks(), 0)
  eq(c.tick, nil)
end)

test('current exclusion and colors', function()
  set({ 'foo foo' })
  a.nvim_set_hl(0, 'DecorIlluminateRead', { link = 'Comment' })
  local c = start({ under_cursor = false })
  fire('ColorScheme')
  eq(a.nvim_get_hl(0, { name = 'DecorIlluminateRead' }).link, 'Comment')
  a.nvim_set_hl(0, 'DecorIlluminateRead', { link = 'LspReferenceRead' })
  c.advance(100)
  eq(marks()[1][3], 4)
  move(4)
  eq(marks()[1][3], 0)
  eq(#marks(), 1)
end)

test('rescan only a changed view', function()
  vim.cmd('normal! 20Gzt')
  local c = start()
  c.advance(100)
  fire('WinScrolled')
  eq(c.tick, nil)
  vim.cmd('normal! zb')
  fire('WinScrolled')
  c.advance(100)
  eq(marks()[1][2], 0)
end)

-- In-process LSP transport. Keep highlight replies under test control.
local function server(encoding, supported)
  local s = { pending = {}, cancelled = 0 }
  local id = 0
  local client = assert(vim.lsp.start({
    name = 'decor-test-' .. encoding,
    cmd = function(dispatch)
      local closed = false
      return {
        is_closing = function()
          return closed
        end,
        terminate = function()
          closed = true
          dispatch.on_exit(0, 0)
        end,
        notify = function(method)
          if method == '$/cancelRequest' then
            s.cancelled = s.cancelled + 1
          end
          return true
        end,
        request = function(method, params, reply)
          id = id + 1
          if method == 'initialize' then
            vim.schedule(function()
              reply(
                nil,
                { capabilities = { positionEncoding = encoding, documentHighlightProvider = supported ~= false } }
              )
            end)
          elseif method == 'textDocument/documentHighlight' then
            table.insert(s.pending, { reply = reply, pos = params.position })
          end
          return true, id
        end,
      }
    end,
  }, {
    reuse_client = function()
      return false
    end,
  }))
  assert(vim.wait(1000, function()
    return vim.lsp.buf_is_attached(0, client) and vim.lsp.get_client_by_id(client).initialized
  end))
  function s.stop()
    vim.lsp.get_client_by_id(client):stop(true)
    assert(vim.wait(1000, function()
      return not vim.lsp.get_client_by_id(client)
    end))
  end
  return s
end

local function ref(col, kind, row)
  return {
    kind = kind,
    range = {
      start = { line = row or 0, character = col },
      ['end'] = {
        line = row or 0,
        character = col + 3,
      },
    },
  }
end

test('server attach, encodings, union and detach', function()
  set({ '😀 foo foo foo' }, 1, 5)
  local c = start()
  c.advance(100)
  eq(#marks(), 3)
  local servers = {}
  for _, enc in ipairs({ 'utf-8', 'utf-16', 'utf-32' }) do
    table.insert(servers, server(enc))
  end
  c.advance(100)
  for i, col in ipairs({ 5, 3, 2 }) do
    local req = servers[i].pending[1]
    eq(req.pos.character, col)
    req.reply(nil, { ref(col), ref(col, 99), ref(col + 4 * (i - 1), i), ref(0, 1, 100) })
  end
  for i, kind in ipairs({ 'Text', 'Read', 'Write' }) do
    local m = marks()[i]
    eq({ m[3], m[4].end_col, m[4].hl_group }, { 5 + 4 * (i - 1), 8 + 4 * (i - 1), 'DecorIlluminate' .. kind })
  end
  eq(#marks(), 3)
  for _, s in ipairs(servers) do
    s.stop()
  end
  c.advance(100)
  eq(marks()[2][4].hl_group, 'DecorIlluminateText')
end)

test('server errors, cancellation and stale replies', function()
  set({ 'foo foo' })
  local s = server('utf-16')
  local c = start()
  c.advance(100)
  s.pending[1].reply(nil, {})
  eq(#marks(), 0)
  move(4)
  c.advance(100)
  s.pending[2].reply({ code = -32603, message = 'error' })
  eq(#marks(), 0)
  for i, change in ipairs({
    function()
      move(4)
    end,
    function()
      a.nvim_set_current_line('foo bar')
      fire('TextChanged')
    end,
    function()
      vim.cmd('enew!')
    end,
  }) do
    move(0)
    c.advance(100)
    eq(c.tick, nil)
    change()
    assert(s.cancelled >= i)
    s.pending[i + 2].reply(nil, { ref(0) })
    eq(#marks(), 0)
  end
  s.stop()
end)

test('malformed server entries are ignored', function()
  set({ 'foo foo' })
  local s = server('utf-8')
  local c = start()
  c.advance(100)
  local point = { line = 0, character = 0 }
  s.pending[1].reply(nil, {
    vim.NIL,
    {},
    { range = vim.NIL },
    { range = { start = point } },
    { range = { ['end'] = point } },
    { range = { start = vim.NIL, ['end'] = point } },
    { range = { start = { character = 0 }, ['end'] = point } },
    { range = { start = point, ['end'] = { line = 0 } } },
    { range = { start = point, ['end'] = { line = '0', character = 3 } } },
    ref(4),
  })
  eq(#marks(), 1)
  eq(marks()[1][3], 4)
  s.stop()
end)

test('index picks the first containing reference in sorted order', function()
  set({ 'abcdefghijklmnop' })
  local refs = { { 0, 0, 0, 10, 1 }, { 0, 2, 0, 4, 1 }, { 0, 12, 0, 14, 1 } }
  for col, expected in pairs({ [0] = 1, [3] = 1, [9] = 1, [12] = 3, [13] = 3 }) do
    a.nvim_win_set_cursor(0, { 1, col })
    eq(light.index(refs), expected)
  end
  for _, col in ipairs({ 10, 11, 14 }) do
    a.nvim_win_set_cursor(0, { 1, col })
    eq(light.index(refs), nil)
  end
  eq(light.index({}), nil)
end)

test('expiry queued before a restart does not look up early', function()
  set({ 'foo foo' })
  local c = start()
  local schedule, queued = c.schedule, {}
  c.schedule = function(fn)
    table.insert(queued, fn)
  end
  c.tick()
  light.settle()
  queued[1]()
  eq(#marks(), 0)
  assert(c.tick)
  c.schedule = schedule
  c.advance(100)
  eq(#marks(), 2)
end)

test('unsupported client falls back silently', function()
  set({ 'foo foo' })
  local s = server('utf-8', false)
  local c = start()
  local notify = vim.notify
  vim.notify = function()
    error('unexpected notification')
  end
  c.advance(100)
  vim.notify = notify
  eq(#marks(), 2)
  eq(#s.pending, 0)
  s.stop()
end)

test('toggle, reset and disable cancel pending work', function()
  set({ 'foo foo' })
  local c = start({ keymaps = { toggle = 'gT' } })
  c.advance(100)
  eq(#marks(), 2)
  a.nvim_feedkeys('gT', 'xt', false)
  eq(#marks(), 0)
  move(4)
  eq(c.tick, nil)
  light.toggle()
  c.advance(100)
  eq(#marks(), 2)
  light.toggle()
  c = start()
  c.advance(100)
  eq(#marks(), 2)
  local s = server('utf-8')
  c.advance(100)
  eq(#s.pending, 1)
  start({ enable = false })
  eq(c.live, 0)
  light.toggle()
  s.pending[1].reply(nil, { ref(0) })
  eq(#marks(), 0)
  eq(s.cancelled, 1)
  s.stop()
end)

test('README defaults match setup', function()
  local example = table.concat(vim.fn.readfile('README.md'), '\n'):match('All default options.-```lua(.-)```')
  assert(loadstring(example))()
  eq(require('decor').config, require('decor.config')())
end)

local function keys(input)
  a.nvim_feedkeys(vim.keycode(input), 'xt', false)
end

test('counted jumps before debounce, jumplist, offscreen and wrapscan', function()
  set(vim.fn['repeat']({ 'foo' }, 100))
  start()
  vim.cmd('clearjumps')
  keys('2<a-n>')
  eq(a.nvim_win_get_cursor(0), { 3, 0 })
  keys('<C-o>')
  eq(a.nvim_win_get_cursor(0), { 1, 0 })
  keys('<a-p>')
  eq(a.nvim_win_get_cursor(0), { 100, 0 })
  vim.o.wrapscan = false
  keys('<a-n>')
  eq(a.nvim_win_get_cursor(0), { 100, 0 })
  keys('99<a-p>')
  eq(a.nvim_win_get_cursor(0), { 1, 0 })
  keys('100<a-n>')
  eq(a.nvim_win_get_cursor(0), { 1, 0 })
  vim.o.wrapscan = true
  set({ 'foo, foo' }, 1, 3)
  vim.cmd('clearjumps')
  keys('<a-n>')
  eq(a.nvim_win_get_cursor(0), { 1, 3 })
  eq(vim.fn.getjumplist()[1], {})
end)

test('jump uses only server references', function()
  set({ 'foo foo foo' })
  local s = server('utf-8')
  local c = start()
  keys('<a-n>')
  eq(a.nvim_win_get_cursor(0), { 1, 0 })
  c.advance(100)
  s.pending[1].reply(nil, { ref(8), ref(0) })
  keys('<a-n>')
  eq(a.nvim_win_get_cursor(0), { 1, 8 })
  light.toggle()
  keys('<a-p>')
  eq(a.nvim_win_get_cursor(0), { 1, 8 })
  s.stop()
end)

test('jump cache is cleared on disable and buffer wipe', function()
  local jump = require('decor.illuminate.jump')
  local function cache()
    vim.cmd('enew!')
    set({ 'foo foo' })
    start()
    keys('<a-n>')
    eq(jump.cached(), a.nvim_get_current_buf())
  end
  cache()
  start({ enable = false })
  eq(jump.cached(), nil)
  cache()
  local buf = a.nvim_get_current_buf()
  vim.cmd('enew!')
  eq(jump.cached(), buf)
  vim.cmd('bwipeout! ' .. buf)
  eq(jump.cached(), nil)
end)

test('multibyte reference operators and visual direction', function()
  start()
  local old = vim.o.selection
  for _, selection in ipairs({ 'inclusive', 'exclusive' }) do
    vim.o.selection = selection
    for _, action in ipairs({ 'd<a-i>', 'c<a-i>X<Esc>', 'vl<a-i>d', 'vhh<a-i>d', 'v<a-i>d' }) do
      set({ 'a café!' }, 1, 4)
      keys(action)
      eq(a.nvim_get_current_line(), action:sub(1, 1) == 'c' and 'a X!' or 'a !')
      eq(vim.fn.mode(), 'n')
    end
    set({ 'a café' }, 1, 3)
    keys('v<a-i>y')
    eq(vim.fn.getreg('"'), 'café')
    set({ 'a b' }, 1, 1)
    keys('c<a-i>')
    eq(vim.fn.mode(), 'n')
    eq(a.nvim_get_current_line(), 'a b')
  end
  vim.o.selection = old
end)

test('README reference mappings', function()
  local defaults = require('decor.config')().illuminate.keymaps
  local documented = {}
  for _, line in ipairs(vim.fn.readfile('README.md')) do
    local key, action = line:match('^| `(<a%-%a>)` .- | `(%a+)` |$')
    if key then
      documented[action] = key
    end
    if line:match('^| Unmapped .* `toggle` |$') then
      documented.toggle = false
    end
  end
  eq(documented, defaults)
end)

local motion = require('decor.animate')
local function scrolling()
  local c, animation = clock(), clock()
  light.clock, motion.clock = c, animation
  require('decor').setup({
    windows = { enable = false },
    smooth_scroll = {
      ignored_events = { 'WinScrolled', 'CursorMoved' },
    },
  })
  c.advance(100)
  return c, animation
end

test('held suppressed scroll refreshes once at the final position', function()
  local lines = {}
  for i = 1, 500 do
    lines[i] = 'item' .. i
  end
  set(lines)
  local c, animation = scrolling()
  local old = marks()
  eq(old[1][2], 0)
  local count = 0
  local scan = source.scan
  source.scan = function(...)
    count = count + 1
    return scan(...)
  end
  light.event()
  for _ = 1, 3 do
    keys('<C-d>')
    assert(motion.current())
    animation.advance(120)
    c.advance(120)
    eq(count, 0)
    eq(marks(), old)
  end
  animation.advance(1000)
  eq(motion.current(), nil)
  c.advance(100)
  c.advance(100)
  eq(count, 1)
  source.scan = scan
  eq(marks()[1][2], a.nvim_win_get_cursor(0)[1] - 1)
  assert(marks()[1][2] > 0)
end)

test('settle on cancellation, retarget and error but not resize', function()
  local c, animation = scrolling()
  local function refreshed()
    assert(c.tick)
    c.advance(100)
    eq(c.tick, nil)
  end
  keys('<C-d>')
  animation.advance(80)
  motion.cancel()
  refreshed()
  keys('<C-d>')
  keys('<C-u>')
  assert(c.tick)
  c.advance(100)
  animation.advance(1000)
  refreshed()
  local function fail()
    error('test frame error')
  end
  eq(pcall(motion.start, { kind = 'scroll', duration = 100, steps = 10, apply = fail }), false)
  refreshed()
  motion.start({ kind = 'resize', duration = 0, steps = 2, apply = function() end })
  eq(c.tick, nil)
end)

test('jump stops a scroll including queued frames', function()
  local _, animation = scrolling()
  keys('<C-d>')
  animation.advance(80)
  animation.tick()
  local row = a.nvim_win_get_cursor(0)[1]
  keys('<a-n>')
  eq(motion.current(), nil)
  eq(a.nvim_win_get_cursor(0)[1], row + 1)
  local view = vim.fn.winsaveview()
  animation.advance(500)
  eq(vim.fn.winsaveview(), view)
end)

test('README performance example', function()
  local example = table.concat(vim.fn.readfile('README.md'), '\n'):match('### Animation and performance.-```lua(.-)```')
  assert(loadstring(example))()
  eq(require('decor').config.smooth_scroll.ignored_events, { 'WinScrolled', 'CursorMoved' })
end)
