local M = {}
local a = vim.api
local maps, group = {}, nil
function M.setup(opts)
  assert(vim.fn.has('nvim-0.13') == 1, 'lazy-windows requires Neovim 0.13+')
  local c = require('lazy-windows.config')(opts)
  if group then
    a.nvim_del_augroup_by_id(group)
  end
  if package.loaded['lazy-windows.animate'] then
    require('lazy-windows.animate').cancel()
  end
  for _, mode in ipairs({ 'n', 'x' }) do
    for _, current in ipairs(a.nvim_get_keymap(mode)) do
      if maps[current.callback] then
        vim.keymap.del(mode, current.lhs)
      end
    end
  end
  maps = {}
  group = a.nvim_create_augroup('LazyWindows', { clear = true })
  M.config = c
  local function map(mode, key, fn)
    if key then
      vim.keymap.set(mode, key, fn, { silent = true })
      maps[fn] = true
    end
  end
  local function on(events, fn)
    a.nvim_create_autocmd(events, { group = group, callback = fn })
  end
  if c.windows.enable then
    local keys = c.windows.keymaps
    for name, key in pairs({ maximize = 'z', maximize_vertically = '_', maximize_horizontally = '|', equalize = '=' }) do
      map('n', keys and keys[name], function()
        require('lazy-windows.windows').action(key)
      end)
    end
    on({ 'WinNew', 'WinEnter', 'BufWinEnter', 'WinClosed', 'VimResized', 'TabClosed' }, function(e)
      require('lazy-windows.windows').event(e, c)
    end)
  end
  if c.smooth_scroll.enable then
    on({ 'WinLeave', 'BufLeave', 'ModeChanged', 'TextChanged', 'VimResized', 'WinResized' }, function(e)
      local m = package.loaded['lazy-windows.animate']
      local job = m and m.current()
      if
        job
        and job.kind == 'scroll'
        and (e.event == 'WinLeave' or e.event == 'BufLeave' or e.event == 'ModeChanged' or not job.valid())
      then
        m.cancel()
      end
    end)
    local keys = c.smooth_scroll.keymaps
    for name, key in pairs({
      half_page_down = '<C-D>',
      half_page_up = '<C-U>',
      page_down = '<C-F>',
      page_up = '<C-B>',
      scroll_down = '<C-E>',
      scroll_up = '<C-Y>',
      top = 'zt',
      center = 'zz',
      bottom = 'zb',
    }) do
      map({ 'n', 'x' }, keys and keys[name], function()
        require('lazy-windows.scroll').move(key, vim.v.count)
      end)
    end
  end
end
return M
