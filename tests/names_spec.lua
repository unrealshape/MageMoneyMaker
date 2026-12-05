local function N() return MageMoneyMaker.Names end
local function B() return MageMoneyMaker.Buyers end
local function R() return MageMoneyMaker.Requests end

local function whisper(w, msg, sender, guid) w:chat("CHAT_MSG_WHISPER", msg, sender, guid) end
local function channel(w, msg, sender, guid) w:chat("CHAT_MSG_CHANNEL", msg, sender, guid) end

test("key is the same for hyphen, space and plain forms of one name", function()
  Wow.boot()
  eq(N().Key("Anna-Berg"), "Anna Berg")
  eq(N().Key("Anna Berg"), "Anna Berg")
  eq(N().Key("Anna"), "Anna")
  eq(N().Key("Anna-Home"), "Anna")
end)

test("key of nothing or a secret is nil", function()
  local w = Wow.boot()
  eq(N().Key(nil), nil)
  eq(N().Key(w:secret("Zed")), nil)
  eq(N().OfUnit(nil), nil)
end)

test("a unit name is first name plus surname", function()
  local w = Wow.boot({ members = { "Anna Berg", "Bob" } })
  eq(N().OfUnit("party1"), "Anna Berg")
  eq(N().OfUnit("party2"), "Bob")
  eq(N().OfUnit("party3"), nil)
  eq(N().OfUnit("player"), "Mage")
  w.state.group.members[3] = w:secret("Zed")
  eq(N().OfUnit("party3"), nil)
end)

test("a name without surname equals only the first word of a full name", function()
  local w = Wow.boot({ members = { "Anna Berg" } })
  w.state.group.noLookup = true
  eq(N().InGroup("Anna-Berg"), true)
  eq(N().InGroup("Anna Berg"), true)
  eq(N().InGroup("Anna"), true)
  eq(N().InGroup("Ann"), false)
  eq(N().InGroup("Anna-Stein"), false)
  eq(N().InGroup("Berg"), false)
end)

test("a roster unit with a surname matches a name that has none, and the reverse", function()
  local w = Wow.boot({ members = { "Anna" } })
  w.state.group.noLookup = true
  eq(N().InGroup("Anna-Berg"), true)
  eq(N().InGroup("Anna"), true)
  eq(N().InGroup("Bob"), false)
end)

test("raid units are scanned too", function()
  local w = Wow.boot({ members = { "Bob", "Anna Berg" } })
  w.state.group.raid = true
  w.state.group.noLookup = true
  eq(N().InGroup("Anna-Berg"), true)
  eq(N().InGroup("Cid"), false)
end)

test("a group id match wins over names", function()
  local w = Wow.boot()
  w.state.group.guids = { ["Player-1"] = true }
  eq(N().InGroup("Nobody", "Player-1"), true)
  eq(N().InGroup("Nobody", "Player-2"), false)
  eq(N().InGroup("Nobody"), false)
end)

test("a missing group id function falls back to names", function()
  local w = Wow.boot({ members = { "Bob" }, without = { "C_PartyInfo.IsGUIDInGroup" } })
  eq(N().InGroup("Bob", "Player-1"), true)
  eq(N().InGroup("Cid", "Player-1"), false)
end)

test("secret names and ids are never compared", function()
  local w = Wow.boot({ members = { "Bob" } })
  eq(N().InGroup(w:secret("Zed")), false)
  eq(N().InGroup("Bob", w:secret("Player-1")), true)
  w.state.group.members[2] = w:secret("Zed")
  eq(N().InGroup("Cid"), false)
end)

test("own message is ignored when the sender carries the surname", function()
  local w = Wow.boot({ player = "Anna Berg" })
  channel(w, "wtb port org", "Anna-Berg")
  channel(w, "wtb port org", "Anna Berg")
  channel(w, "wtb port org", "Anna")
  eq(#w.invites, 0)
  channel(w, "wtb port org", "Anna-Stein")
  eq(w.invites, { "Anna-Stein" })
end)

test("a buyer invited with a hyphenated name is recognised when the roster says first and surname", function()
  local w = Wow.boot()
  whisper(w, "org", "Anna-Berg")
  eq(w.invites, { "Anna-Berg" })
  eq(B():Label("Anna Berg"), "Orgrimmar")
  eq(B():Label("Anna-Berg"), "Orgrimmar")
  w.state.group.noLookup = true
  w:join("Anna Berg")
  w:leave("Anna Berg")
  eq(B():Label("Anna-Berg"), nil)
end)

test("a buyer in the group is not invited again", function()
  local w = Wow.boot()
  whisper(w, "org", "Anna-Berg")
  w.state.group.noLookup = true
  w:join("Anna Berg")
  w:advance(120)
  whisper(w, "org", "Anna-Berg")
  channel(w, "wtb port org", "Anna-Berg")
  eq(#w.invites, 1)
end)

test("the group id keeps a member from being invited again", function()
  local w = Wow.boot()
  w.state.group.guids = { ["Player-9"] = true }
  channel(w, "wtb port org", "Anna-Berg", "Player-9")
  eq(#w.invites, 0)
  channel(w, "wtb port org", "Anna-Berg", "Player-8")
  eq(#w.invites, 1)
end)

test("the cooldown holds across spellings of one name", function()
  local w = Wow.boot()
  channel(w, "wtb port org", "Anna-Berg")
  channel(w, "wtb port org", "Anna Berg")
  eq(w.invites, { "Anna-Berg" })
end)

test("a request is found and dismissed by any spelling", function()
  local w = Wow.boot()
  R():Add("Anna-Berg", "lf port", nil)
  R():Add("Anna Berg", "lf port again", nil)
  eq(#R():List(), 1)
  R():Dismiss("Anna-Berg")
  eq(#R():List(), 0)
end)

test("a request disappears when the roster shows the member", function()
  local w = Wow.boot()
  R():Add("Anna-Berg", "lf port", nil)
  w.state.group.noLookup = true
  w:join("Anna Berg")
  eq(#R():List(), 0)
end)

test("kick passes the full name as the client expects it", function()
  local w = Wow.boot({ members = { "Anna Berg" } })
  w.state.hardware = true
  local m = MageMoneyMaker.Group:Members()
  eq({ m[1].name, m[1].display }, { "Anna Berg", "Anna Berg" })
  eq(MageMoneyMaker.Group:Kick(m[1].name), true)
  eq(w.kicks, { "Anna Berg" })
  eq(w.kickArgs[1], { nil, true })
end)

test("old names without surname behave as before", function()
  local w = Wow.boot({ members = { "Bob" } })
  eq(N().Key("Bob"), "Bob")
  eq(N().InGroup("Bob"), true)
  eq(MageMoneyMaker.Group:Members()[1].display, "Bob")
  channel(w, "wtb port org", "Buyer")
  eq(w.invites, { "Buyer" })
end)
