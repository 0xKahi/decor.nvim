local M = {}
local view = require('lazy-windows.scroll.view')
local motion = require('lazy-windows.animate')
local f = vim.fn
function M.move(key, count)
  local animation = require('lazy-windows').config.smooth_scroll.animation
  local pending = motion.current()
  if pending and pending.kind == 'resize' then
    motion.finish()
    pending = nil
  end
  if pending and pending.kind == 'scroll' then
    if not pending.valid() then
      pending = nil
    end
    motion.cancel()
  end
  if f.getcmdwintype() ~= '' or vim.bo.buftype == 'terminal' or vim.bo.buftype == 'prompt' then
    vim.cmd.normal({ args = { (count > 0 and count or '') .. vim.keycode(key) }, bang = true })
    return
  end
  if not animation.enable or f.mode() ~= 'n' or f.reg_recording() ~= '' or f.reg_executing() ~= '' then
    view.destination(key, count)
    return
  end
  local from = f.winsaveview()
  local direction = key:match('[DFE]>') and 1 or key:match('[UBY]>') and -1 or key
  if pending and pending.direction == direction then
    f.winrestview(pending.to)
  end
  local to = view.destination(key, count)
  local steps = math.max(math.abs(to.topline - from.topline), math.abs(to.lnum - from.lnum))
  local opts = animation.duration
  local duration = opts.half_page
  if key:match('[FB]>') then
    duration = opts.page
  elseif key:match('[EY]>') then
    duration = opts.scroll
  elseif key:sub(1, 1) == 'z' then
    duration = math.floor(opts.half_page * steps / math.max(1, f.winheight(0) / 2))
  end
  if steps == 0 or duration <= 0 or not view.safe(from, to) then
    return
  end
  f.winrestview(from)
  local a = vim.api
  local win, buf, tab = a.nvim_get_current_win(), a.nvim_get_current_buf(), a.nvim_get_current_tabpage()
  local tick = vim.b.changedtick
  local width, height = f.winwidth(0), f.winheight(0)
  motion.start({
    kind = 'scroll',
    steps = steps,
    duration = duration,
    to = to,
    direction = direction,
    valid = function()
      return a.nvim_get_current_win() == win
        and a.nvim_get_current_buf() == buf
        and a.nvim_get_current_tabpage() == tab
        and vim.b.changedtick == tick
        and f.mode() == 'n'
        and width == f.winwidth(0)
        and height == f.winheight(0)
    end,
    apply = function(t)
      f.winrestview(view.interpolate(from, to, t))
    end,
  })
end
return M
