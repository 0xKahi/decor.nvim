local M = {}

local TEXT = 1
local keyword = vim.regex([[^\k\+]])

function M.word()
  local line = vim.api.nvim_get_current_line()
  local col = vim.api.nvim_win_get_cursor(0)[2]
  local _, length = keyword:match_str(line:sub(col + 1))
  if not length then
    return
  end
  local first = col
  while first > 0 do
    local previous = first - 1 + vim.str_utf_start(line, first)
    if not keyword:match_str(line:sub(previous + 1, first)) then
      break
    end
    first = previous
  end
  return [[\C\V\<]] .. vim.fn.escape(line:sub(first + 1, col + length), [[\]]) .. [[\>]]
end

local function window_intervals(win, intervals)
  local line, bottom = vim.fn.line('w0'), vim.fn.line('w$')
  -- 'w$' omits a wrapped last line that is only partly displayed.
  if bottom < vim.fn.line('$') and vim.fn.screenpos(win, bottom + 1, 1).row > 0 then
    bottom = bottom + 1
  end
  local first
  while line <= bottom do
    local fold_end = vim.fn.foldclosedend(line)
    if fold_end == -1 then
      first = first or line
      line = line + 1
    else
      if first then
        table.insert(intervals, { first, line - 1 })
        first = nil
      end
      line = fold_end + 1
    end
  end
  if first then
    table.insert(intervals, { first, line - 1 })
  end
end

function M.visible(buf)
  buf = buf == 0 and vim.api.nvim_get_current_buf() or buf
  local intervals = {}
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.api.nvim_win_get_buf(win) == buf then
      vim.api.nvim_win_call(win, function()
        window_intervals(win, intervals)
      end)
    end
  end
  table.sort(intervals, function(a, b)
    return a[1] < b[1]
  end)
  local merged = {}
  for _, interval in ipairs(intervals) do
    local last = merged[#merged]
    if last and interval[1] <= last[2] + 1 then
      last[2] = math.max(last[2], interval[2])
    else
      table.insert(merged, interval)
    end
  end
  return merged
end

function M.scan(buf, pattern, intervals)
  local regex = vim.regex(pattern)
  local refs = {}
  -- \k and word boundaries follow the current buffer's 'iskeyword'.
  vim.api.nvim_buf_call(buf, function()
    for _, interval in ipairs(intervals) do
      for row = interval[1] - 1, interval[2] - 1 do
        local col = 0
        while true do
          local first, last = regex:match_line(buf, row, col)
          if not first then
            break
          end
          table.insert(refs, { row, col + first, row, col + last, TEXT })
          col = col + last
        end
      end
    end
  end)
  return refs
end

local method = 'textDocument/documentHighlight'

function M.supported(buf)
  return #vim.lsp.get_clients({ bufnr = buf, method = method }) > 0
end

function M.request(buf, callback)
  return vim.lsp.buf_request_all(buf, method, function(client)
    return vim.lsp.util.make_position_params(0, client.offset_encoding)
  end, callback)
end

local function compare(a, b)
  for i = 1, 5 do
    if a[i] ~= b[i] then
      return a[i] < b[i]
    end
  end
  return false
end

local function is_position(pos)
  return type(pos) == 'table' and type(pos.line) == 'number' and type(pos.character) == 'number'
end

local function is_item(item)
  local range = type(item) == 'table' and item.range
  return type(range) == 'table' and is_position(range.start) and is_position(range['end'])
end

function M.merge(buf, results)
  local refs = {}
  local count = vim.api.nvim_buf_line_count(buf)
  for id, reply in pairs(results) do
    local client = vim.lsp.get_client_by_id(id)
    if client and not reply.err and type(reply.result) == 'table' then
      for _, item in ipairs(reply.result) do
        local range = is_item(item) and item.range
        local first, last = range and range.start, range and range['end']
        if
          range
          and first.line >= 0
          and last.line < count
          and first.character >= 0
          and last.character >= 0
          and (first.line < last.line or (first.line == last.line and first.character < last.character))
        then
          local ok, r = pcall(vim.range.lsp, buf, range, client.offset_encoding)
          if ok and (r[1] < r[3] or r[2] < r[4]) then
            local kind = (item.kind == 2 or item.kind == 3) and item.kind or TEXT
            table.insert(refs, { r[1], r[2], r[3], r[4], kind })
          end
        end
      end
    end
  end
  table.sort(refs, compare)
  local unique = {}
  for _, r in ipairs(refs) do
    local prev = unique[#unique]
    if prev and prev[1] == r[1] and prev[2] == r[2] and prev[3] == r[3] and prev[4] == r[4] then
      prev[5] = r[5]
    else
      table.insert(unique, r)
    end
  end
  return unique
end

return M
