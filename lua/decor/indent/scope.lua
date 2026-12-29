-- Find the lines of the treesitter scope around a position.
local M = {}
local ts = vim.treesitter
local languages = require('decor.indent.languages')
-- Buffers without a parser (by filetype) and parses that timed out (by tick).
local missing, failed = {}, {}

local function parser(buf)
  local ft = vim.bo[buf].filetype
  -- Looking for a parser that is not installed searches the runtime path.
  if missing[buf] == ft and not ts.highlighter.active[buf] then
    return
  end
  local ok, tree = pcall(ts.get_parser, buf)
  tree = ok and tree or nil
  missing[buf] = not tree and ft or nil
  return tree
end

local function matches(set, lang, kind)
  local all, own = set['*'], set[lang]
  return all and (all[kind] or all['*']) or own and (own[kind] or own['*'])
end

-- Prefer an embedded language, then the language around it.
local function pick(tree, range, opts)
  if opts.injected_languages then
    for _, child in pairs(tree:children()) do
      local node = child:contains(range) and pick(child, range, opts)
      if node then
        return node
      end
    end
  end
  local lang = tree:lang()
  if opts.exclude.language[lang] then
    return
  end
  local known = languages[lang] or {}
  local node = tree:named_node_for_range(range)
  while node do
    local kind = node:type()
    if
      matches(opts.include.node_type, lang, kind)
      or (known[kind] and not matches(opts.exclude.node_type, lang, kind))
    then
      return node
    end
    node = node:parent()
  end
end

-- Call done(first, last) with 0-based rows, or done() without a scope. That
-- happens immediately when the tree is current, otherwise once parsing ends,
-- and never if the buffer is wiped first.
function M.find(buf, row, col, opts, done)
  local tree = parser(buf)
  if not tree or failed[buf] == vim.b[buf].changedtick then
    return done()
  end
  local waiting, finished, err = false, false, nil
  local function finish()
    if err then
      failed[buf] = vim.b[buf].changedtick
      return done()
    end
    -- Measure from the line start: a scope that begins and ends beside the
    -- cursor on one line has no guide to show.
    local node = pick(tree, { row, 0, row, col }, opts)
    if not node then
      return done()
    end
    local first, _, last, stop = node:range()
    done(first, (stop == 0 and last > first) and last - 1 or last)
  end
  local ok = pcall(tree.parse, tree, opts.injected_languages and { row, 0, row + 1, 0 } or nil, function(e)
    finished, err = true, e
    if waiting and vim.api.nvim_buf_is_loaded(buf) then
      finish()
    end
  end)
  waiting = true
  if not ok then
    done()
  elseif finished then
    finish()
  end
end

function M.clear(buf)
  if buf then
    missing[buf], failed[buf] = nil, nil
  else
    missing, failed = {}, {}
  end
end
return M
