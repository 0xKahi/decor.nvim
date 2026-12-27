local view = require('lazy-windows.scroll.view')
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
            local scroll = vim.wo.scroll
            f.winrestview(from)
            vim.wo.scroll = 7
            eq(view.destination(#key == 1 and '<C-' .. key .. '>' or key, n), expected)
            eq(vim.wo.scroll, scroll)
          end
        end
      end
    end
  end
end)
local motion = require('lazy-windows.animate')
local scroll = require('lazy-windows.scroll')
test('bounded frames', function()
  require('lazy-windows').setup({ windows = { enable = false } })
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
local function feed(keys)
  vim.api.nvim_feedkeys(vim.keycode(keys), 'xt', false)
end
test('visual and local mappings', function()
  local op = f.maparg('<C-D>', 'o')
  require('lazy-windows').setup({ windows = { enable = false } })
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
test('held keys and cancellation', function()
  local function globals()
    return { vim.o.guicursor, vim.o.eventignore, vim.o.virtualedit }
  end
  local original = globals()
  local c = clock()
  motion.clock = c
  require('lazy-windows').setup({ windows = { enable = false } })
  feed('100Gzz')
  c.advance(1000)
  local start = f.winsaveview()
  reference('D', 3)
  local goal = reference('D', 0)
  f.winrestview(start)
  feed('3<C-D><C-D>')
  c.advance(300)
  eq(f.winsaveview(), goal)
  feed('<C-D>')
  c.advance(100)
  local visible = f.winsaveview()
  local reverse = reference('U', 0)
  f.winrestview(visible)
  feed('<C-U>')
  eq(f.winsaveview(), visible)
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
  local safe = view.safe
  local probes = 0
  view.safe = function()
    probes = probes + 1
    return true
  end
  for _, animation in ipairs({ { enable = false }, { duration = { half_page = 0 } }, { duration = { half_page = -1 } } }) do
    require('lazy-windows').setup({ smooth_scroll = { animation = animation } })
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
  require('lazy-windows').setup({ windows = { enable = false }, smooth_scroll = { animation = { enable = false } } })
  feed('<C-E>')
  eq(f.winsaveview().topline, 5)
  feed('5<C-E>')
  eq(f.winsaveview().topline, 10)
end)
test('wrapped zz with scrolloff', function()
  require('lazy-windows').setup({ windows = { enable = false } })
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
