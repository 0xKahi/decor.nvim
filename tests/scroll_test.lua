local motion = require('decor.animate')
local scroll = require('decor.scroll')
local view = require('decor.scroll.view')
local f = vim.fn
local function reference(key, n)
  local saved = vim.wo.scroll
  local page = key == 'F' or key == 'B'
  if page then
    n = math.max(1, n) * f.winheight(0)
    key = key == 'F' and 'D' or 'U'
  elseif (key == 'E' or key == 'Y') and n == 0 then
    n = math.max(1, math.floor(f.winheight(0) * 0.1))
  end
  vim.cmd.normal({
    args = { (n > 0 and n or '') .. (#key == 1 and string.char(key:byte() - 64) or key) },
    bang = true,
  })
  if page then
    vim.wo.scroll = saved
  end
  return f.winsaveview()
end
test('native destinations', function()
  require('decor').setup({ windows = { enable = false } })
  local c = clock()
  motion.clock = c
  for _, len in ipairs({ 500, 5 }) do
    if len == 5 then
      vim.api.nvim_buf_set_lines(0, 5, -1, false, {})
    end
    for _, so in ipairs({ 0, 8, 99 }) do
      vim.o.scrolloff = so
      for _, key in ipairs({ 'D', 'U', 'F', 'B', 'E', 'Y', 'zt', 'zz', 'zb' }) do
        for _, n in ipairs({ 0, 3 }) do
          for _, line in ipairs({ 100, len - 1 }) do
            vim.wo.scroll = 7
            f.winrestview({
              lnum = math.min(len, line),
              topline = math.max(1, math.min(len, line) - 15),
              col = 2,
            })
            local from = f.winsaveview()
            local expected = reference(key, n)
            local value = vim.wo.scroll
            f.winrestview(from)
            vim.wo.scroll = 7
            scroll.move(#key == 1 and '<C-' .. key .. '>' or key, n)
            c.advance(90)
            c.advance(10000)
            eq(f.winsaveview(), expected)
            eq(c.live, 0)
            eq(vim.wo.scroll, value)
          end
        end
      end
    end
  end
end)
local function traceViews(fn)
  local counts = { frames = 0, restores = 0, probes = 0, safety = 0, other = 0 }
  local apply, restore, destination, safe = view.apply, f.winrestview, view.destination, view.safe
  local rendering = false
  view.apply = function(...)
    counts.frames = counts.frames + 1
    rendering = true
    apply(...)
    rendering = false
  end
  f.winrestview = function(...)
    local field = rendering and 'restores' or 'other'
    counts[field] = counts[field] + 1
    return restore(...)
  end
  view.destination = function(...)
    counts.probes = counts.probes + 1
    return destination(...)
  end
  view.safe = function(...)
    counts.safety = counts.safety + 1
    return safe(...)
  end
  local ok, err = xpcall(fn, debug.traceback)
  view.apply, f.winrestview, view.destination, view.safe = apply, restore, destination, safe
  assert(ok, err)
  return counts
end

test('incremental boundary and mid-buffer frames', function()
  require('decor').setup({ windows = { enable = false } })
  local c = clock()
  motion.clock = c
  vim.wo.scroll = 20
  for _, so in ipairs({ 0, 8 }) do
    vim.o.scrolloff = so
    for _, case in ipairs({ { 1, 'D' }, { 200, 'D' }, { 501, 'U' }, { 14, 'U' }, { 490, 'D' } }) do
      local line, key = unpack(case)
      f.winrestview({ topline = math.min(462, math.max(1, line - 19)), lnum = line, col = 0 })
      local from = f.winsaveview()
      local expected = reference(key, 0)
      f.winrestview(from)
      local counts = traceViews(function()
        scroll.move('<C-' .. key .. '>', 0)
        for _ = 1, 30 do
          c.advance(10)
        end
      end)
      eq(f.winsaveview(), expected)
      eq(counts.probes, 1)
      eq(counts.safety, 1)
      assert(counts.frames > 1)
      eq(counts.other, 0)
      eq(counts.restores, 0)
    end
  end
end)

test('short lines and preferred column correction', function()
  require('decor').setup({ windows = { enable = false } })
  local c = clock()
  motion.clock = c
  vim.api.nvim_buf_set_lines(0, 20, 21, false, { 'x' })
  vim.wo.scroll = 20
  vim.cmd('normal! gg8l')
  local from = f.winsaveview()
  local expected = reference('D', 0)
  f.winrestview(from)
  scroll.move('<C-D>', 0)
  c.advance(200)
  c.advance(100)
  eq(f.winsaveview(), expected)
  local target = vim.deepcopy(expected)
  target.curswant = expected.curswant + 3
  local counts = traceViews(function()
    view.apply(expected, target, 1)
  end)
  eq(counts.restores, 0)
  eq(f.winsaveview(), target)
  local ve = vim.o.virtualedit
  vim.o.virtualedit = 'all'
  f.cursor({ 21, 2, 1, 3 })
  local virtual = f.winsaveview()
  virtual.coladd = 3
  virtual.curswant = 4
  counts = traceViews(function()
    view.apply(target, virtual, 1)
  end)
  eq(counts.restores, 0)
  eq(f.winsaveview(), virtual)
  vim.o.virtualedit = ve
end)

test('bounded frames', function()
  require('decor').setup({ windows = { enable = false } })
  local c = clock()
  motion.clock = c
  local function check(instant)
    local from = f.winsaveview()
    local to = reference('D', 0)
    f.winrestview(from)
    scroll.move('<C-D>', 0)
    eq(c.live, instant and 0 or 1)
    local prev = from.topline
    for i = 1, 10 do
      c.advance(25)
      local top = f.winsaveview().topline
      assert(top >= prev and top <= to.topline)
      prev = top
    end
    eq(f.winsaveview(), to)
  end
  check(false)
  vim.cmd('normal! gg')
  vim.cmd('5,15fold')
  check(true)
  vim.cmd('normal! zEgg')
  vim.wo.wrap = true
  vim.api.nvim_buf_set_lines(0, 0, 1, false, { ('x'):rep(10000) })
  check(true)
  local v = f.winsaveview()
  v.skipcol = 100
  eq(view.safe(v, v), false)
  vim.wo.wrap = false
  vim.cmd('normal! gg')
  vim.api.nvim_buf_set_extmark(
    0,
    vim.api.nvim_create_namespace('filler'),
    3,
    0,
    { virt_lines = { { { 'above', 'Normal' } } } }
  )
  check(true)
end)
test('scrolloff does not consume repeat budget at either boundary', function()
  require('decor').setup({ windows = { enable = false } })
  local c = clock()
  motion.clock = c
  vim.o.scrolloff = 8
  vim.wo.scroll = 20
  for _, key in ipairs({ 'D', 'U', 'E', 'Y', 'F', 'B' }) do
    vim.cmd('normal! ' .. (key:match('[DEF]') and 'gg' or 'G'))
    local start = f.winsaveview()
    reference(key, 0)
    local expected = reference(key, 0)
    f.winrestview(start)
    for _ = 1, 3 do
      scroll.move('<C-' .. key .. '>', 0)
    end
    eq(motion.current().to, expected)
    c.advance(2000)
    eq(f.winsaveview(), expected)
    eq(c.live, 0)
  end
end)

test('saturated repeat leaves view and next frame untouched', function()
  require('decor').setup({ windows = { enable = false } })
  local c = clock()
  motion.clock = c
  vim.o.scrolloff = 8
  vim.wo.scroll = 5 -- first frame moves only the cursor at scrolloff 8
  scroll.move('<C-D>', 0)
  local accepted = traceViews(function()
    scroll.move('<C-D>', 0)
  end)
  eq({ accepted.probes, accepted.safety, accepted.other }, { 1, 1, 0 })
  local job = motion.current()
  local before, target, due = f.winsaveview(), vim.deepcopy(job.to), c.due
  eq(target.topline - before.topline, 10)
  local rejected = traceViews(function()
    scroll.move('<C-D>', 0)
  end)
  eq(rejected, { frames = 0, restores = 0, probes = 0, safety = 0, other = 0 })
  eq(f.winsaveview(), before)
  eq(job.to, target)
  eq(c.due, due)
  c.advance(due)
  assert(job.last > 1)
  c.advance(1000)
  eq(f.winsaveview(), target)
end)

test('clamped repeats avoid revisiting an exhausted destination', function()
  require('decor').setup({ windows = { enable = false } })
  local c = clock()
  motion.clock = c
  vim.wo.scroll = 20
  for _, key in ipairs({ 'D', 'U', 'F', 'B' }) do
    local down = key == 'D' or key == 'F'
    f.winrestview({ lnum = down and 489 or 13, topline = down and 462 or 1, col = 0 })
    local from = f.winsaveview()
    local expected = reference(key, 0)
    f.winrestview(from)
    local action = '<C-' .. key .. '>'
    scroll.move(action, 0)
    local counts = traceViews(function()
      for _ = 1, 5 do
        scroll.move(action, 0)
        c.advance(10)
      end
    end)
    eq(counts.probes, 1)
    eq(counts.other, 0)
    c.advance(1000)
    eq(f.winsaveview(), expected)
    eq(c.live, 0)
  end
end)

test('over-budget probe across a fold restores the visible frame', function()
  require('decor').setup({ windows = { enable = false } })
  local c = clock()
  motion.clock = c
  vim.wo.scroll = 20
  vim.cmd('90,95fold')
  vim.cmd('normal! gg')
  scroll.move('<C-D>', 0)
  scroll.move('<C-D>', 0)
  local job = motion.current()
  local before, target, due = f.winsaveview(), vim.deepcopy(job.to), c.due
  eq(target.topline - before.topline, 39)
  local counts = traceViews(function()
    scroll.move('<C-D>', 0)
  end)
  eq({ counts.probes, counts.safety, counts.other }, { 1, 0, 1 })
  eq(f.winsaveview(), before)
  eq(job.to, target)
  eq(c.due, due)
  c.advance(1000)
  eq(f.winsaveview(), target)
end)

test('unsafe repeat segment finishes immediately', function()
  require('decor').setup({ windows = { enable = false } })
  local c = clock()
  motion.clock = c
  vim.wo.scroll = 20
  vim.cmd('66,70fold')
  local start = f.winsaveview()
  reference('D', 0)
  local expected = reference('D', 0)
  f.winrestview(start)
  scroll.move('<C-D>', 0)
  eq(c.live, 1)
  scroll.move('<C-D>', 0)
  eq(c.live, 0)
  eq(f.winsaveview(), expected)
end)

test('continuous held input', function()
  local p = require('decor')
  for _, limit in ipairs({ 0, -1, 1.5, true, '2', math.huge }) do
    eq(pcall(p.setup, { smooth_scroll = { repeat_limit = limit } }), false)
  end
  vim.api.nvim_buf_set_lines(0, 0, -1, false, vim.split(('long line\n'):rep(2000), '\n'))
  for _, limit in ipairs({ 2, false }) do
    for _, rate in ipairs({ 33, 15 }) do
      p.setup({ windows = { enable = false }, smooth_scroll = { repeat_limit = limit } })
      local c = clock()
      motion.clock = c
      vim.wo.scroll = 24
      f.winrestview({ lnum = 120, topline = 100 })
      local count = rate == 33 and 15 or 30
      local job
      for i = 1, count do
        if i > 1 then
          c.advance(rate)
        end
        local before = f.line('w0')
        scroll.move('<C-D>', 0)
        if i == 1 then
          job = motion.current()
        else
          assert(job == motion.current())
          eq(f.line('w0'), before)
        end
        if i == 2 then
          eq(job.to.topline, 148)
        end
        if limit then
          assert(job.to.topline - f.line('w0') <= 48)
        end
      end
      assert(f.line('w0') > 130)
      while c.live > 0 do
        local prev = f.line('w0')
        c.advance(c.delay)
        eq(f.line('w0'), prev + 1)
      end
      eq(f.line('w0'), limit and job.to.topline or 100 + count * 24)
    end
  end
end)
local function feed(keys)
  vim.api.nvim_feedkeys(vim.keycode(keys), 'xt', false)
end
test('visual and local mappings', function()
  local op = f.maparg('<C-D>', 'o')
  require('decor').setup({ windows = { enable = false } })
  eq(f.maparg('<C-D>', 'o'), op)
  vim.cmd('5,15fold')
  for _, mode in ipairs({ 'v', 'V', '<C-V>' }) do
    feed('gg' .. mode)
    local anchor = f.getpos('v')
    reference('D', 0)
    local endpoint = f.getpos('.')
    feed('<Esc>gg' .. mode .. '<C-D>')
    eq(f.mode(), vim.keycode(mode))
    eq(f.getpos('v'), anchor)
    eq(f.getpos('.'), endpoint)
    feed('<Esc>')
  end
  local called = 0
  vim.keymap.set('n', '<C-D>', function()
    called = called + 1
  end, { buffer = true })
  feed('<C-D>')
  eq(called, 1)
  eq(motion.current(), nil)
  feed('qq<C-E>q')
  eq(motion.current(), nil)
end)
test('counted lead, mixed motions and reversal', function()
  require('decor').setup({ windows = { enable = false } })
  local c = clock()
  motion.clock = c
  f.winrestview({ lnum = 120, topline = 100 })
  scroll.move('<C-D>', 10)
  c.tick()
  scroll.move('<C-D>', 15)
  eq(vim.wo.scroll, 15)
  local counted = motion.current().to
  eq(counted.topline, 125)
  vim.wo.scroll = 4
  scroll.move('<C-D>', 0)
  eq(motion.current().to, counted)
  c.advance(250)
  eq(f.winsaveview(), counted)
  scroll.move('<C-D>', 0)
  vim.wo.scroll = 8
  scroll.move('<C-D>', 0)
  eq(motion.current().to.topline, 137)
  scroll.move('<C-E>', 6)
  eq(motion.current().to.topline, 143)
  c.tick()
  local visible = f.line('w0')
  scroll.move('<C-U>', 0)
  eq(f.line('w0'), visible - 1)
  c.advance(250)
  eq(f.line('w0'), visible - 8)
  eq(c.live, 0)
end)
test('held keys and cancellation', function()
  local function globals()
    return { vim.o.guicursor, vim.o.eventignore, vim.o.virtualedit }
  end
  local original = globals()
  local c = clock()
  motion.clock = c
  require('decor').setup({ windows = { enable = false } })
  feed('100Gzz')
  c.advance(1000)
  local start = f.winsaveview()
  reference('D', 3)
  local goal = reference('D', 0)
  f.winrestview(start)
  feed('3<C-D><C-D>')
  c.advance(1000)
  eq(f.winsaveview(), goal)
  feed('<C-D>')
  c.advance(100)
  local visible = f.winsaveview()
  local reverse = reference('U', 0)
  f.winrestview(visible)
  feed('<C-U>')
  eq(f.winsaveview().topline, visible.topline - 1)
  c.advance(300)
  eq(f.winsaveview(), reverse)
  feed('<C-D>')
  c.tick()
  vim.api.nvim_set_current_line('edit')
  c.advance(300)
  eq(c.live, 0)
  feed('<C-D>v')
  c.advance(300)
  eq(c.live, 0)
  feed('<Esc>')
  vim.cmd('vsplit')
  feed('<C-D>')
  c.tick()
  vim.cmd('close')
  local after = f.winsaveview()
  c.advance(300)
  eq(f.winsaveview(), after)
  eq(c.live, 0)
  eq(globals(), original)
end)
test('instant scroll skips interpolation checks', function()
  local ok, err = pcall(require('decor').setup, { smooth_scroll = { animation = { duration = { half_page = -1 } } } })
  assert(not ok and err:find('smooth_scroll.animation.duration.half_page', 1, true))
  local safe = view.safe
  local probes = 0
  view.safe = function()
    probes = probes + 1
    return true
  end
  for _, animation in ipairs({ { enable = false }, { duration = { half_page = 0 } } }) do
    require('decor').setup({ smooth_scroll = { animation = animation } })
    local before = f.line('.')
    scroll.move('<C-D>', 3)
    eq(f.line('.'), before + 3)
    eq(vim.wo.scroll, 3)
    eq(motion.current(), nil)
  end
  view.safe = safe
  eq(probes, 0)
end)
test('40 text rows', function()
  vim.o.showtabline = 0
  eq(f.winheight(0), 40)
  require('decor').setup({ windows = { enable = false }, smooth_scroll = { animation = { enable = false } } })
  feed('<C-E>')
  eq(f.winsaveview().topline, 5)
  feed('5<C-E>')
  eq(f.winsaveview().topline, 10)
end)
test('wrapped zz with scrolloff', function()
  require('decor').setup({ windows = { enable = false } })
  vim.wo.wrap = true
  vim.o.scrolloff = 8
  vim.api.nvim_buf_set_lines(0, 95, 96, false, { ('word '):rep(200) })
  f.winrestview({ lnum = 100, topline = 90 })
  local start = f.winsaveview()
  local expected = reference('zz', 0)
  f.winrestview(start)
  feed('zz')
  eq(f.winsaveview(), expected)
  eq(motion.current(), nil)
end)
