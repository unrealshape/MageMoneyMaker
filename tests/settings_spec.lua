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

local ANCHORS = {
  "TOPLEFT", "TOP", "TOPRIGHT", "LEFT", "CENTER", "RIGHT", "BOTTOMLEFT", "BOTTOM", "BOTTOMRIGHT",
}

local function pointOf(frame)
  local point, _, relativePoint, x, y = frame:GetPoint()
  return { point, relativePoint, x, y }
end

test("a saved position with an unusable anchor or offset is dropped", function()
  local broken = {
    { "BOGUS", "TOP", 1, 2 }, { "TOP", "BOGUS", 1, 2 }, { "top", "TOP", 1, 2 }, { "", "TOP", 1, 2 },
    { "TOP", "TOP", 0 / 0, 2 }, { "TOP", "TOP", 1, 0 / 0 },
    { "TOP", "TOP", math.huge, 2 }, { "TOP", "TOP", 1, -math.huge },
    { "TOP", "TOP", 10001, 2 }, { "TOP", "TOP", 1, -10001 },
  }
  for _, key in ipairs({ "pos", "barPos" }) do
    for i, position in ipairs(broken) do
      local w = Wow.boot({ db = { settings = { destAuto = true, [key] = position } } })
      eq(w:db().settings[key], nil, key .. " #" .. i)
    end
  end
end)

test("a corrupted saved position still gets the window and the bar created", function()
  local w = Wow.boot({ db = { settings = {
    destAuto = true, pos = { "BOGUS", "TOP", 1, 2 }, barPos = { "TOP", "TOP", 0 / 0, 2 },
  } } })
  eq(pointOf(w:frame("MageMoneyMakerFrame")), { "CENTER", "CENTER", 0, 0 })
  eq(pointOf(w:frame("MageMoneyMakerBar")), { "TOP", "TOP", 0, -20 })
end)

test("a saved position is kept for every anchor and at the offset limits", function()
  for _, anchor in ipairs(ANCHORS) do
    local w = Wow.boot({ db = { settings = {
      destAuto = true, pos = { anchor, anchor, 10000, -10000 }, barPos = { anchor, "CENTER", -10000, 10000 },
    } } })
    eq(w:db().settings.pos, { anchor, anchor, 10000, -10000 }, anchor)
    eq(w:db().settings.barPos, { anchor, "CENTER", -10000, 10000 }, anchor)
    eq(pointOf(w:frame("MageMoneyMakerBar")), { anchor, "CENTER", -10000, 10000 }, anchor)
  end
  local w = Wow.boot({ db = { settings = {
    destAuto = true, pos = { "CENTER", "CENTER", 0, 0 }, barPos = { "TOP", "TOPLEFT", -3.5, 12.25 },
  } } })
  eq(w:db().settings.pos, { "CENTER", "CENTER", 0, 0 })
  eq(w:db().settings.barPos, { "TOP", "TOPLEFT", -3.5, 12.25 })
end)
