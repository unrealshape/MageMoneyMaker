local function R() return MageMoneyMaker.RaidMarks end
local function P() return MageMoneyMaker.Payments end

local function printedCount(w, needle)
  local n = 0
  for _, line in ipairs(w.printed) do
    if line:find(needle, 1, true) then n = n + 1 end
  end
  return n
end

local BLOCKED = "Raid-Markierungen vom Client abgelehnt: bleiben für diese Sitzung aus."

test("each unpaid member gets its own icon", function()
  local w = Wow.boot({ members = { "Alice", "Bob" } })
  R():Sync()
  eq(w.marks, { party1 = 1, party2 = 2 })
  eq(R():IconFor("Bob"), 2)
end)

test("a payment removes the icon and frees it", function()
  local w = Wow.boot({ members = { "Alice", "Bob" } })
  R():Sync()
  P():Record("Alice", 10000)
  R():Sync()
  eq(w.marks, { party2 = 2 })
  eq(R():IconFor("Alice"), nil)
end)

test("sync never re-applies an icon the unit already carries", function()
  local w = Wow.boot({ members = { "Alice", "Bob" } })
  R():Sync()
  R():Sync()
  eq(#w.markCalls, 2)
  eq(w.marks, { party1 = 1, party2 = 2 })
end)

test("more than eight unpaid members: the rest get none", function()
  local names = {}
  for i = 1, 10 do names[i] = "M" .. string.char(96 + i) end
  local w = Wow.boot({ members = names })
  w.state.group.raid = true
  R():Sync()
  local n = 0
  for _ in pairs(w.marks) do n = n + 1 end
  eq(n, 8)
  eq(R():IconFor(names[9]), nil)
  eq(R():IconFor(names[10]), nil)
end)

test("reset marks everybody again", function()
  local w = Wow.boot({ members = { "Alice" } })
  P():Record("Alice", 10000)
  R():Sync()
  eq(w.marks.party1, nil)
  P():Reset()
  R():Sync()
  eq(w.marks.party1, 1)
end)

test("without leadership nothing is marked", function()
  local w = Wow.boot({ members = { "Alice" } })
  w.state.group.leader = false
  R():Sync()
  eq(#w.markCalls, 0)
end)

test("an assistant marks in a raid", function()
  local w = Wow.boot({ members = { "Alice" } })
  w.state.group.raid = true
  w.state.group.leader = false
  w.state.group.assistant = true
  R():Sync()
  eq(w.marks, { raid1 = 1 })
end)

test("missing functions keep the feature off", function()
  Wow.boot({ members = { "Alice" }, raidMarks = false })
  eq(R():Available(), false)
  R():Sync()
  eq(R():IconFor("Alice"), nil)
end)

test("a refused call blocks marking for the session", function()
  local w = Wow.boot({ members = { "Alice" }, markFails = true })
  R():Sync()
  eq(printedCount(w, BLOCKED), 1)
  eq(R():Available(), false)
  R():Sync()
  eq(printedCount(w, BLOCKED), 1)
end)

test("unreadable members are not marked", function()
  local w = Wow.boot({ members = { "Bob" } })
  w.state.group.members[2] = w:secret("Eve")
  R():Sync()
  eq(w.marks, { party1 = 1 })
end)

local function open(w, money, name)
  w.state.trade = { name = name, money = money }
  w:fire("TRADE_SHOW")
  w:fire("TRADE_MONEY_CHANGED")
end

test("joining marks the new member", function()
  local w = Wow.boot()
  w:join("Cid")
  eq(w.marks.party1, 1)
  w:join("Dan")
  eq(w.marks, { party1 = 1, party2 = 2 })
end)

test("a trade payment removes the mark", function()
  local w = Wow.boot()
  w:join("Alice")
  eq(w.marks.party1, 1)
  open(w, 10000, "Alice")
  w:fire("UI_INFO_MESSAGE", 1, ERR_TRADE_COMPLETE)
  eq(w.marks.party1, nil)
  eq(R():IconFor("Alice"), nil)
end)

test("a refused SetRaidTarget event blocks marking", function()
  local w = Wow.boot({ members = { "Alice" } })
  w:fire("ADDON_ACTION_BLOCKED", "MageMoneyMaker", "SetRaidTarget()")
  eq(R():Available(), false)
  eq(printedCount(w, BLOCKED), 1)
end)

test("a foreign icon is never moved or reused", function()
  local w = Wow.boot({ members = { "Alice", "Bob", "Cid" } })
  w.marks.party1 = 1 -- set by somebody else on an unpaid member
  w.marks.player = 2 -- on the mage
  R():Sync()
  eq(w.marks, { party1 = 1, player = 2, party2 = 3, party3 = 4 })
  eq(R():IconFor("Alice"), nil)
end)

test("only icons this addon set are taken back", function()
  local w = Wow.boot({ members = { "Alice" } })
  w.marks.party1 = 5
  R():Sync()
  P():Record("Alice", 10000)
  eq(w.marks.party1, 5)
  eq(#w.markCalls, 0)
end)

test("an icon is not set again right after it was applied", function()
  local w = Wow.boot({ members = { "Alice" } })
  R():Sync()
  w.marks.party1 = nil -- not readable yet
  R():Sync()
  eq(#w.markCalls, 1)
end)

test("an icon somebody removed or changed is left alone", function()
  local w = Wow.boot({ members = { "Alice" } })
  R():Sync()
  w:advance(3)
  w.marks.party1 = nil
  w:fire("RAID_TARGET_UPDATE")
  eq(#w.markCalls, 1)
  eq(R():IconFor("Alice"), nil)
  w.marks.party1 = 6
  P():Record("Alice", 10000)
  eq(w.marks.party1, 6)
  eq(#w.markCalls, 1)
end)

test("RAID_TARGET_UPDATE resyncs the marks", function()
  local w = Wow.boot({ members = { "Alice" } })
  w:fire("RAID_TARGET_UPDATE")
  eq(w.marks.party1, 1)
end)

test("a partial payment keeps the mark", function()
  local w = Wow.boot({ members = { "Alice" } })
  R():Sync()
  P():Record("Alice", 5000)
  eq(w.marks.party1, 1)
end)

test("no marks without an active scanner, own marks are taken back", function()
  local w = Wow.boot({ members = { "Alice" }, db = { settings = { enabled = false } } })
  R():Sync()
  eq(#w.markCalls, 0)
  local m = Wow.boot({ members = { "Alice" } })
  R():Sync()
  eq(m.marks.party1, 1)
  MageMoneyMaker.Settings.db.enabled = false
  R():Sync()
  eq(m.marks.party1, nil)
  local warrior = Wow.boot({ class = "WARRIOR", members = { "Alice" } })
  R():Sync()
  eq(#warrior.markCalls, 0)
end)

test("blocked reports the refusal for the self check", function()
  Wow.boot({ members = { "Alice" }, markFails = true })
  eq(R():Blocked(), false)
  R():Sync()
  eq(R():Blocked(), true)
end)
