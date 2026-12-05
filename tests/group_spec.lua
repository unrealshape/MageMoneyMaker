local function G() return MageMoneyMaker.Group end

test("members exclude the player in party and raid", function()
  local w = Wow.boot({ members = { "Bob", "Cid-Other" } })
  eq(G():Count(), 2)
  local m = G():Members()
  eq({ m[1].name, m[1].display, m[2].name, m[2].display }, { "Bob", "Bob", "Cid-Other", "Cid" })
  w.state.group.raid = true
  eq(#G():Members(), 2)
end)

test("kick is refused without lead", function()
  local w = Wow.boot({ members = { "Bob" } })
  w.state.group.leader = false; w.state.hardware = true
  local okk, why = G():CanKick()
  eq(okk, false); has(why, "Gruppenleiter")
  eq(G():Kick("Bob"), false); eq(#w.kicks, 0)
  w.state.group.raid = true; w.state.group.assistant = true
  eq(G():Kick("Bob"), true); eq(w.kicks, { "Bob" })
end)

test("secret names are never compared", function()
  local w = Wow.boot({ members = { "Bob" } })
  w.state.group.members[2] = w:secret("Zed")
  w.state.hardware = true
  local m = G():Members()
  eq({ m[2].secret, m[2].display, m[2].name }, { true, "Unbekannt", nil })
  eq(G():KickAll(), 1); eq(w.kicks, { "Bob" })
end)

test("kick all confirm expires", function()
  local w = Wow.boot({ members = { "Bob", "Cid" } })
  w.state.hardware = true
  eq(G():RequestKickAll(), "armed"); eq(G():IsArmed(), true)
  w:advance(3.5)
  eq(G():IsArmed(), false)
  eq(G():RequestKickAll(), "armed"); eq(#w.kicks, 0)
  w:advance(1)
  eq(G():RequestKickAll(), "kicked"); eq(w.kicks, { "Bob", "Cid" })
end)

test("kick all on an empty group", function()
  Wow.boot()
  eq(G():RequestKickAll(), "empty"); eq(G():IsArmed(), false)
end)

test("leave only in a group", function()
  local w = Wow.boot()
  w.state.hardware = true
  eq(G():Leave(), false); eq(w.leaves, 0)
  w:join("Bob")
  eq(G():Leave(), true); eq(w.leaves, 1)
end)

test("legacy client uses the global kick and leave", function()
  local w = Wow.boot({ api = "legacy", members = { "Bob" } })
  w.state.hardware = true
  eq(G():Kick("Bob"), true); eq(G():Leave(), true)
  eq({ #w.kicks, w.leaves }, { 1, 1 })
end)

test("roster and leader changes refresh the views", function()
  local w = Wow.boot()
  local n = 0
  MageMoneyMaker.Events.onChange = function() n = n + 1 end
  w:join("Bob")
  w:fire("PARTY_LEADER_CHANGED")
  eq(n, 2)
end)

test("an emptied group disarms kick all", function()
  local w = Wow.boot({ members = { "Bob" } })
  w.state.hardware = true
  eq(G():RequestKickAll(), "armed")
  w:leave("Bob")
  w:join("Cid")
  eq(G():IsArmed(), false)
  eq(G():RequestKickAll(), "armed")
  eq(#w.kicks, 0)
end)

test("losing the lead disarms kick all", function()
  local w = Wow.boot({ members = { "Bob" } })
  w.state.hardware = true
  eq(G():RequestKickAll(), "armed")
  w.state.group.leader = false
  w:fire("PARTY_LEADER_CHANGED")
  w.state.group.leader = true
  w:fire("PARTY_LEADER_CHANGED")
  eq(G():RequestKickAll(), "armed")
  eq(#w.kicks, 0)
end)

test("a refused request disarms kick all", function()
  local w = Wow.boot({ members = { "Bob" } })
  w.state.hardware = true
  eq(G():RequestKickAll(), "armed")
  w.state.group.leader = false
  eq(G():RequestKickAll(), "denied")
  w.state.group.leader = true
  eq(G():RequestKickAll(), "armed")
  w.state.group.members = {}
  eq(G():IsArmed(), false)
  w.state.group.members = { "Cid" }
  eq(G():RequestKickAll(), "armed")
  eq(#w.kicks, 0)
end)

test("leaving the group disarms kick all", function()
  local w = Wow.boot({ members = { "Bob" } })
  w.state.hardware = true
  eq(G():RequestKickAll(), "armed")
  eq(G():Leave(), true)
  eq(G():IsArmed(), false)
end)

test("members without loaded names are not kickable", function()
  local w = Wow.boot({ members = { "Bob", "Unknown" } })
  w.state.hardware = true
  local m = G():Members()
  eq({ m[2].secret, m[2].display, m[2].name }, { false, "Unbekannt", nil })
  eq(G():KickAll(), 1); eq(w.kicks, { "Bob" })
end)

test("name updates of group units refresh the views", function()
  local w = Wow.boot({ members = { "Bob" } })
  local n = 0
  MageMoneyMaker.Events.onChange = function() n = n + 1 end
  w:fire("UNIT_NAME_UPDATE", "party1")
  w:fire("UNIT_NAME_UPDATE", "raid12")
  eq(n, 2)
  for _, unit in ipairs({ "player", "target", "nameplate3", "partypet1", "raidpet2", w:secret("party1") }) do
    w:fire("UNIT_NAME_UPDATE", unit)
  end
  eq(n, 2)
end)

test("leave needs a confirmation that expires", function()
  local w = Wow.boot({ members = { "Bob" } })
  w.state.hardware = true
  eq(G():RequestLeave(), "armed"); eq(G():IsLeaveArmed(), true)
  w:advance(3.5)
  eq(G():IsLeaveArmed(), false)
  eq(G():RequestLeave(), "armed"); eq(w.leaves, 0)
  w:advance(1)
  eq(G():RequestLeave(), "left"); eq(w.leaves, 1)
  eq(G():IsLeaveArmed(), false)
end)

test("leave outside a group stays disarmed", function()
  Wow.boot()
  eq(G():RequestLeave(), "empty"); eq(G():IsLeaveArmed(), false)
end)

test("an emptied group disarms leave", function()
  local w = Wow.boot({ members = { "Bob" } })
  w.state.hardware = true
  eq(G():RequestLeave(), "armed")
  w:leave("Bob")
  w:join("Cid")
  eq(G():IsLeaveArmed(), false)
  eq(G():RequestLeave(), "armed")
  eq(w.leaves, 0)
end)
