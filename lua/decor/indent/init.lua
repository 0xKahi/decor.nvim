-- Draw indent guides during redraw. Nothing is stored in the buffer:
-- `layout` says where guides go, `scope` which one to emphasize per window.
local M = {}
local a = vim.api
local layout = require('decor.indent.layout')
local ns = a.nvim_create_namespace('decor_indent')
local config
local states = {} -- by window
local settings, styles, groups = {}, {}, {}
local attached = {} -- buffers whose line changes are followed

local function redraw(opts)
  a.nvim__redraw(opts) -- experimental API: keep every use here
end

local function option(name, win, buf)
  return a.nvim_get_option_value(name, win and { win = win } or { buf = buf })
end

local function ignored(buf)
  if config.ignore.buftype[option('buftype', nil, buf)] then
    return true
  end
  for _, part in ipairs(vim.split(option('filetype', nil, buf), '.', { plain = true })) do
    if config.ignore.filetype[part] then
      return true
    end
  end
  return false
end

-- Characters from 'listchars'; without 'list' everything is blank.
local function style(listchars)
  if styles[listchars] then
    return styles[listchars]
  end
  local out = { space = ' ', fill = ' ' }
  if listchars ~= '' then
    local fields = {}
    for _, item in ipairs(vim.split(listchars, ',', { plain = true })) do
      local key, value = item:match('^(%a+):(.*)$')
      if key then
        value = value:gsub('\\[xuU](%x+)', function(hex)
          return vim.fn.nr2char(tonumber(hex, 16), true)
        end)
        fields[key] = vim.fn.split(value, '\\zs')
      end
    end
    local function one(key)
      return fields[key] and fields[key][1]
    end
    out.space = one('space') or ' '
    out.lead, out.trail = one('lead'), one('trail')
    out.multispace, out.leadmultispace = fields.multispace, fields.leadmultispace
    local tab = fields.tab or { '^', 'I' }
    out.tab, out.fill, out.last = tab[1], tab[2] or ' ', tab[3]
    out.leadtab = fields.tab and fields.leadtab
    out.caret = not fields.tab
    -- With any lead field set, multispace no longer applies to indentation.
    out.leading = out.lead or out.leadmultispace or out.leadtab
  end
  styles[listchars] = out
  return out
end

-- Everything the layout of a line depends on, besides the text.
local function layoutOptions(win, buf, chars)
  local ft = option('filetype', nil, buf)
  local key = table.concat({
    option('shiftwidth', nil, buf),
    option('tabstop', nil, buf),
    option('vartabstop', nil, buf),
    tostring(option('expandtab', nil, buf)),
    tostring(chars.caret),
    ft,
  }, '|')
  if not settings[key] then
    local types = vim.split(ft, '.', { plain = true })
    settings[key] = {
      key = key,
      shiftwidth = option('shiftwidth', nil, buf),
      tabstop = option('tabstop', nil, buf),
      vartabstop = vim.tbl_map(tonumber, vim.split(option('vartabstop', nil, buf), ',', { trimempty = true })),
      tabs = not option('expandtab', nil, buf),
      caret = chars.caret,
      preproc = vim.list_contains(types, 'c') or vim.list_contains(types, 'cpp'),
      smart_cap = config.smart_cap,
    }
  end
  return settings[key]
end

