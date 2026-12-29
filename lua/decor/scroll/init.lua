local M = {}
local view = require('decor.scroll.view')
local motion = require('decor.animate')
local f = vim.fn
local MOTIONS = {
  ['<C-D>'] = { direction = 1, unit = 'half_page' },
  ['<C-U>'] = { direction = -1, unit = 'half_page' },
  ['<C-F>'] = { direction = 1, unit = 'page' },
  ['<C-B>'] = { direction = -1, unit = 'page' },
  ['<C-E>'] = { direction = 1, unit = 'scroll' },
  ['<C-Y>'] = { direction = -1, unit = 'scroll' },
  zt = {},
  zz = {},
  zb = {},
}

local function distance(x, y)
  return math.max(math.abs(y.topline - x.topline), math.abs(y.lnum - x.lnum))
end

-- Near a boundary scrolloff can push the cursor farther than the motion.
-- Count viewport rows unless only the cursor can still advance.
local function repeatLead(from, target)
  if from.topline ~= target.topline then
    return math.abs(target.topline - from.topline)
  end
  return math.abs(target.lnum - from.lnum)
end

local function extend(job, from, limit)
  local key = job.key
  local kind = MOTIONS[key].unit
  local unit = vim.wo.scroll
  if kind == 'page' then
    unit = f.winheight(0)
  elseif kind == 'scroll' then
    unit = math.max(1, math.floor(f.winheight(0) / 10))
  end
  -- Only reuse a native no-op at a physical file edge. A rejected
  -- extension (lead limit or rounding) may become valid on the next tick.
  if job.exhausted or (limit and repeatLead(from, job.to) >= limit * unit) then
    return
  end
  view.restore(job.to)
  local target = view.destination(key, 0)
  if kind ~= 'scroll' and target.lnum == (job.direction == 1 and f.line('$') or 1) then
    job.exhausted = view.equal(target, job.to)
  end
  local lead = distance(from, target)
  if (not limit or repeatLead(from, target) <= limit * unit) and lead > distance(from, job.to) then
    -- Only the new segment needs probing, even for an uncapped hold.
    if not view.safe(job.to, target) then
      motion.cancel()
      return
    end
    job.from, job.to, job.offset = from, target, job.last
    job.steps = job.last + lead
    job.duration = (job.steps - 1) * job.initialDuration / job.span
  elseif target.topline ~= job.to.topline then
    -- A rejected extension can cross unverified folds or wrapped lines.
    f.winrestview(from)
    return
  end
  view.restore(from)
end

function M.move(key, count)
  local options = require('decor').config.smooth_scroll
  local animation = options.animation
  local pending = motion.current()
  if pending and pending.kind == 'resize' then
    motion.finish()
    pending = nil
  end
  if pending and not pending.valid() then
    pending = nil
  end
  if f.getcmdwintype() ~= '' or vim.bo.buftype == 'terminal' or vim.bo.buftype == 'prompt' then
    motion.cancel()
    vim.cmd.normal({ args = { (count > 0 and count or '') .. vim.keycode(key) }, bang = true })
    return
  end
  if not animation.enable or f.mode() ~= 'n' or f.reg_recording() ~= '' or f.reg_executing() ~= '' then
    motion.cancel()
    view.destination(key, count)
    return
  end
  local from = f.winsaveview()
  local spec = MOTIONS[key]
  local direction = spec.direction or key
  if pending and pending.key == key and count == 0 and spec.direction then
    local ok, err = pcall(extend, pending, from, options.repeat_limit)
    if not ok then
      motion.cancel()
      error(err)
    end
    return
  end
  motion.cancel()
  if pending and pending.direction == direction then
    f.winrestview(pending.to)
  end
  local to = view.destination(key, count)
  local steps = distance(from, to)
  local opts = animation.duration
  local duration = opts[spec.unit]
  if not spec.unit then
    duration = math.floor(opts.half_page * steps / math.max(1, f.winheight(0) / 2))
  end
  if steps == 0 or duration <= 0 or not view.safe(from, to) then
    return
  end
  -- Return from the native probe without invalidating the entire viewport.
  view.restore(from)
  local a = vim.api
  local win, buf, tab = a.nvim_get_current_win(), a.nvim_get_current_buf(), a.nvim_get_current_tabpage()
  local tick = vim.b.changedtick
  local width, height = a.nvim_win_get_width(win), a.nvim_win_get_height(win)
  local job = {
    acquire = function(owner)
      require('decor.scroll.display').acquire(owner, options)
    end,
    win = win,
    key = key,
    from = from,
    offset = 0,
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
        and width == a.nvim_win_get_width(win)
        and height == a.nvim_win_get_height(win)
    end,
  }
  job.apply = function(t)
    local progress = (t * job.steps - job.offset) / (job.steps - job.offset)
    view.apply(job.from, job.to, progress)
  end
  motion.start(job)
end
return M
