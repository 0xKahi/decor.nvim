-- Benchmark-only: the Neovim side of tests/bench_indent.py.
local a = vim.api
local spec = vim.json.decode(vim.env.BENCH_SPEC)
local function write(path, value)
  vim.fn.writefile({ vim.json.encode(value) }, path .. '.tmp')
  assert(vim.uv.fs_rename(path .. '.tmp', path))
end
local function cpu()
  local u = vim.uv.getrusage()
  return (u.utime.sec + u.stime.sec) * 1000 + (u.utime.usec + u.stime.usec) / 1000
end

local function main()
  vim.cmd('set termguicolors nowrap scrolloff=8 number laststatus=2 shiftwidth=2 expandtab noswapfile autoindent')
  vim.opt.rtp:prepend(spec.root)
  require('decor').setup({
    illuminate = { enable = false },
    windows = { enable = false },
    smooth_scroll = { ignored_events = spec.scenario == 'quiet' and { 'WinScrolled', 'CursorMoved' } or {} },
    indent = { enable = spec.variant == 'decor' },
  })
  if spec.variant == 'ibl' then
    vim.opt.rtp:prepend(spec.ibl)
    require('ibl').setup({ scope = { show_start = false, show_end = false } })
  end
  local lines, source = {}, vim.fn.readfile(spec.root .. '/lua/decor/scroll/init.lua')
  while #lines < 3000 do
    vim.list_extend(lines, source)
  end
  a.nvim_buf_set_lines(0, 0, -1, false, lines)
  vim.bo.filetype = 'lua'
  vim.treesitter.start(0, 'lua')
  a.nvim_win_set_cursor(0, { 1000, 0 })
  vim.cmd('normal! zz')
  local win = a.nvim_get_current_win()

  local rows, frames, wrong, late = 0, 0, 0, 0
  local start
  a.nvim_set_decoration_provider(a.nvim_create_namespace('bench'), {
    on_range = function(_, _, _, first, _, last, stop)
      rows = rows + (stop == 0 and last or last + 1) - first
    end,
    on_end = function()
      frames = frames + 1
      if not spec.misses or not start then
        return
      end
      -- Every indented row on the screen should start with a guide.
      local offset, bad = vim.fn.getwininfo(win)[1].textoff, 0
      local top = a.nvim_win_call(win, vim.fn.winsaveview).topline
      for i, line in ipairs(a.nvim_buf_get_lines(0, top - 1, top - 1 + a.nvim_win_get_height(win), false)) do
        if line:find('^ ') and a.nvim__inspect_cell(1, i - 1, offset)[1] ~= '▎' then
          bad = bad + 1
        end
      end
      wrong, late = wrong + bad, late + (bad > 0 and 1 or 0)
    end,
  })
  vim.keymap.set({ 'n', 'i' }, '<F12>', function()
    write(spec.result, { cpu = cpu() - start, rows = rows, frames = frames, wrong = wrong, late = late })
    vim.cmd('qa!')
  end)
  vim.defer_fn(function()
    if spec.misses then
      a.nvim__inspect_cell(1, 0, 0)
    end
    vim.cmd('redraw!')
    vim.defer_fn(function()
      start, rows, frames = cpu(), 0, 0
      write(spec.ready, true)
    end, 300)
  end, 300)
end
vim.schedule(function()
  local ok, msg = xpcall(main, debug.traceback)
  if not ok then
    write(spec.result, { error = msg })
    vim.cmd('qa!')
  end
end)
