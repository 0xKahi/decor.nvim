local p = require('decor')
local m = require('decor.animate')
local scroll = require('decor.scroll')
local both = { hide_cursor = true, ignored_events = { 'WinScrolled', 'CursorMoved' } }
local function start()
  scroll.move('<C-D>', 0)
end

test('independent temporary scroll options', function()
  local original, ve = vim.o.guicursor, vim.o.virtualedit
  local c = clock()
  m.clock = c
  for _, opts in ipairs({
    { hide_cursor = 1 },
    { ignored_events = false },
    { ignored_events = { a = true } },
    { ignored_events = { 'BufEnter' } },
  }) do
    eq(pcall(p.setup, { smooth_scroll = opts }), false)
  end
  for _, opts in ipairs({ {}, both, { hide_cursor = true }, { ignored_events = both.ignored_events } }) do
    p.setup({ smooth_scroll = opts })
    for _, ignore in ipairs({ 'WinScrolled', 'all', '' }) do
      vim.o.eventignore = ignore
      start()
      eq(vim.o.guicursor ~= original, opts.hide_cursor or false)
      eq(vim.o.eventignore, opts.ignored_events and ignore ~= 'all' and 'WinScrolled,CursorMoved' or ignore)
      eq(vim.o.virtualedit, ve)
      c.advance(250)
      eq(vim.o.guicursor, original)
      eq(vim.o.eventignore, ignore)
      eq(vim.o.virtualedit, ve)
      eq(c.live, 0)
    end
  end
end)

test('scroll event delivery resumes before the final frame', function()
  local c = clock()
  m.clock = c
  local events = {}
  local id = vim.api.nvim_create_autocmd({ 'WinScrolled', 'CursorMoved' }, {
    callback = function(args)
      table.insert(events, args.event)
    end,
  })
  local function delivered()
    events = {}
    for _, name in ipairs({ 'WinScrolled', 'CursorMoved' }) do
      vim.api.nvim_exec_autocmds(name, {})
    end
    return events
  end
  local all = { 'WinScrolled', 'CursorMoved' }
  for _, case in ipairs({ { {}, all }, { { ignored_events = { 'WinScrolled' } }, { 'CursorMoved' } }, { both, {} } }) do
    p.setup({ smooth_scroll = case[1] })
    start()
    eq(delivered(), case[2])
    local job = m.current()
    local apply = job.apply
    job.apply = function(t)
      eq(t, 1)
      eq(delivered(), all)
      apply(t)
    end
    c.advance(500)
    eq(c.live, 0)
    eq(vim.fn.winsaveview(), job.to)
  end
  vim.api.nvim_del_autocmd(id)
end)

test('release on all exits', function()
  local original = vim.o.guicursor
  local c = clock()
  m.clock = c
  vim.cmd('vsplit')
  p.setup({ smooth_scroll = both })
  start()
  vim.o.guicursor = 'n:block'
  vim.o.eventignore = 'BufEnter,CursorMoved'
  m.cancel()
  m.cancel()
  eq(vim.o.guicursor, 'n:block')
  eq(vim.o.eventignore, 'BufEnter')
  vim.o.guicursor = original
  vim.o.eventignore = ''
  local function clean()
    eq(vim.o.guicursor, original)
    eq(vim.o.eventignore, '')
    eq(c.live, 0)
  end
  start()
  local release = m.current().release
  start()
  eq(m.current().release, release)
  p.setup({ smooth_scroll = both })
  release()
  clean()
  start()
  vim.api.nvim_set_current_line('changed')
  c.advance(50)
  clean()
  start()
  m.current().apply = function()
    error('frame')
  end
  eq(pcall(c.advance, 50), false)
  clean()
  start()
  require('decor.windows').action('|')
  eq(m.current().kind, 'resize')
  eq(vim.o.guicursor, original)
  eq(vim.o.eventignore, '')
  c.advance(350)
  clean()
  vim.o.eventignore = 'winscrolled'
  start()
  eq(vim.o.eventignore, 'winscrolled,CursorMoved')
  m.cancel()
  eq(vim.o.eventignore, 'winscrolled')
  vim.o.eventignore = ''
  local o = vim.o
  -- Simulate a synchronous OptionSet cancellation in the first setter.
  vim.o = setmetatable({}, {
    __index = o,
    __newindex = function(_, k, v)
      o[k] = v
      if k == 'guicursor' and v ~= original then
        m.cancel()
      end
    end,
  })
  start()
  vim.o = o
  clean()
  vim.o = setmetatable({}, {
    __index = o,
    __newindex = function(_, k, v)
      if k == 'eventignore' then
        error('partial failure')
      end
      o[k] = v
    end,
  })
  local ok = pcall(start)
  vim.o = o
  eq(ok, false)
  clean()
end)

test('instant paths never acquire', function()
  local display = require('decor.scroll.display')
  local acquire = display.acquire
  local n = 0
  display.acquire = function()
    n = n + 1
  end
  p.setup({ smooth_scroll = both })
  scroll.move('<C-E>', 1)
  vim.cmd('normal! gg')
  scroll.move('<C-U>', 0)
  vim.wo.scrollbind = true
  start()
  vim.wo.scrollbind = false
  p.setup({ smooth_scroll = vim.tbl_extend('force', both, { animation = { enable = false } }) })
  start()
  display.acquire = acquire
  eq(n, 0)
end)

test('hidden cursor survives colorscheme changes', function()
  p.setup({ smooth_scroll = both })
  vim.cmd.colorscheme('default')
  eq(vim.api.nvim_get_hl(0, { name = 'DecorHiddenCursor' }).blend, 100)
end)

test('a failing release still notifies decorations', function()
  p.setup({ smooth_scroll = both })
  start()
  local job, seen = m.current(), {}
  local release, listeners = job.release, m.on_scroll_end
  m.on_scroll_end = {}
  job.release = function()
    release()
    error('release')
  end
  m.on_scroll_end.indent = function()
    seen.stopped = true
  end
  m.on_scroll_end.illuminate = function()
    seen.settled = true
  end
  local ok, err = pcall(m.cancel)
  m.on_scroll_end = listeners
  eq(ok, false)
  assert(err:find('release'))
  eq(seen, { stopped = true, settled = true })
end)
