-- Compare rendered guides with indent-blankline.nvim, cell by cell.
--   IBL=path/to/indent-blankline.nvim [PARSERS=dir] nvim --headless -u NONE -i NONE -l tests/compare_ibl.lua [FILE...]
-- PARSERS is a runtime directory with extra treesitter parsers (for Python).
function eq(x, y)
  assert(vim.deep_equal(x, y), vim.inspect(x) .. ' != ' .. vim.inspect(y))
end
local tui = dofile('tests/tui.lua')
local ibl = vim.fn.expand(vim.env.IBL or vim.fn.stdpath('data') .. '/lazy/indent-blankline.nvim')
assert(vim.uv.fs_stat(ibl), 'set IBL to an indent-blankline.nvim checkout')

local python = {
  'import os',
  '',
  'class A(object):',
  '    x = 1',
  '',
  '    def f(self, a,',
  '          b):',
  '        for i in range(3):',
  '            if a:',
  '                print(a,',
  '                      b)',
  '',
  '            else:',
  '                pass',
  '',
  '        return [',
  '            1,',
  '',
  '        ]',
  '',
  'def g():',
  '    with open("x") as f:',
  '        return f',
}
local c = {
  '#include <stdio.h>',
  '',
  'int main(void)',
  '{',
  '    int a = 1;',
  '    if (a) {',
  '#ifdef X',
  '        for (;;) {',
  '            call(a,',
  '                 a);',
  '',
  '        }',
  '#endif',
  '    }',
  '',
  '    switch (a) {',
  '    case 1:',
  '        break;',
  '    }',
  '',
  '}',
}
local function tabbed(lines)
  return vim.tbl_map(function(line)
    return (
      line:gsub('^ +', function(space)
        return ('\t'):rep(math.floor(#space / 4)) .. (' '):rep(#space % 4)
      end)
    )
  end, lines)
end
local fixtures = {
  { 'python', python, 4 },
  { 'c', c, 4 },
  { 'c with tabs', tabbed(c), 4, tabs = true },
  { 'python with tabs', tabbed(python), 4, tabs = true },
}
-- Cases where Decor is meant to differ; see BENCHMARK.md.
table.insert(fixtures, {
  'c edge cases',
  {
    'void f() {',
    '',
    '}',
    'void g() {',
    '    if (x) {',
    '        a();',
    '',
    '                b();',
    '    # pragma x',
    '    }',
    '   odd(',
    '           c);',
    '}',
  },
  4,
})
for _, path in ipairs(#arg > 0 and arg or { 'lua/decor/scroll/init.lua', 'lua/decor/animate.lua' }) do
  table.insert(fixtures, 1, { 'lua', vim.fn.readfile(path), 2, path = path })
end

-- Text and color of every screen cell, for each cursor line.
local function capture(plugin, fixture)
  local screens = {}
  tui(function(t)
    t.lua(
      [[local plugin, ibl, parsers = ...
      vim.api.nvim_set_hl(0, 'IblIndent', { fg = '#0000ff' })
      vim.api.nvim_set_hl(0, 'IblWhitespace', { fg = '#00ff00' })
      vim.api.nvim_set_hl(0, 'IblScope', { fg = '#ff0000' })
      if parsers ~= '' then vim.opt.rtp:append(parsers) end
      if plugin == 'ibl' then
        vim.opt.rtp:prepend(ibl)
        local hooks = require('ibl.hooks')
        hooks.register(hooks.type.SKIP_LINE, hooks.builtin.skip_preproc_lines)
        require('ibl').setup({ debounce = 1, scope = { show_start = false, show_end = false } })
      else
        setup()
      end]],
      plugin,
      ibl,
      vim.env.PARSERS or ''
    )
    local ft = fixture[1]:match('^%w+')
    t.buf(fixture[2], ft, ('set sw=%d ts=%d %s'):format(fixture[3], fixture[3], fixture.tabs and 'noet' or 'et'))
    for line = 1, #fixture[2] do
      t.lua('vim.api.nvim_win_set_cursor(0, { ..., 0 }) vim.cmd("normal! ^") vim.fn.winrestview({ topline = 1 })', line)
      vim.wait(30)
      t.settle()
      screens[line] = t.lua(
        [[local out, colors = {}, { [0xff] = '┆', [0xff0000] = '█' }
        for row = 1, ... do
          local cells = {}
          for col = 1, 40 do
            local cell = vim.api.nvim__inspect_cell(1, row - 1, col - 1)
            cells[col] = cell[1] == '▎' and (colors[(cell[2] or {}).foreground] or '?') or cell[1]
          end
          out[row] = table.concat(cells)
        end
        return out]],
        #fixture[2]
      )
    end
  end, { lines = #fixture[2] + 2, columns = 100 })
  return screens
end

for _, fixture in ipairs(fixtures) do
  local theirs, ours = capture('ibl', fixture), capture('decor', fixture)
  local rows, total, seen = 0, 0, {}
  local text = table.concat(vim.iter(theirs):flatten():totable())
  assert(text:find('┆') and text:find('█'), 'no guides or scope from indent-blankline.nvim')
  for line = 1, #ours do
    for row = 1, #ours[line] do
      total = total + 1
      if ours[line][row] ~= theirs[line][row] then
        rows = rows + 1
        local key = row .. ours[line][row] .. theirs[line][row]
        if not seen[key] then
          seen[key] = true
          print(
            ('  row %d, cursor %d\n    ibl   |%s\n    decor |%s'):format(row, line, theirs[line][row], ours[line][row])
          )
        end
      end
    end
  end
  print(('%s %s: %d of %d rows differ'):format(fixture[1], fixture.path or '', rows, total))
end
