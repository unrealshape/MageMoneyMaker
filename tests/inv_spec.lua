local ASK = "Which city do you need?"
local GREETING = "Hi Buyer! Portal to Orgrimmar: 1g. Please open trade once you're in the group."

local function whisper(w, msg, sender) w:chat("CHAT_MSG_WHISPER", msg, sender or "Buyer") end
local function channel(w, msg, sender) w:chat("CHAT_MSG_CHANNEL", msg, sender or "Buyer") end
local function M() return MageMoneyMaker.Matcher end
local function B() return MageMoneyMaker.Buyers end
local function R() return MageMoneyMaker.Requests end
local function norm(s) return MageMoneyMaker.Matcher.Normalize(s) end
local function lineWith(w, needle)
  for i = #w.printed, 1, -1 do
    if w.printed[i]:find(needle, 1, true) then return w.printed[i] end
  end
end
local function others(count)
  local members = {}
  for i = 1, count do members[i] = "Member" .. i end
  return members
end

test("invite words", function()
  Wow.boot()
  ok(M():Invite(norm("inv")))
  ok(M():Invite(norm("Invite pls!")))
  eq(M():Invite(norm("invoice")), nil)
end)

test("a request needs a port word and a separate buy word", function()
  Wow.boot()
  ok(M():Request(norm("LF mage")))
  ok(M():Request(norm("wtb portal")))
  ok(M():Request(norm("any port?")))
  eq(M():Request(norm("port")), nil)
  eq(M():Request(norm("wtb water")), nil)
end)

test("extra buy words count for requests", function()
  local w = Wow.boot()
  w:slash("kauf bitte")
  ok(M():Request(norm("bitte portal")))
end)

test("a place is named regardless of faction, weak words do not count", function()
  Wow.boot()
  ok(M():NamesPlace(norm("lf port sw")))
  ok(M():NamesPlace(norm("wtb water")))
  eq(M():NamesPlace(norm("lf port if anyone")), nil)
end)

test("whispered inv invites and asks for the city", function()
  local w = Wow.boot()
  whisper(w, "inv")
  eq(w.invites, { "Buyer" })
  eq(w.sent[1], { ASK, "WHISPER", nil, "Buyer" })
  has(lineWith(w, "eingeladen"), "Buyer -> ? eingeladen")
end)

test("german city question", function()
  local w = Wow.boot()
  w:db().settings.german = true
  whisper(w, "invite")
  eq(w.sent[1][1], "Welche Stadt brauchst du?")
end)

test("the city question follows the greeting option", function()
  local w = Wow.boot()
  w:db().settings.whisperPrice = false
  whisper(w, "inv")
  eq(#w.invites, 1); eq(#w.sent, 0)
end)

test("inv naming a city greets as before", function()
  local w = Wow.boot()
  whisper(w, "inv org")
  eq(w.sent[1], { GREETING, "WHISPER", nil, "Buyer" })
  has(lineWith(w, "eingeladen"), "Buyer -> Orgrimmar eingeladen")
end)

test("inv naming an unserved city does nothing", function()
  local w = Wow.boot()
  whisper(w, "inv sw")
  eq(#w.invites, 0); eq(#w.sent, 0)
end)

test("public inv alone never invites", function()
  local w = Wow.boot()
  channel(w, "inv")
  w:chat("CHAT_MSG_SAY", "inv", "Buyer")
  w:chat("CHAT_MSG_YELL", "invite", "Buyer")
  eq(#w.invites, 0)
end)

test("inv keeps cooldown, junk, source and group checks", function()
  local w = Wow.boot({ members = { "Cid" } })
  whisper(w, "inv"); whisper(w, "inv")
  whisper(w, "inv wts", "Other")
  whisper(w, "inv", "Cid")
  w:db().settings.channels.WHISPER = false
  whisper(w, "inv", "Third")
  eq(w.invites, { "Buyer" })
end)

test("the invite line is printed without debug", function()
  local w = Wow.boot()
  whisper(w, "water")
  has(lineWith(w, "eingeladen"), "Buyer -> Wasser eingeladen")
end)

test("a later whisper fills the destination", function()
  local w = Wow.boot()
  whisper(w, "inv")
  eq(B():Label("Buyer"), "?")
  w:advance(5)
  whisper(w, "org")
  eq(#w.invites, 1)
  eq(B():Label("Buyer"), "Orgrimmar")
end)

test("party and raid chat update invited players only", function()
  local w = Wow.boot()
  whisper(w, "inv")
  w:join("Buyer")
  w:chat("CHAT_MSG_PARTY", "uc pls", "Buyer")
  eq(B():Label("Buyer"), "Unterstadt")
  w:chat("CHAT_MSG_RAID_LEADER", "org", "Buyer")
  eq(B():Label("Buyer"), "Orgrimmar")
  w:join("Cid")
  w:chat("CHAT_MSG_PARTY", "org", "Cid")
  eq(B():Label("Cid"), nil)
end)

test("secret party chat is ignored", function()
  local w = Wow.boot()
  whisper(w, "inv")
  w:chat("CHAT_MSG_PARTY", w:secret("org"), "Buyer")
  w:chat("CHAT_MSG_RAID", "org", w:secret("Buyer"))
  eq(B():Label("Buyer"), "?")
  eq(B():Label(w:secret("Buyer")), nil)
end)

test("left players are forgotten, pending invites are kept", function()
  local w = Wow.boot()
  whisper(w, "inv")
  whisper(w, "org", "Cid")
  w:join("Buyer")
  w:join("Dan")
  w:leave("Buyer")
  eq(B():Label("Buyer"), nil)
  eq(B():Label("Cid"), "Orgrimmar")
  eq(B():Label("Dan"), nil)
end)

test("unanswered invites are forgotten after five minutes", function()
  local w = Wow.boot()
  whisper(w, "org")
  w:advance(601)
  eq(B():Label("Buyer"), nil)
end)

test("other realm names match the roster", function()
  local w = Wow.boot()
  whisper(w, "inv", "Cid-Other")
  whisper(w, "inv", "Bob-Home")
  w:join("Cid-Other"); w:join("Bob")
  local m = MageMoneyMaker.Group:Members()
  eq({ B():Label(m[1].name), B():Label(m[2].name) }, { "?", "?" })
  w:leave("Cid-Other")
  eq(B():Label("Cid-Other"), nil)
end)

test("a learned destination refreshes the views", function()
  local w = Wow.boot()
  local n = 0
  MageMoneyMaker.Events.onChange = function() n = n + 1 end
  whisper(w, "inv")
  n = 0
  whisper(w, "org")
  eq(n, 1)
  whisper(w, "hello")
  eq(n, 1)
end)
