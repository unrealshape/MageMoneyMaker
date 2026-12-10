local function L() return MageMoneyMaker.PortalLock end

local function printedCount(w, needle)
  local n = 0
  for _, line in ipairs(w.printed) do
    if line:find(needle, 1, true) then n = n + 1 end
  end
  return n
end

local function printedAny(w, needle)
  for _, line in ipairs(w.printed) do
    if line:find(needle, 1, true) then return true end
  end
  return false
end

test("start locks while the mage stands at the portal", function()
  local w = Wow.boot()
  L():Start()
  eq({ L():IsLocked() }, { true, 0 })
  w:moveTo(39, 0); eq({ L():IsLocked() }, { true, 39 })
  w:moveTo(40, 0); eq(L():IsLocked(), false)
end)

test("the lock ends after sixty seconds", function()
  local w = Wow.boot()
  L():Start()
  w:advance(59.9); eq(L():IsLocked(), true)
  w:advance(0.1); eq(L():IsLocked(), false)
end)

test("a different map ends the lock", function()
  local w = Wow.boot()
  L():Start()
  w:moveTo(0, 0, 2); eq(L():IsLocked(), false)
end)

test("release ends the lock", function()
  Wow.boot()
  L():Start()
  L():Release(); eq(L():IsLocked(), false)
end)

test("the map fallback measures in world coordinates", function()
  local w = Wow.boot({ position = "map" })
  L():Start()
  w:moveTo(30, 0); eq({ L():IsLocked() }, { true, 30 })
  w:moveTo(50, 0); eq(L():IsLocked(), false)
end)

test("lock without position ends only by time or release", function()
  local w = Wow.boot({ position = "none" })
  L():Start()
  eq({ L():IsLocked() }, { true, nil })
  w:moveTo(500, 0); eq(L():IsLocked(), true)
  w:advance(60); eq(L():IsLocked(), false)
end)

test("tick reports the end once", function()
  local w = Wow.boot()
  L():Start()
  eq(L():Tick(), false)
  w:moveTo(50, 0)
  eq(L():Tick(), true)
  eq(L():Tick(), false)
end)

test("source names the first usable position function", function()
  Wow.boot(); eq(L():Source(), "UnitPosition")
  Wow.boot({ position = "map" }); eq(L():Source(), "C_Map")
  Wow.boot({ position = "none" }); eq(L():Source(), "keine")
end)

test("a locked request is listed, sound once per lock, line once per five seconds", function()
  local w = Wow.boot()
  L():Start()
  w:chat("CHAT_MSG_CHANNEL", "wtb port org", "Buyer")
  eq(#w.invites, 0)
  eq(MageMoneyMaker.Requests:Count(), 1)
  eq(#w.sounds, 1); eq(w.sounds[1], 8959)
  local warning = "Portal in der Nähe (0 yd) – 40 yd weggehen oder 'Freigeben' klicken"
  eq(printedCount(w, warning), 1)
  w:chat("CHAT_MSG_CHANNEL", "wtb port org", "Other")
  eq(printedCount(w, warning), 1)
  w:advance(5)
  w:chat("CHAT_MSG_CHANNEL", "wtb port uc", "Third")
  eq(#w.sounds, 1)
  eq(printedCount(w, warning), 2)
end)

test("a new lock plays the sound again", function()
  local w = Wow.boot()
  L():Start()
  L():Warn()
  L():Release()
  L():Start()
  L():Warn()
  eq(#w.sounds, 2)
end)

test("a click on Einladen still invites while locked", function()
  local w = Wow.boot()
  L():Start()
  MageMoneyMaker.Requests:Add("Buyer", "port?", nil)
  eq(MageMoneyMaker.Inviter:InviteRequest("Buyer"), "invited")
  eq(w.invites, { "Buyer" })
end)

test("invites resume after walking away", function()
  local w = Wow.boot()
  L():Start()
  w:moveTo(50, 0)
  w:chat("CHAT_MSG_CHANNEL", "wtb port org", "Buyer")
  eq(w.invites, { "Buyer" })
end)

test("the advert is refused while locked", function()
  local w = Wow.boot()
  L():Start()
  w.state.hardware = true
  MageMoneyMaker.Messages:PostAd()
  w.state.hardware = false
  eq(#w.sent, 0)
  ok(printedAny(w, "Portal in der Nähe: Werbung gesperrt."), "refusal line")
end)

test("a portal cast locks, another spell does not", function()
  local w = Wow.boot()
  w:cast(10140)
  eq(L():IsLocked(), false)
  w:cast(11417)
  eq(L():IsLocked(), true)
end)

test("a portal cast keeps the payments until the lock ends", function()
  local w = Wow.boot({ members = { "Alice" } })
  MageMoneyMaker.Payments:Record("Alice", 10000)
  w:cast(11417)
  eq({ MageMoneyMaker.Payments:Summary() }, { 1, 1 })
  w:moveTo(50, 0)
  eq(L():IsLocked(), false)
  eq({ MageMoneyMaker.Payments:Summary() }, { 0, 1 })
end)

test("every way the lock ends resets the payments once", function()
  local P = function() return MageMoneyMaker.Payments end
  -- release
  local w = Wow.boot({ members = { "Alice" } })
  P():Record("Alice", 10000); w:cast(11417)
  L():Release()
  eq(P():Amount("Alice"), nil)
  -- time, noticed by the ticker
  w = Wow.boot({ members = { "Alice" } })
  w:cast(11417); P():Record("Alice", 10000)
  w:advance(60)
  eq(P():Amount("Alice"), nil)
  -- another map
  w = Wow.boot({ members = { "Alice" } })
  w:cast(11417); P():Record("Alice", 10000)
  w:moveTo(0, 0, 2); L():IsLocked()
  eq(P():Amount("Alice"), nil)
  -- a release without a lock resets nothing
  w = Wow.boot({ members = { "Alice" } })
  P():Record("Alice", 10000)
  L():Release()
  eq(P():Amount("Alice"), 10000)
end)

test("the lock end keeps payments of players who have not joined", function()
  local w = Wow.boot({ members = { "Bob" } })
  w:cast(11417)
  MageMoneyMaker.Payments:Record("Alice", 10000)
  L():Release()
  w:join("Alice")
  eq(MageMoneyMaker.Payments:Amount("Alice"), 10000)
end)

test("marks are set again after the lock ends, not at the cast", function()
  local w = Wow.boot({ members = { "Alice" } })
  MageMoneyMaker.Payments:Record("Alice", 10000)
  w:cast(11417)
  eq(w.marks.party1, nil)
  L():Release()
  eq(w.marks.party1, 1)
end)

-- the advert button label follows in the UI task; here the refresh itself is checked
test("the ticker unlocks and refreshes after walking away", function()
  local w = Wow.boot()
  w:cast(11417)
  local n = 0
  MageMoneyMaker.Events.onChange = function() n = n + 1 end
  w:moveTo(50, 0)
  w:advance(5)
  ok(n > 0, "the views were refreshed")
  eq(L():IsLocked(), false)
end)

test("a cast by another unit does not lock", function()
  local w = Wow.boot()
  w:fire("UNIT_SPELLCAST_SUCCEEDED", "party1", "x", 11417)
  eq(L():IsLocked(), false)
end)
