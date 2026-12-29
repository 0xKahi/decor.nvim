local M = {}
function M.highlight()
  vim.api.nvim_set_hl(0, 'DecorHiddenCursor', { blend = 100, nocombine = true })
end

local function events()
  return vim.split(vim.o.eventignore, ',', { plain = true, trimempty = true })
end

function M.acquire(job, opts)
  if not opts.hide_cursor and #opts.ignored_events == 0 then
    return
  end
  local added = {}
  local before, hidden
  -- Install the release hook before the first write: an OptionSet handler
  -- can fail or cancel the job in the middle of acquisition.
  job.release = function()
    if not job.release then
      return
    end
    job.release = nil
    if next(added) then
      local keep = vim.tbl_filter(function(event)
        return not added[event]
      end, events())
      local value = table.concat(keep, ',')
      if value ~= vim.o.eventignore then
        vim.o.eventignore = value
      end
    end
    if hidden and vim.o.guicursor == hidden then
      vim.o.guicursor = before
    end
  end
  if opts.hide_cursor then
    before = vim.o.guicursor
    hidden = (before == '' and '' or before .. ',') .. 'a:DecorHiddenCursor'
    vim.o.guicursor = hidden
  end
  if not job.release or #opts.ignored_events == 0 then
    return
  end
  local list = events()
  local seen = {}
  for _, event in ipairs(list) do
    seen[event:lower()] = true
  end
  if seen.all then
    return
  end
  for _, event in ipairs(opts.ignored_events) do
    if not seen[event:lower()] then
      added[event] = true
      seen[event:lower()] = true
      table.insert(list, event)
    end
  end
  if next(added) then
    vim.o.eventignore = table.concat(list, ',')
  end
end
return M
