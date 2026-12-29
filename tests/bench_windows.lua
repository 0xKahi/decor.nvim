local api, uv = vim.api, vim.uv
local spec = vim.json.decode(vim.env.WINDOW_BENCH)
local function now()
  return uv.hrtime() / 1e6
end
local function cpu()
  local r = uv.getrusage()
  return (r.utime.sec + r.stime.sec) * 1000 + (r.utime.usec + r.stime.usec) / 1000
end
local function timers()
  local n = 0
  uv.walk(function(h)
    if h:get_type() == 'timer' and not h:is_closing() and h:is_active() then
      n = n + 1
    end
  end)
  return n
end
local function run()
  assert(#api.nvim_list_uis() > 0 and vim.o.columns == spec.columns and vim.o.lines == 50)
  for _, path in ipairs(spec.paths) do
    vim.opt.rtp:prepend(path)
  end
  vim.o.winwidth, vim.o.winminwidth, vim.o.equalalways = 10, 10, false
  vim.bo.textwidth = 80
  local lines = {}
  for i = 1, 500 do
    vim.list_extend(lines, {
      'local function f' .. i .. '(a, b)',
      '  local t = { x = a + ' .. i .. ', y = "string ' .. i .. '" } -- a trailing comment to fill out the line width',
      '  return t.x * b',
      'end',
    })
  end
  api.nvim_buf_set_lines(0, 0, -1, false, lines)
  vim.bo.modified = false
  vim.bo.filetype = 'lua'
  vim.treesitter.start(0, 'lua')
  vim.o.wrap, vim.o.number = false, true
  api.nvim_win_set_cursor(0, { 500, 0 })
  local cols = ({ two = { 1, 1 }, ten = { 1, 2, 3, 4 } })[spec.geo] or { 2, 2 }
  local top = { api.nvim_get_current_win() }
  for i = 2, #cols do
    vim.cmd('rightbelow vsplit')
    top[i] = api.nvim_get_current_win()
  end
  for i, n in ipairs(cols) do
    api.nvim_set_current_win(top[i])
    for _ = 2, n do
      vim.cmd('rightbelow split')
    end
  end
  vim.cmd('wincmd =')
  local wins = api.nvim_tabpage_list_wins(0)
  local A, B = wins[1], wins[#wins]
  api.nvim_set_current_win(A)
  local sidebar
  if spec.geo == 'fixed' or spec.geo == 'excluded' then
    vim.cmd('topleft 15vnew')
    sidebar = api.nvim_get_current_win()
    if spec.geo == 'fixed' then
      vim.wo.winfixwidth = true
    else
      vim.bo.filetype = 'side'
    end
    wins = api.nvim_tabpage_list_wins(0)
    api.nvim_set_current_win(A)
  end

  local function dims()
    local d = {}
    for _, w in ipairs(wins) do
      d[#d + 1] = api.nvim_win_get_width(w) .. 'x' .. api.nvim_win_get_height(w)
    end
    return table.concat(d, ' ')
  end

  local prev, frames, drift
  api.nvim_set_decoration_provider(api.nvim_create_namespace('window-bench'), {
    on_end = function()
      local d = dims()
      if sidebar and api.nvim_win_get_width(sidebar) ~= 15 then
        drift = true
      end
      if frames and d ~= prev then
        frames[#frames + 1] = now()
        prev = d
      end
    end,
  })
  local anim = { enable = true, duration = 300, fps = spec.fps, easing = 'in_out_sine' }
  local act
  if spec.variant == 'windows' then
    require('windows').setup({ autowidth = { enable = true, winwidth = 5 }, animation = anim })
    local c = require('windows.commands')
    act = function(k)
      (k == 'z' and c.maximize or c.equalize)()
    end
  else
    require('decor').setup({
      smooth_scroll = { enable = false },
      illuminate = { enable = false },
      ibl = { enable = false },
      windows = { autowidth = { enable = true, padding = 5 }, animation = anim, ignore = { filetype = { 'side' } } },
    })
    act = require('decor.windows').action
  end
  local co = coroutine.running()
  local function wait(ms)
    vim.defer_fn(function()
      assert(coroutine.resume(co))
    end, ms)
    coroutine.yield()
  end
  local seq = {
    {
      'focus',
      function()
        api.nvim_set_current_win(B)
      end,
    },
    {
      'zoom',
      function()
        act('z')
      end,
    },
    {
      'restore',
      function()
        act('z')
      end,
    },
    {
      'equalize',
      function()
        act('=')
      end,
    },
    {
      '_back',
      function()
        api.nvim_set_current_win(A)
      end,
    },
  }

  if spec.geo == 'interrupt' then
    seq = {
      {
        'interrupt',
        function()
          api.nvim_set_current_win(B)
          wait(100)
          api.nvim_set_current_win(A)
        end,
      },
    }
  end

  wait(500)
  api.nvim_set_current_win(B)
  wait(450)
  api.nvim_set_current_win(A)
  wait(450)
  local idle = timers()
  local samples = {}
  for i = 1, spec.count + 1 do
    local original
    for _, step in ipairs(seq) do
      collectgarbage('collect')
      local op, before = step[1], dims()
      if op == 'zoom' then
        original = before
      end
      prev, frames, drift = before, {}, false
      local c, t = cpu(), now()
      step[2]()
      wait(450)
      local cost = cpu() - c
      if i > 1 and op ~= '_back' then
        local gaps = {}
        for j = 2, #frames do
          gaps[#gaps + 1] = frames[j] - frames[j - 1]
        end
        local sample = {
          op = op,
          before = before,
          after = dims(),
          frames = #frames,
          first = frames[1] and frames[1] - t,
          last = frames[#frames] and frames[#frames] - t,
          gaps = gaps,
          cpu = cost,
          timers = timers() - idle,
        }
        if sidebar then
          sample.protected = not drift and api.nvim_win_get_width(sidebar) == 15
        end
        if op == 'interrupt' then
          sample.returned = sample.after == before
        end
        if op == 'restore' then
          sample.exact = sample.after == original
        end
        samples[#samples + 1] = sample
      end
      frames = nil
    end
  end
  return { samples = samples, idle = idle, messages = vim.fn.execute('messages') }
end
coroutine.wrap(function()
  local ok, result = xpcall(run, debug.traceback)
  local f = assert(io.open(spec.result, 'w'))
  f:write(vim.json.encode(ok and result or { error = result }))
  f:close()
  vim.cmd('qa!')
end)()
