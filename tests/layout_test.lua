local l = require('lazy-windows.windows.layout')
test('branch constraints', function()
  local row = {}
  local s = { tree = { 'row', row }, sizes = {}, fixed = {}, bar = {}, min = { w = 10, h = 2 } }
  for i = 1, 12 do
    row[i] = { 'leaf', i }
    s.sizes[i] = { w = 20, h = 10 }
    s.bar[i] = 0
    s.fixed[i] = {}
  end
  s.fixed[2].w = true
  local out = l.plan(s, 1, { w = true })
  eq(out[1].w, 120)
  eq(out[2].w, 20)
  eq(out[12].w, 10)
  s.tree = { 'row', { { 'col', { row[1], row[2] } }, row[3] } }
  s.sizes[3] = { w = 60, h = 21 }
  out = l.plan(s, 1, { w = true, h = true })
  eq(out[1], { w = 20, h = 18 })
  eq(out[2], { w = 20, h = 2 })
  eq(out[3], { w = 60, h = 21 })
end)
test('shared axis uses complete branch spans', function()
  local function leaf(id)
    return { 'leaf', id }
  end
  local top = { 'row', { leaf(1), leaf(2) } }
  local bottom = { 'row', { leaf(3), leaf(4) } }
  local s =
    { tree = { 'row', { { 'col', { top, bottom } }, leaf(5) } }, sizes = {}, fixed = {}, bar = {}, min = { w = 1 } }
  for i, w in ipairs({ 30, 48, 39, 39, 40 }) do
    s.sizes[i] = { w = w }
    s.fixed[i] = { w = i == 1 }
    s.bar[i] = 0
  end
  local out = l.plan(s, nil, { w = true })
  eq(out[1].w, 30)
  assert(math.abs(out[3].w - out[5].w) <= 1 and math.abs(out[4].w - out[5].w) <= 1)
end)
