vim.opt.rtp:prepend('.')
vim.deprecate = function(name)
  error('Deprecated: ' .. name)
end
function eq(x, y)
  if not vim.deep_equal(x, y) then
    error(vim.inspect(x) .. ' != ' .. vim.inspect(y), 2)
  end
end
function clock()
  local c = { time = 0, live = 0, queue = {} }
  function c.now()
    return c.time
  end
  function c.schedule(fn)
    table.insert(c.queue, fn)
  end
  function c.timer()
    c.live = c.live + 1
    assert(c.live == 1)
    return {
      start = function(_, delay, interval, fn)
        c.delay = delay
        c.due = c.time + delay
        c.interval = interval
        c.tick = fn
      end,
      stop = function()
        c.tick = nil
      end,
      close = function()
        c.live = c.live - 1
      end,
    }
  end
  function c.advance(ms)
    c.time = c.time + ms
    if c.tick then
      c.tick()
    end
    local q = c.queue
    c.queue = {}
    for _, fn in ipairs(q) do
      fn()
    end
  end
  return c
end
function test(name, fn)
  if package.loaded['decor'] then
    require('decor').setup({
      illuminate = { enable = false },
      windows = { enable = false },
      smooth_scroll = { enable = false },
      indent = { enable = false },
    })
  end
  vim.cmd('silent! tabonly! | silent! only! | enew!')
  vim.cmd(
    'set noequalalways winminwidth=1 winwidth=1 winminheight=1 winheight=1 columns=141 lines=42 laststatus=2 scrolloff=0 nowrap noscrollbind nocursorbind'
  )
  vim.api.nvim_buf_set_lines(0, 0, -1, false, vim.split(('sample text\n'):rep(500), '\n'))
  local ok, msg = xpcall(fn, debug.traceback)
  if not ok then
    error(name .. ': ' .. msg)
  end
  print('ok ' .. name)
end
if vim.env.TEST_FAILURE then
  test('failure', function()
    eq(true, false)
  end)
end
for _, path in ipairs(vim.fn.glob('tests/*_test.lua', false, true)) do
  dofile(path)
end
