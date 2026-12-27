local M = {}
local a = vim.api
local plugin = require('lazy-windows')
local layout = require('lazy-windows.windows.layout')
local resize = require('lazy-windows.windows.resize')
local function state(c, s)
  local tab = a.nvim_get_current_tabpage()
  c.tabs = c.tabs or {}
  local st = c.tabs[tab] or {}
  c.tabs[tab] = st
  if st.signature ~= s.signature then
    st.zoom = nil
    st.w = nil
    st.signature = s.signature
  end
  return st
end
local function focus(c)
  local opts = c.windows
  local w = a.nvim_get_current_win()
  if layout.ignored(w, opts) then
    return
  end
  local s = layout.snapshot(opts)
  if s.tree[1] == 'leaf' then
    state(c, s)
    return
  end
  local st = state(c, s)
  if st.w == w and st.buf == a.nvim_get_current_buf() then
    return
  end
  st.w = w
  st.buf = a.nvim_get_current_buf()
  local target
  if st.zoom then
    if st.zoom.win == w then
      return
    end
    target = st.zoom.original
    st.zoom = nil
  end
  if opts.autowidth.enable then
    local padding = opts.autowidth.filetype[vim.bo.filetype] or opts.autowidth.padding
    local want = (vim.bo.textwidth == 0 and 80 or vim.bo.textwidth) + padding
    target = layout.plan(s, w, { w = true }, want, target)
  end
  if target then
    resize(s, target, opts.animation.duration)
  end
end
function M.event(e, c)
  if e.event == 'TabClosed' then
    for tab in pairs(c.tabs or {}) do
      if not a.nvim_tabpage_is_valid(tab) then
        c.tabs[tab] = nil
      end
    end
  end
  if e.event == 'VimResized' then
    c.tabs = {}
  end
  if c.pending then
    return
  end
  c.pending = true
  vim.schedule(function()
    if plugin.config ~= c or not c.pending then
      return
    end
    c.pending = false
    focus(c)
  end)
end
function M.action(key)
  local c = plugin.config
  local opts = c.windows
  local w = a.nvim_get_current_win()
  if layout.ignored(w, opts) then
    return
  end
  c.pending = false
  local s = layout.snapshot(opts)
  local st = state(c, s)
  if s.tree[1] == 'leaf' then
    return
  end
  st.w = w
  st.buf = a.nvim_get_current_buf()
  local z = st.zoom
  local target
  if key == '=' then
    st.zoom = nil
    target = layout.plan(s, nil, { w = true, h = true })
  elseif z and z.key == key and z.win == w then
    st.zoom = nil
    target = z.original
  else
    local original = z and z.original or s.sizes
    st.zoom = { key = key, win = w, original = original }
    local axes = key == '_' and { h = true } or key == '|' and { w = true } or { w = true, h = true }
    target = layout.plan(s, w, axes, nil, original)
  end
  resize(s, target, opts.animation.duration)
end
return M
