test("apply keeps the top-left corner", function()
  Wow.boot()
  local f = CreateFrame("Frame", nil, UIParent)
  f._left, f._top = 100, 600
  eq(MageMoneyMaker.Scaling.Apply(f, 120), { "TOPLEFT", "BOTTOMLEFT", 100 * 1 / 1.2, 600 * 1 / 1.2 })
  eq(f:GetScale(), 1.2)
  ok(math.abs(f:GetLeft() * f:GetScale() - 100) < 1e-9)
end)

test("grip snaps and clamps", function()
  local w = Wow.boot()
  local f = CreateFrame("Frame", nil, UIParent)
  f._left, f._top = 100, 600
  local seen, done = {}, nil
  local grip = MageMoneyMaker.Scaling.Grip(f, 270,
    function(p) seen[#seen + 1] = p; MageMoneyMaker.Scaling.Apply(f, p) end,
    function(p) done = p end)
  local function corner() return 100 + 270 * f:GetScale() end
  w:drag(grip, corner(), 100 + 270 * 1.21)
  eq(done, 120)
  w:drag(grip, corner(), 5000); eq(done, 130)
  w:drag(grip, corner(), 0); eq(done, 70)
end)

test("a click on the grip does not resize", function()
  local w = Wow.boot()
  local f = CreateFrame("Frame", nil, UIParent)
  f._left, f._top = 100, 600
  local scaled, done = 0, 0
  local grip = MageMoneyMaker.Scaling.Grip(f, 270,
    function() scaled = scaled + 1 end, function() done = done + 1 end)
  -- the grip sits a few units inside the corner
  w:drag(grip, 360, 360)
  eq({ scaled, done }, { 0, 0 })
end)

test("the grip keeps the cursor offset while dragging", function()
  local w = Wow.boot()
  local f = CreateFrame("Frame", nil, UIParent)
  f._left, f._top = 100, 600
  local done
  local grip = MageMoneyMaker.Scaling.Grip(f, 270,
    function(p) MageMoneyMaker.Scaling.Apply(f, p) end, function(p) done = p end)
  w:drag(grip, 360, 360 + 27)
  eq(done, 110)
end)

test("grip stops dragging when hidden", function()
  local w = Wow.boot()
  local f = CreateFrame("Frame", nil, UIParent)
  local seen = 0
  local grip = MageMoneyMaker.Scaling.Grip(f, 270, function() seen = seen + 1 end, function() end)
  grip._scripts.OnMouseDown(grip, "LeftButton")
  grip._scripts.OnHide(grip)
  w.state.cursor.x = 500
  grip._scripts.OnUpdate(grip, 0.01)
  eq(seen, 0)
end)

test("button stays silent while disabled", function()
  local w = Wow.boot()
  local n = 0
  local b = MageMoneyMaker.Widgets.Button(UIParent, "X", function() n = n + 1 end, "tip")
  MageMoneyMaker.Widgets.StyleButton(b, true); b.reason = "Grund"
  w:click(b); eq(n, 0)
  w:hover(b); eq(w:tooltip(), { "X", "Grund" })
  MageMoneyMaker.Widgets.StyleButton(b, false)
  w:click(b); eq(n, 1)
end)
