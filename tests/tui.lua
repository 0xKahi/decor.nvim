-- Drive a child Neovim with an attached TUI and read back its screen.
-- Usage: tui(function(t) t.lua('...'); t.cells({ '▎ foo' }) end)
local a = vim.api
local function wait(what, fn, ms)
  if not vim.wait(ms or 5000, fn, 2) then
    error('timed out waiting for ' .. what, 3)
  end
end

local function alive(pid)
  return vim.uv.kill(pid, 0) == 0
end

return function(fn, opts)
  opts = opts or {}
  local sock = vim.fn.tempname()
  local answered = false
  local job = vim.fn.jobstart({ vim.v.progpath, '-u', 'NONE', '-i', 'NONE', '-n', '--listen', sock }, {
    pty = true,
    width = opts.columns or 40,
    height = opts.lines or 14,
    env = { TERM = 'xterm-256color', COLORTERM = 'truecolor', NVIM = '', XDG_DATA_HOME = sock .. '.data' },
    on_stdout = function(id, data)
      -- Answer the startup status request, as a real terminal would.
      if table.concat(data):find('\27[5n', 1, true) then
        a.nvim_chan_send(id, '\27[0n')
        answered = true
      end
    end,
  })
  assert(job > 0, 'cannot start Neovim')
  local pids, chan = { vim.fn.jobpid(job) }, nil
  local t = { pids = pids }

  -- Run Lua in the child; its return value comes back.
  function t.lua(code, ...)
    return vim.rpcrequest(chan, 'nvim_exec_lua', code, { ... })
  end
  -- Send real keys through the terminal, unlike nvim_input.
  function t.keys(keys)
    local bytes = vim.keycode(keys)
    assert(not bytes:find('\128', 1, true), 'not a plain terminal key: ' .. keys)
    a.nvim_chan_send(job, bytes)
  end
  -- Let the child handle queued callbacks and redraws without giving it input.
  function t.settle()
    local last
    wait('the screen to settle', function()
      local now = t.lua('return _G.redraws')
      local same = last == now
      last = now
      vim.wait(15)
      return same
    end)
  end
  -- One screen row (1-based) as text, without trailing blanks.
  function t.row(row, first, last)
    return (
      t.lua(
        [[local row, first, last = ...
        local out = {}
        for col = first or 1, last or vim.o.columns do
          out[#out + 1] = vim.api.nvim__inspect_cell(1, row - 1, col - 1)[1]
        end
        return table.concat(out)]],
        row,
        first,
        last
      ):gsub('%s+$', '')
    )
  end
  -- Highlight attributes of one screen cell (1-based).
  function t.hl(row, col)
    return t.lua('return vim.api.nvim__inspect_cell(1, ...)[2] or {}', row - 1, col - 1)
  end
  -- Compare screen rows with a list of strings.
  function t.cells(expected, first, last)
    t.settle()
    local got = {}
    for i = 1, #expected do
      got[i] = t.row(i, first, last)
    end
    eq(got, expected)
  end
  -- Fill the current buffer and set its filetype.
  function t.buf(lines, ft, cmd)
    t.lua(
      [[local lines, ft, cmd = ...
      vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
      if cmd then vim.cmd(cmd) end
      vim.bo.filetype = ft
      vim.bo.modified = false]],
      lines,
      ft or 'text',
      cmd
    )
  end

  local ok, err = xpcall(function()
    wait('the child socket', function()
      local connected, id = pcall(vim.fn.sockconnect, 'pipe', sock, { rpc = true })
      chan = connected and id > 0 and id or nil
      return chan
    end)
    pids[2] = t.lua('return vim.fn.getpid()')
    wait('the TUI', function()
      return answered and t.lua('return #vim.api.nvim_list_uis()') == 1
    end)
    vim.wait(20) -- let the child read the answer before keeping it busy
    t.lua([[
      vim.opt.rtp:prepend('.')
      vim.cmd('set laststatus=0 noruler noshowcmd noshowmode shortmess+=IF fillchars=eob:\\  termguicolors')
      vim.cmd('set nomore messagesopt=wait:0,history:500') -- a prompt would block requests
      vim.cmd('set shiftwidth=2 expandtab nowrap noswapfile')
      -- The first inspection resets the highlight table, so get it over with.
      vim.api.nvim__inspect_cell(1, 0, 0)
      _G.redraws = 0
      vim.api.nvim_set_decoration_provider(vim.api.nvim_create_namespace('test_redraws'), {
        on_end = function() _G.redraws = _G.redraws + 1 end,
      })
      -- Setup with only the feature under test.
      function _G.setup(indent)
        require('decor').setup({ illuminate = { enable = false }, windows = { enable = false }, smooth_scroll = { enable = false }, indent = indent })
      end]])
    fn(t)
    local messages = t.lua([[return vim.v.errmsg .. vim.api.nvim_exec2('messages', { output = true }).output]])
    if messages:find('Error') or messages:find('E%d+:') then
      error('child reported: ' .. messages)
    end
  end, debug.traceback)

  if chan then
    pcall(vim.rpcnotify, chan, 'nvim_command', 'qa!')
  end
  if vim.fn.jobwait({ job }, 2000)[1] < 0 then
    vim.fn.jobstop(job)
    vim.fn.jobwait({ job }, 1000)
  end
  if chan then
    pcall(vim.fn.chanclose, chan)
  end
  if pids[2] and not vim.wait(2000, function()
    return not alive(pids[2])
  end) then
    vim.uv.kill(pids[2], 'sigkill')
  end
  vim.fn.delete(sock)
  if not ok then
    error(err, 0)
  end
end
