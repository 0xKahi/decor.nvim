local M = {
  on_scroll_end = {},
  clock = {
    now = function()
      return vim.uv.hrtime() / 1e6
    end,
    timer = vim.uv.new_timer,
    schedule = vim.schedule,
  },
}
local active
function M.current()
  return active
end
function M.cancel()
  local job = active
  active = nil
  if job and job.timer then
    job.timer:stop()
    job.timer:close()
  end
  local ok, err = true, nil
  if job and job.release then
    ok, err = pcall(job.release)
  end
  if job and job.kind == 'scroll' then
    for _, notify in pairs(M.on_scroll_end) do
      notify(job.win)
    end
  end
  if not ok then
    error(err, 0)
  end
end
-- Invert the easing curve to wake only when another whole row is due.
local function scrollStep(job, elapsed)
  if elapsed >= job.duration then
    return job.steps
  end
  if elapsed < job.due then
    return job.last
  end
  local t = elapsed / job.initialDuration
  -- Extended distance continues at the original average row rate, without
  -- stretching the easing curve (which would move the next tick).
  local eased = job.easing == 'in_out_sine' and t < 1
  local progress = eased and (1 - math.cos(math.pi * t)) / 2 or t
  local step = math.min(job.steps - 1, 1 + math.floor(progress * job.span + 1e-9))
  local nextRow = step / job.span
  if eased and nextRow < 1 then
    nextRow = math.acos(1 - 2 * nextRow) / math.pi
  end
  job.due = math.min(job.duration, math.max(elapsed + job.interval, nextRow * job.initialDuration))
  if job.duration - job.due < job.interval then
    job.due = job.duration
  end
  return step
end

local function frame(job, t)
  if active ~= job then
    return
  end
  local ok, err = xpcall(function()
    if job.valid and not job.valid() then
      M.cancel()
      return
    end
    if job.acquire and t ~= 1 then
      local acquire = job.acquire
      job.acquire = nil
      acquire(job)
      if active ~= job then
        return
      end
    end
    local step
    if job.kind == 'scroll' and t ~= 1 then
      step = scrollStep(job, job.clock.now() - job.start)
    else
      if job.kind == 'resize' and t ~= 1 then
        -- Sample one slot ahead, skipping missed slots without moving the grid.
        local elapsed = job.clock.now() - job.start
        local slot = math.floor(elapsed * job.fps / 1000) + 1
        job.due = math.min(job.duration, slot * 1000 / job.fps)
        t = job.due / job.duration
      end
      local progress = job.easing == 'in_out_sine' and (1 - math.cos(math.pi * t)) / 2 or t
      step = math.floor(progress * job.steps + 0.5)
    end
    if t == 1 or step == job.steps then
      -- Restore cursor and event handling before the final visible move.
      M.cancel()
      job.apply(1)
    elseif step ~= job.last then
      job.last = step
      job.apply(step / job.steps)
    end
    if active == job then
      job.timer = job.timer or job.clock.timer()
      local delay = math.max(1, math.ceil(job.due - (job.clock.now() - job.start)))
      job.timer:start(delay, 0, job.tick)
    end
  end, debug.traceback)
  if not ok then
    if active == job then
      M.cancel()
    end
    error(err)
  end
end
function M.finish()
  if active then
    frame(active, 1)
  end
end
function M.start(job)
  M.cancel()
  local config = require('decor').config
  local opts = (job.kind == 'resize' and config.windows or config.smooth_scroll).animation
  job.easing = opts.easing
  active = job
  job.last = 0
  if not opts.enable or job.duration <= 0 or job.steps == 0 or (job.kind == 'scroll' and job.steps == 1) then
    M.finish()
    return
  end
  local clock = M.clock
  local start = clock.now()
  job.clock, job.start, job.due = clock, start, 0
  local function run()
    job.queued = false
    frame(job, math.min(1, (clock.now() - start) / job.duration))
  end
  job.tick = function()
    if job.queued or active ~= job then
      return
    end
    job.queued = true
    clock.schedule(run)
  end
  if job.kind == 'scroll' then
    job.initialDuration, job.span = job.duration, job.steps - 1
    job.interval = 1000 / opts.fps
  else
    job.fps = opts.fps
  end
  frame(job, 0)
end
return M
