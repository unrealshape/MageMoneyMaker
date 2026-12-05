test("scale defaults to 100", function()
  eq(Wow.boot():db().settings.scale, 100)
end)

test("scale is sanitized", function()
  local cases = { { "x", 100 }, { 0 / 0, 100 }, { 999, 130 }, { 10, 70 }, { 72, 70 }, { 87.4, 85 }, { 115, 115 } }
  for _, c in ipairs(cases) do
    local w = Wow.boot({ db = { settings = { destAuto = true, scale = c[1] } } })
    eq(w:db().settings.scale, c[2], tostring(c[1]))
  end
end)

test("snap scale is pure", function()
  local S = MageMoneyMaker.Settings
  eq(S.SnapScale(102), 100); eq(S.SnapScale(103), 105); eq(S.SnapScale(nil), 100)
end)
