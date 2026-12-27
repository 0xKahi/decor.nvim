local m = require('lazy-windows.animate')
test('absolute scroll deadlines', function()
  for _, case in ipairs({ { 120, 'linear' }, { 30, 'linear' }, { 120, 'in_out_sine' } }) do
    require('lazy-windows').setup({ smooth_scroll = { animation = { fps = case[1], easing = case[2] } } })
    local c = clock()
    m.clock = c
    local out = {}
    local function start(n)
      m.start({
        kind = 'scroll',
        steps = n,
        duration = 250,
        apply = function(t)
          table.insert(out, math.floor(t * n + 0.5))
        end,
      })
    end
    start(1)
    eq(c.live, 0)
    out = {}
    start(24)
    eq(out, { 1 })
    local first = c.delay
    while c.live > 0 do
      assert(c.delay >= 1000 / case[1] and c.time <= 250)
      c.advance(c.delay)
    end
    eq(c.time, 250)
    eq(out[#out], 24)
    if case[1] == 30 then
      assert(#out <= 8)
    elseif case[2] == 'linear' then
      eq(out, vim.fn.range(1, 24))
    else
      assert(first > 20)
    end
    out = {}
    start(24)
    c.advance(125)
    c.advance(500)
    eq(out, { 1, 12, 24 })
    eq(c.live, 0)
  end
end)
test('extended sine crosses the original deadline', function()
  require('lazy-windows').setup({
    windows = { enable = false },
    smooth_scroll = { animation = { easing = 'in_out_sine' } },
  })
  local c = clock()
  m.clock = c
  vim.wo.scroll = 24
  local scroll = require('lazy-windows.scroll')
  scroll.move('<C-D>', 0)
  scroll.move('<C-D>', 0)
  c.advance(249.999)
  local job = m.current()
  assert(job.due > 250 and job.due < job.duration)
  eq(c.delay, 11)
  c.advance(c.delay)
  eq(job.last, 25)
  c.advance(500)
  eq(c.live, 0)
end)

test('resize samples the absolute frame grid', function()
  for _, fps in ipairs({ 30, 60 }) do
    for _, easing in ipairs({ 'linear', 'in_out_sine' }) do
      require('lazy-windows').setup({ windows = { animation = { fps = fps, easing = easing } } })
      local c, out = clock(), {}
      m.clock = c
      m.start({
        kind = 'resize',
        duration = 1000,
        steps = 10000,
        apply = function(t)
          table.insert(out, t)
        end,
      })
      for i = 1, fps do
        local t = i / fps
        local p = easing == 'linear' and t or (1 - math.cos(math.pi * t)) / 2
        eq(out[i], math.floor(p * 10000 + 0.5) / 10000)
        if i < fps then
          eq(c.interval, 0)
          local ideal = i * 1000 / fps
          assert(c.due >= ideal - 1e-9 and c.due - ideal < 1)
          c.advance(c.delay)
        end
      end
      eq(c.live, 0)
    end
  end
end)

test('resize skips missed slots and unchanged cells', function()
  require('lazy-windows').setup()
  local c, out = clock(), {}
  m.clock = c
  local function start(steps, duration)
    m.start({
      kind = 'resize',
      steps = steps,
      duration = duration,
      apply = function(t)
        table.insert(out, t)
      end,
    })
  end
  start(2, 300)
  eq(out, {})
  c.advance(50)
  eq(out, {})
  c.advance(85)
  eq(out, { 0.5 })
  eq(c.due, 150)
  c.advance(c.delay)
  eq(out, { 0.5 })
  c.advance(200)
  eq(out, { 0.5, 1 })
  start(100, 300)
  eq(out[3], 0.01)
  start(10, 5)
  eq(out[4], 1)
  eq(c.live, 0)
end)

test('resize releases ownership on the first exact endpoint', function()
  local p = require('lazy-windows')
  p.setup()
  local c, ends = clock(), 0
  m.clock = c
  local function finish(t)
    if t == 1 then
      eq(m.current(), nil)
      eq(c.live, 0)
      ends = ends + 1
    end
  end
  local function start(n, ms, apply)
    m.start({ kind = 'resize', steps = n, duration = ms, apply = apply or finish })
  end
  start(24, 300)
  c.advance(250)
  eq(ends, 0)
  c.advance(c.delay)
  eq(ends, 1)
  assert(c.time < 300)
  m.finish()
  c.advance(1000)
  eq(ends, 1)
  start(100, 300)
  c.advance(500)
  eq(ends, 2)

  c.timer = function()
    error('synchronous jobs must not allocate a timer')
  end
  start(0, 300)
  start(24, 0)
  start(24, 10)
  start(100, 300, m.cancel)
  eq(m.current(), nil)
  local function fail()
    error('apply failed')
  end
  local ok, err = pcall(start, 100, 300, fail)
  assert(not ok and err:find('apply failed'))
  eq(m.current(), nil)
  p.config.windows.animation.enable = false
  start(24, 300)
  eq(ends, 6)
end)

test('clock', function()
  require('lazy-windows').setup()
  local c = clock()
  m.clock = c
  local out = {}
  local function start(ms, fn)
    m.start({ kind = 'resize', steps = 4, duration = ms, apply = fn or function(t)
      table.insert(out, t)
    end })
  end
  start(100)
  c.tick()
  c.tick()
  eq(#c.queue, 1)
  c.advance(25)
  c.advance(1)
  c.advance(500)
  eq(out, { 0.25, 1 })
  eq(c.live, 0)
  start(0)
  eq(c.live, 0)
  start(100)
  c.tick()
  m.cancel()
  c.advance(100)
  eq(#out, 3)
  start(100, function()
    error('boom')
  end)
  eq(pcall(c.advance, 30), false)
  eq(c.live, 0)
end)