local function pick(value, level)
  return type(value) == 'table' and value[(level - 1) % #value + 1] or value
end

-- Build virtual text for a row. `mark` is the scope guide on it, if any.
local function render(chars, cells, kind, leftcol, mark)
  local blank = kind == 'b'
  local out, level, run = {}, 0, 0
  local tab, fill, last = chars.tab, chars.fill, chars.last
  if chars.leadtab and kind ~= 'w' then
    tab, fill, last = chars.leadtab[1], chars.leadtab[2] or fill, chars.leadtab[3]
  end
  local function space(i)
    if blank then
      return ' '
    end
    -- multispace needs at least two spaces in a row
    local wide = run > 1 or cells:find('^[is]', i + 1)
    local char = wide and chars.multispace
    if kind == 'w' then
      char = chars.trail or char
    elseif chars.leading then
      char = wide and chars.leadmultispace or chars.lead
    end
    return pick(char or chars.space, run)
  end
  for i = 1, #cells do
    local cell = cells:sub(i, i)
    local guide = cell:find('[it1]') ~= nil
    local scoped = mark and mark.col == i - 1
    local char
    run = cell:find('[is]') and run + 1 or 0
    level = guide and level + 1 or level
    if guide or scoped then
      local n = guide and level or level + 1
      if cell == 'i' or cell == 's' then
        char = pick(config.char, n)
      else
        char = pick(config.tab_char or (cell == '1' and last) or tab or config.char, n)
      end
      if scoped then
        local own = config.scope.char and pick(config.scope.char, mark.index)
        char = own and own ~= '' and own or char
      end
      if char == '' then
        char, guide, scoped = nil, false, false
      end
    end
    if not char then
      if cell == 'i' or cell == 's' then
        char = space(i)
      elseif blank then
        char = ' '
      else
        char = (cell == 'e' or cell == '1') and last or cell == 't' and tab or fill
      end
    end
    if i > leftcol then
      local hl
      if guide or scoped then
        hl = scoped and pick(groups.scope, mark.index) or pick(groups.guide, level)
        -- The base group stops text styles from bleeding through.
        hl = { groups.base, pick(groups.whitespace, level), groups.base, hl }
        out[#out + 1] = { char, hl }
      else
        local previous = out[#out]
        if previous and previous.level == level then
          previous[1] = previous[1] .. char
        else
          out[#out + 1] = { char, { groups.base, pick(groups.whitespace, level) }, level = level }
        end
      end
    end
  end
  for _, chunk in ipairs(out) do
    chunk.level = nil
  end
  return out
end

-- The guides a row should show in a window: cells and an optional scope mark.
local function content(st, rows, row)
  local cells, kind, scope = rows.cells[row], rows.kinds[row], st.scope
  local mark
  if scope and row > scope.first and row <= scope.last then
    local col = scope.col
    if #cells > col then
      mark = scope
    elseif kind == 'b' then
      local ref = rows.after[row].cells:sub(col + 1, col + 1)
      local tab = ref == '' and st.opts.tabs or ref:find('[tfe1]')
      cells = cells .. ('s'):rep(col - #cells) .. (tab and 't' or 'i')
      mark = scope
    end
  end
  if kind == 'b' and config.whitespace.remove_blankline_trail then
    local stop = cells:find('[^it1]*$') - 1
    cells = cells:sub(1, math.max(stop, mark and mark.col + 1 or 0))
  end
  return cells, mark
end

local function draw(st, rows, row)
  local cells, mark = content(st, rows, row)
  st.drawn[row], st.marks[row] = cells, mark and mark.id or false
  local wrapped = st.wrap ~= nil and #cells <= st.wrap
  if #cells <= st.leftcol or (st.partial == row and not wrapped) then
    return
  end
  local kind = rows.kinds[row]
  local key = table.concat({ kind, cells, st.leftcol, mark and mark.id or '' }, '|')
  local cache = st.chars.texts
  if not cache then
    cache = { n = 0 }
    st.chars.texts = cache
  end
  if not cache[key] then
    if cache.n >= 1000 then
      cache = { n = 0 }
      st.chars.texts = cache
    end
    cache.n = cache.n + 1
    cache[key] = render(st.chars, cells, kind, st.leftcol, mark)
  end
  a.nvim_buf_set_extmark(st.buf, ns, row, 0, {
    ephemeral = true,
    virt_text = cache[key],
    virt_text_pos = 'overlay',
    -- An overlay on a partly scrolled line would land after its indentation.
    virt_text_win_col = st.partial == row and 0 or nil,
    virt_text_repeat_linebreak = wrapped,
    hl_mode = 'combine',
    priority = 1,
  })
end

-- Widest indentation that 'breakindent' repeats unchanged on wrapped rows.
local function wrapLimit(win)
  if not config.repeat_linebreak or not option('wrap', win) or not option('breakindent', win) then
    return
  end
  local min = 20
  for _, item in ipairs(vim.split(option('breakindentopt', win), ',', { plain = true })) do
    local key, value = item:match('^(%a+):?(.*)$')
    if key == 'sbr' or key == 'column' or (key == 'shift' and tonumber(value) < 0) then
      return
    end
    min = key == 'min' and tonumber(value) or min
  end
  local info = vim.fn.getwininfo(win)[1]
  return info.width - info.textoff - min
end

-- Repaint visible rows that no longer match what was last drawn on them.
local function reconcile(win, st)
  if not a.nvim_win_is_valid(win) or a.nvim_win_get_buf(win) ~= st.buf or not st.active then
    return
  end
  if a.nvim_buf_get_changedtick(st.buf) ~= st.tick then
    return -- the redraw for this edit is still to come
  end
  local first, last
  if st.stale then
    st.stale = false
    first, last = st.top, st.bot
  else
    for row, cells in pairs(st.drawn) do
      local now, mark = content(st, layout.rows(st.buf, st.opts, row, row), row)
      if now ~= cells or (mark and mark.id or false) ~= st.marks[row] then
        first, last = math.min(first or row, row), math.max(last or row, row)
      end
    end
  end
  if first then
    redraw({ win = win, range = { first, math.min(last + 1, a.nvim_buf_line_count(st.buf)) } })
  end
end

-- Keep what is known about each row in step with inserted and deleted lines.
-- Neovim itself repaints the changed lines and moves the ones below.
local function shift(st, first, last, by)
  for _, name in ipairs({ 'drawn', 'marks' }) do
    local moved = {}
    for row, value in pairs(st[name]) do
      if row < first then
        moved[row] = value
      elseif row >= last then
        moved[row + by] = value
      end
    end
    st[name] = moved
  end
  local scope = st.scope
  if scope and by ~= 0 and last <= scope.last then
    st.scope = vim.tbl_extend('force', scope, {
      first = last <= scope.first and scope.first + by or scope.first,
      last = scope.last + by,
    })
  end
end

local function follow(buf)
  local token = {}
  local function stop()
    if attached[buf] == token then
      attached[buf] = nil
    end
  end
  attached[buf] = token
  a.nvim_buf_attach(buf, false, {
    on_lines = function(_, _, _, first, last, now)
      if attached[buf] ~= token then
        return true
      end
      local shown = false
      for _, st in pairs(states) do
        if st.buf == buf then
          shown = true
          shift(st, first, last, now - last)
        end
      end
      if not shown then
        stop()
        return true
      end
    end,
    on_reload = function() end, -- stay attached; everything is repainted
    on_detach = stop,
  })
end

local function later(win, st, name, fn)
  if st[name] then
    return
  end
  st[name] = true
  vim.schedule(function()
    st[name] = false
    -- Setup, closing the window or changing its buffer replaces the state.
    if states[win] == st then
      fn(win, st)
    end
  end)
end

local function applyScope(win, st, first, last)
  local scope
  if first and last > first then
    local function line(row)
      return a.nvim_buf_get_lines(st.buf, row, row + 1, false)[1] or ''
    end
    local floor = math.max(first, last - layout.limit)
    while last > floor and line(last) == '' do
      last = last - 1
    end
    local x = layout.parse(line(first):match('^[ \t]*'), st.opts)
    local y = layout.parse(line(last):match('^[ \t]*'), st.opts)
    local cells = #y < #x and y or x
    scope = { first = first, last = last, col = #cells, index = layout.levels(cells) + 1 }
    scope.id = scope.col .. ':' .. scope.index
  end
  if not vim.deep_equal(scope, st.scope) then
    st.scope = scope
    reconcile(win, st)
  end
end

local function lookup(win, st)
  if not a.nvim_win_is_valid(win) or a.nvim_win_get_buf(win) ~= st.buf or not st.active then
    return
  end
  local pos, tick = a.nvim_win_get_cursor(win), a.nvim_buf_get_changedtick(st.buf)
  local looked = { pos[1], pos[2], tick }
  if st.parsing == tick or vim.deep_equal(st.looked, looked) then
    return
  end
  st.looked, st.parsing = looked, tick
  require('decor.indent.scope').find(st.buf, pos[1] - 1, pos[2], config.scope, function(first, last)
    if states[win] ~= st or st.looked ~= looked then
      return
    end
    st.parsing = nil
    if not a.nvim_win_is_valid(win) or a.nvim_win_get_buf(win) ~= st.buf then
      return
    end
    pos = a.nvim_win_get_cursor(win)
    if vim.deep_equal(looked, { pos[1], pos[2], a.nvim_buf_get_changedtick(st.buf) }) then
      applyScope(win, st, first, last)
    else
      st.looked = nil -- moved on while parsing
      M.request(win)
    end
  end)
end

-- While Decor scrolls, the scope stays as it was: resolving it for every frame
-- would repaint it over and over. The end of the scroll asks for it again.
local function scrolling(win)
  local animate = package.loaded['decor.animate']
  local job = animate and animate.current()
  return job and job.kind == 'scroll' and win == a.nvim_get_current_win()
end

-- Look up the scope around a window's cursor soon.
function M.request(win)
  win = win or a.nvim_get_current_win()
  local st = states[win]
  if config and config.scope.enable and st and st.active and not scrolling(win) then
    later(win, st, 'looking', lookup)
  end
end

local function onWin(_, win, buf, top, bot)
  local st = states[win]
  if not st or st.buf ~= buf then
    for other in pairs(states) do
      if not a.nvim_win_is_valid(other) then
        states[other] = nil
      end
    end
    st = { buf = buf, drawn = {}, marks = {} }
    states[win] = st
  end
  local active = not ignored(buf)
  local changed = st.active ~= nil and st.active ~= active
  st.active = active
  st.top, st.bot = top, bot
  if not active then
    st.drawn, st.marks = {}, {}
    st.scope, st.looked, st.parsing = nil, nil, nil
    if changed then
      later(win, st, 'clearing', function()
        redraw({ win = win, valid = false })
      end)
    end
    return false
  end
  st.chars = style(option('list', win) and option('listchars', win) or '')
  local opts = layoutOptions(win, buf, st.chars)
  local tick = a.nvim_buf_get_changedtick(buf)
  if not attached[buf] then
    follow(buf)
  end
  if changed or (st.opts and st.opts ~= opts) then
    st.stale = true
  end
  if st.stale or (st.tick and st.tick ~= tick) then
    later(win, st, 'checking', reconcile)
  end
  if st.opts ~= opts then
    st.looked, st.parsing = nil, nil
  end
  st.opts, st.tick = opts, tick
  for row in pairs(st.drawn) do
    if row < top or row > bot then
      st.drawn[row], st.marks[row] = nil, nil
    end
  end
  local view = a.nvim_win_call(win, vim.fn.winsaveview)
  st.leftcol = option('wrap', win) and 0 or view.leftcol
  st.partial = view.skipcol > 0 and top or nil -- the first row starts mid-line
  st.wrap = wrapLimit(win)
  st.folds = option('foldenable', win)
  st.foldtext = option('foldtext', win) ~= ''
  st.row = -1
  -- Lay out the view at once, unless closed folds hide most of it.
  if bot - top <= 2 * a.nvim_win_get_height(win) then
    layout.rows(buf, opts, top, bot)
  end
  if config.scope.enable then
    local pos, looked = a.nvim_win_get_cursor(win), st.looked
    if not looked or looked[1] ~= pos[1] or looked[2] ~= pos[2] or looked[3] ~= tick then
      M.request(win)
    end
  end
end

local function onRange(_, win, buf, first, _, last, stop)
  local st = states[win]
  last = math.min(stop == 0 and last - 1 or last, a.nvim_buf_line_count(buf) - 1)
  first = math.max(first, st.row + 1) -- long lines arrive in pieces
  local folds = st.folds
    and a.nvim_win_call(win, function()
      local out, row = {}, first
      while row <= last do
        local stops = vim.fn.foldclosedend(row + 1)
        if stops ~= -1 then
          out[row] = stops
          row = stops
        else
          row = row + 1
        end
      end
      return out
    end)
  local row = first
  while row <= last do
    local fold = folds and folds[row]
    if fold and st.foldtext then
      st.drawn[row], st.marks[row] = nil, nil
    else
      draw(st, layout.rows(buf, st.opts, row, row), row)
    end
    if fold then
      for hidden in pairs(st.drawn) do
        if hidden > row and hidden < fold then
          st.drawn[hidden], st.marks[hidden] = nil, nil
        end
      end
    end
    row = fold or row + 1
  end
  st.row = math.max(st.row, last)
end

-- Give the default groups a color unless the user or colorscheme did.
local owned = {}
local function highlights()
  a.nvim_set_hl(0, 'DecorIndentBase', { nocombine = true, cterm = { nocombine = true } })
  for name, from in pairs({
    DecorIndent = { 'IblIndent', 'Whitespace' },
    DecorIndentWhitespace = { 'IblWhitespace', 'Whitespace' },
    DecorIndentScope = { 'IblScope', 'LineNr' },
  }) do
    local current = a.nvim_get_hl(0, { name = name, create = false })
    if vim.tbl_isempty(current) or (owned[name] and current.link == owned[name]) then
      local ibl = a.nvim_get_hl(0, { name = from[1], create = false })
      owned[name] = vim.tbl_isempty(ibl) and from[2] or from[1]
      a.nvim_set_hl(0, name, { link = owned[name] })
    end
  end
end

local function ids(names)
  return vim.tbl_map(a.nvim_get_hl_id_by_name, type(names) == 'table' and names or { names })
end

function M.setup(options, group)
  M.disable()
  config = options
  highlights()
  groups = {
    base = a.nvim_get_hl_id_by_name('DecorIndentBase'),
    guide = ids(config.highlight),
    whitespace = ids(config.whitespace.highlight),
    scope = ids(config.scope.highlight),
  }
  local function on(events, fn, pattern)
    a.nvim_create_autocmd(events, { group = group, pattern = pattern, callback = fn })
  end
  on('ColorScheme', function()
    highlights()
    vim.schedule(highlights) -- other handlers may define Ibl* groups next
  end)
  on('OptionSet', function()
    redraw({ valid = false })
  end, {
    'shiftwidth',
    'tabstop',
    'vartabstop',
    'expandtab',
    'list',
    'listchars',
    'breakindent',
    'breakindentopt',
    'foldtext',
    'buftype',
  })
  on('FileType', function(e)
    require('decor.indent.scope').clear(e.buf)
    for win, st in pairs(states) do
      if st.buf == e.buf then
        st.looked, st.parsing = nil, nil
        M.request(win)
      end
    end
    redraw({ buf = e.buf, valid = false })
  end)
  if config.scope.enable then
    on({ 'CursorMoved', 'CursorMovedI', 'WinEnter', 'BufWinEnter' }, function()
      M.request()
    end)
  end
  on('WinClosed', function(e)
    states[tonumber(e.match)] = nil
  end)
  on('BufWipeout', function(e)
    M.forget(e.buf)
  end)
  a.nvim_set_decoration_provider(ns, { on_win = onWin, on_range = onRange })
  redraw({ valid = false })
end

function M.forget(buf)
  layout.clear(buf)
  if buf then
    attached[buf] = nil
  end
  if package.loaded['decor.indent.scope'] then
    package.loaded['decor.indent.scope'].clear(buf)
  end
  for win, st in pairs(states) do
    if not buf or st.buf == buf then
      states[win] = nil
    end
  end
end

function M.disable()
  if not config then
    return
  end
  config = nil
  settings, styles, attached = {}, {}, {}
  M.forget()
  a.nvim_set_decoration_provider(ns, {})
  redraw({ valid = false })
end

-- For tests: how much is retained.
function M.retained()
  return { windows = vim.tbl_count(states), buffers = layout.cached() }
end
return M
