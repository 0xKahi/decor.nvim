-- Benchmark-only: the Neovim side of `tests/bench.py scroll`.
local a = vim.api
local spec = vim.json.decode(vim.env.BENCH_SPEC)

-- Same clock as Python's time.clock_gettime_ns(time.CLOCK_MONOTONIC).
local ffi = require('ffi')
ffi.cdef('typedef struct { long sec; long nsec; } bench_ts; int clock_gettime(int id, bench_ts *ts);')
local ts = ffi.new('bench_ts')
local function now()
  ffi.C.clock_gettime(spec.clock_id, ts)
  return tonumber(ts.sec) * 1000 + tonumber(ts.nsec) / 1e6
end

local function write(path, value)
  vim.fn.writefile({ vim.json.encode(value) }, path .. '.tmp')
  assert(vim.uv.fs_rename(path .. '.tmp', path))
end

local timers = {}
local new_timer = vim.uv.new_timer
vim.uv.new_timer = function(...)
  local t = new_timer(...)
  table.insert(timers, t)
  return t
end

local function plugin(name)
  local path = vim.fn.stdpath('data') .. '/lazy/' .. name
  assert(vim.uv.fs_stat(path), 'missing plugin ' .. path)
  vim.opt.rtp:prepend(path)
end

local function fixture()
  if spec.case == 'colors' and spec.colors then
    return vim.fn.readfile(spec.colors)
  end
  local lines = {}
  for i = 1, spec.case == 'colors' and 93 or 2000 do
    if spec.case == 'colors' then
      lines[i] = ("local c%d = '#%06x' -- synthetic color"):format(i, (i * 2654435) % 0x1000000)
    elseif i % 3 == 0 then
      lines[i] = ('local function f%d(a, b) return a + b * %d end -- add'):format(i, i)
    else
      lines[i] = ("local value_%d = { name = 'item %d', n = %d, ok = true }"):format(i, i, i)
    end
  end
  return lines
end

local function main()
  assert(#a.nvim_list_uis() == 1, 'attached TUI required')
  assert(vim.o.lines == spec.rows and vim.o.columns == spec.columns)
  vim.cmd('set termguicolors nowrap scrolloff=8 number relativenumber cursorline signcolumn=yes laststatus=2')
  if spec.case == 'colors' then
    plugin('tokyonight.nvim')
    vim.cmd('colorscheme tokyonight')
    plugin('nvim-highlight-colors')
    require('nvim-highlight-colors').setup({ render = 'virtual', virtual_symbol_position = 'inline' })
  end

  local variant = spec.variant
  if variant == 'neoscroll' then
    plugin('neoscroll.nvim')
    require('neoscroll').setup({})
  elseif variant ~= 'native' then
    vim.opt.rtp:prepend(spec.rtp)
    local scroll = {}
    if variant == 'preset' then
      local defaults = require('lazy-windows.config')({}).smooth_scroll
      assert(
        defaults.hide_cursor ~= nil and defaults.ignored_events ~= nil,
        'preset unavailable: candidate has no hide_cursor/ignored_events settings'
      )
      scroll = { hide_cursor = true, ignored_events = { 'WinScrolled', 'CursorMoved' } }
    end
    require('lazy-windows').setup({ windows = { enable = false }, smooth_scroll = scroll })
  end

  local buf = a.nvim_create_buf(true, false)
  a.nvim_buf_set_lines(buf, 0, -1, false, fixture())
  a.nvim_set_current_buf(buf)
  vim.bo[buf].modified = false
  if spec.case ~= 'plain' then
    vim.bo[buf].filetype = 'lua'
    vim.treesitter.start(buf, 'lua')
  end
  local win = a.nvim_get_current_win()
  a.nvim_win_set_cursor(win, { spec.line, 0 })
  vim.cmd('normal! zz')
  assert(vim.wo.scroll == spec.scroll, 'unexpected scroll ' .. vim.wo.scroll)

  local frames, last = {}, nil
  local function view()
    local v = a.nvim_win_call(win, vim.fn.winsaveview)
    return { top = v.topline, lnum = v.lnum, col = v.col, curswant = v.curswant }
  end
  -- on_end fires after every screen update, independent of WinScrolled/CursorMoved.
  a.nvim_set_decoration_provider(a.nvim_create_namespace('bench_frames'), {
    on_start = function() end,
    on_end = function()
      local v = view()
      if last and (v.top ~= last.top or v.lnum ~= last.lnum) then
        table.insert(frames, { t = now(), top = v.top, lnum = v.lnum })
      end
      last = v
    end,
  })

  vim.keymap.set('n', '<F12>', function()
    local open, active = 0, 0
    for _, t in ipairs(timers) do
      if not t:is_closing() then
        open = open + 1
        if t:is_active() then
          active = active + 1
        end
      end
    end
    local marks = 0
    for _, ns in pairs(a.nvim_get_namespaces()) do
      marks = marks + #a.nvim_buf_get_extmarks(buf, ns, 0, -1, {})
    end
    write(spec.result, {
      start = spec.start,
      final = view(),
      frames = frames,
      timers_open = open,
      timers_active = active,
      height = a.nvim_win_get_height(win),
      line_count = a.nvim_buf_line_count(buf),
      extmarks = marks,
      modified = vim.bo[buf].modified,
    })
    vim.cmd('qa!')
  end)

  vim.defer_fn(function()
    vim.cmd('redraw!')
    spec.start = view()
    last = spec.start
    frames = {}
    write(spec.ready, true)
  end, 300)
end

vim.schedule(function()
  local ok, msg = xpcall(main, debug.traceback)
  if not ok then
    write(spec.result, { error = msg })
    vim.cmd('qa!')
  end
end)
