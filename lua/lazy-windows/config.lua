return function(opts)
  local c = vim.tbl_deep_extend('force', {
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
        fps = 60,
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
  local ignore = c.windows.ignore
  for k, list in pairs(ignore) do
    ignore[k] = {}
    for _, v in ipairs(list) do
      ignore[k][v] = true
    end
  end
  return c
end
