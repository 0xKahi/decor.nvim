local M = {}
local CTRL_E, CTRL_Y = vim.keycode('<C-E>'), vim.keycode('<C-Y>')

function M.equal(current, target)
  for key, value in pairs(target) do
    if current[key] ~= value then
      return false
    end
  end
  return true
end

function M.keys(key, count)
  local height = vim.fn.winheight(0)
  local page = key == '<C-F>' or key == '<C-B>'
  if page then
    count = height * math.max(count, 1)
    key = key == '<C-F>' and '<C-D>' or '<C-U>'
  elseif count == 0 and (key == '<C-E>' or key == '<C-Y>') then
    count = math.max(1, math.floor(height / 10))
  end
  return (count > 0 and tostring(count) or '') .. vim.keycode(key), page
end
function M.destination(key, count)
  local keys, page = M.keys(key, count)
  local saved = vim.wo.scroll
  local ok, err = pcall(vim.cmd.normal, { args = { keys }, bang = true })
  if page then
    vim.wo.scroll = saved
  end
  if not ok then
    error(err)
  end
  return vim.fn.winsaveview()
end
function M.safe(x, y)
  if
    vim.wo.diff
    or vim.wo.scrollbind
    or vim.wo.cursorbind
    or x.leftcol ~= y.leftcol
    or x.skipcol + y.skipcol + x.topfill + y.topfill > 0
  then
    return false
  end
  local first = math.min(x.topline, y.topline)
  local last = math.min(vim.api.nvim_buf_line_count(0), math.max(x.topline, y.topline) + vim.fn.winheight(0))
  local rows = last - first + 1
  if rows > 512 then
    return false
  end
  local height = vim.api.nvim_win_text_height(0, { start_row = first - 1, end_row = last - 1, max_height = rows + 1 })
  if height.fill > 0 or height.all ~= rows then
    return false
  end
  if vim.wo.wrap and vim.wo.foldenable then
    for line = first, last do
      if vim.fn.foldclosed(line) ~= -1 then
        return false
      end
    end
  end
  return true
end
-- Use native scrolling on uniform paths. Scrolloff can move the cursor
-- independently, so check the resulting view even after a cursor correction.
function M.restore(target)
  local f = vim.fn
  local delta = target.topline - f.line('w0')
  if delta ~= 0 then
    local key = delta > 0 and CTRL_E or CTRL_Y
    vim.cmd.normal({ args = { math.abs(delta) .. key }, bang = true })
  end
  -- Avoid taking two view snapshots when the cursor obviously needs moving.
  local current = f.line('.') == target.lnum and f.col('.') == target.col + 1 and f.winsaveview()
  if not current or current.coladd ~= target.coladd or current.curswant ~= target.curswant then
    f.cursor({ target.lnum, target.col + 1, target.coladd, target.curswant + 1 })
    current = f.winsaveview()
  end
  if not M.equal(current, target) then
    f.winrestview(target)
  end
end

function M.apply(from, to, t)
  M.restore(M.interpolate(from, to, t))
end

function M.interpolate(x, y, t)
  if t == 1 then
    return y
  end
  local v = {}
  for key, value in pairs(x) do
    v[key] = value
  end
  v.lnum = math.floor(x.lnum + (y.lnum - x.lnum) * t + 0.5)
  v.topline = math.floor(x.topline + (y.topline - x.topline) * t + 0.5)
  return v
end
return M
