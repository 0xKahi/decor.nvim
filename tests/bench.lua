local a = vim.api
local function now()
  return vim.uv.hrtime() / 1e6
end
local old = vim.env.BASE == 'old'
local timers = {}
local new = vim.uv.new_timer
vim.uv.new_timer = function(...)
  local t = new(...)
  table.insert(timers, t)
  return t
end
local function main()
  local rows = tonumber(vim.env.ROWS)
  if #a.nvim_list_uis() == 0 then
    vim.o.lines = rows
    vim.o.columns = 220
  end
  assert(vim.o.lines == rows and vim.o.columns == 220)
  vim.cmd('set nowrap scrolloff=8 winwidth=10 winminwidth=10 laststatus=2')
  local lines, diags = {}, {}
  for i = 1, 2000 do
    lines[i] = 'local value = ' .. i
    if i % 5 == 0 then
      table.insert(diags, { lnum = i - 1, col = 6, message = 'Unused variable', severity = 2 })
    end
  end
  a.nvim_buf_set_lines(0, 0, -1, false, lines)
  vim.bo.filetype = 'lua'
  vim.treesitter.start(0, 'lua')
  vim.diagnostic.config({
    virtual_text = { source = 'if_many', prefix = ' ' },
    update_in_insert = false,
    underline = false,
    severity_sort = true,
    signs = { text = { ' ', ' ', ' ', ' ' } },
  })
  vim.diagnostic.set(a.nvim_create_namespace('bench'), 0, diags)
  vim.cmd('normal! 500Gzz')
  for i = 1, 9 do
    vim.cmd('vsplit | wincmd =')
  end
  vim.o.equalalways = false
  if old then
    for _, p in ipairs({ 'middleclass', 'animation.nvim', 'windows.nvim', 'neoscroll.nvim' }) do
      vim.opt.rtp:prepend(vim.fn.stdpath('data') .. '/lazy/' .. p)
    end
  else
    vim.opt.rtp:prepend('.')
  end
  local start = now()
  if old then
    require('windows').setup({
      autowidth = { enable = true, winwidth = 5, filetype = { help = 3 } },
      animation = {
        enable = true,
      },
    })
    require('neoscroll').setup({})
  else
    require('lazy-windows').setup()
  end
  local out = { setup = now() - start }
  local function calc()
    if old then
      require('windows.calculate-layout').autowidth(require('windows.lib.api').Window(0))
    else
      local l = require('lazy-windows.windows.layout')
      l.plan(l.snapshot(require('lazy-windows').config.windows), a.nvim_get_current_win(), { w = true }, 85)
    end
  end
  local costs = {}
  for i = 1, 101 do
    start = now()
    calc()
    costs[i] = now() - start
  end
  table.sort(costs)
  out.layout = costs[51]
  vim.cmd('redraw!')
  local times = {}
  local top = vim.fn.line('w0')
  local last
  local win = a.nvim_get_current_win()
  a.nvim_set_decoration_provider(a.nvim_create_namespace('frames'), {
    on_win = function(_, w, _, row)
      if win ~= w then
        return false
      end
      local v = row + 1
      if last and v ~= top then
        local t = now()
        table.insert(times, t - last)
        last = t
        top = v
      end
    end,
  })
  vim.defer_fn(function()
    start = now()
    last = start
    a.nvim_feedkeys(vim.keycode('<C-D>'), 'xt', false)
    vim.defer_fn(function()
      table.sort(times)
      out.frames = #times
      out.p95 = times[math.ceil(#times * 0.95)] or -1
      out.elapsed = last - start
      out.idle = 0
      for _, t in ipairs(timers) do
        if not t:is_closing() then
          out.idle = out.idle + 1
        end
      end
      vim.fn.writefile({ vim.json.encode(out) }, vim.env.RESULT)
      vim.cmd('qa!')
    end, 800)
  end, 100)
end
vim.schedule(function()
  local ok, msg = xpcall(main, debug.traceback)
  if not ok then
    vim.fn.writefile({ vim.json.encode({ error = msg }) }, vim.env.RESULT)
    vim.cmd('qa!')
  end
end)
