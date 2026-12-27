local M = {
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
    local progress = job.easing == 'in_out_sine' and (1 - math.cos(math.pi * t)) / 2 or t
    local step = math.floor(progress * job.steps + 0.5)
    if t == 1 then
      M.cancel()
      job.apply(1)
    elseif step ~= job.last and step < job.steps then
      job.last = step
      job.apply(step / job.steps)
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
  local config = require('lazy-windows').config
  local opts = (job.kind == 'resize' and config.windows or config.smooth_scroll).animation
  job.easing = opts.easing
  active = job
  job.last = 0
  if not opts.enable or job.duration <= 0 or job.steps == 0 then
    M.finish()
    return
  end
  local clock = M.clock
  local start = clock.now()
  local interval = math.ceil(1000 / opts.fps)
  job.timer = clock.timer()
  job.timer:start(math.min(interval, job.duration), interval, function()
    if job.queued or active ~= job then
      return
    end
    job.queued = true
    clock.schedule(function()
      job.queued = false
      frame(job, math.min(1, (clock.now() - start) / job.duration))
    end)
  end)
end
return M
