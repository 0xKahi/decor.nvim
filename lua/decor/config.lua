return function(opts)
  local c = vim.tbl_deep_extend('force', {
    illuminate = {
      enable = true,
      delay = 100,
      under_cursor = true,
      ignore = { buftype = {}, filetype = { 'dirbuf', 'dirvish', 'fugitive' } },
      keymaps = { next = '<a-n>', prev = '<a-p>', textobject = '<a-i>', toggle = false },
    },
    windows = {
      enable = true,
      keymaps = {
        maximize = '<C-w>z',
        maximize_vertically = '<C-w>_',
        maximize_horizontally = '<C-w>|',
        equalize = '<C-w>=',
      },
      autowidth = { enable = true, padding = 5, filetype = { help = 3 } },
      ignore = { buftype = {}, filetype = {} },
      animation = { enable = true, duration = 300, fps = 60, easing = 'in_out_sine' },
    },
    smooth_scroll = {
      enable = true,
      repeat_limit = 2,
      hide_cursor = false,
      ignored_events = {},
      keymaps = {
        half_page_down = '<C-d>',
        half_page_up = '<C-u>',
        page_down = '<C-f>',
        page_up = '<C-b>',
        scroll_down = '<C-e>',
        scroll_up = '<C-y>',
        top = 'zt',
        center = 'zz',
        bottom = 'zb',
      },
      animation = {
        enable = true,
        fps = 120,
        easing = 'linear',
        duration = { half_page = 250, page = 450, scroll = 100 },
      },
    },
  }, opts or {})
  for _, feature in ipairs({ c.windows, c.smooth_scroll }) do
    local easing = feature.animation.easing
    assert(easing == 'linear' or easing == 'in_out_sine', 'animation.easing must be linear or in_out_sine')
    local fps = feature.animation.fps
    assert(type(fps) == 'number' and fps > 0 and fps < math.huge, 'animation.fps must be positive and finite')
  end
  assert(type(c.smooth_scroll.hide_cursor) == 'boolean', 'hide_cursor must be boolean')
  local events = c.smooth_scroll.ignored_events
  assert(type(events) == 'table' and vim.islist(events), 'ignored_events must be a list')
  for _, event in ipairs(events) do
    assert(event == 'WinScrolled' or event == 'CursorMoved', 'ignored_events supports only WinScrolled and CursorMoved')
  end
  local limit = c.smooth_scroll.repeat_limit
  assert(
    limit == false or (type(limit) == 'number' and limit > 0 and limit % 1 == 0),
    'repeat_limit must be a positive integer or false'
  )
  local delay = c.illuminate.delay
  assert(
    type(delay) == 'number' and delay >= 0 and delay < math.huge,
    'illuminate.delay must be non-negative and finite'
  )
  assert(type(c.illuminate.under_cursor) == 'boolean', 'illuminate.under_cursor must be boolean')
  for _, ignore in ipairs({ c.windows.ignore, c.illuminate.ignore }) do
    for k, list in pairs(ignore) do
      ignore[k] = {}
      for _, v in ipairs(list) do
        ignore[k][v] = true
      end
    end
  end
  return c
end
