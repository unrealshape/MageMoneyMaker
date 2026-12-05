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
local function linesWith(w, needle)
  local n = 0
  for _, line in ipairs(w.printed) do
    if line:find(needle, 1, true) then n = n + 1 end
  end
  return n
end
local function greeting(city)
  return { "Hi Buyer! Portal to " .. city .. ": 1g. Please open trade once you're in the group.", "WHISPER", nil, "Buyer" }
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
  w:slash("kauf gimme")
  ok(M():Request(norm("gimme portal")))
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

test("unclear public requests are listed, not invited", function()
  local w = Wow.boot()
  channel(w, "LF mage pls", "Ann")
  eq(#w.invites, 0)
  local list = R():List()
  eq(#list, 1)
  eq({ list[1].name, list[1].sender, list[1].text }, { "Ann", "Ann", "LF mage pls" })
end)

test("requests naming a place, junk or no buy word are not listed", function()
  local w = Wow.boot()
  channel(w, "wtb port sw", "A"); channel(w, "wts port", "B")
  channel(w, "lfm tank port", "C"); channel(w, "port", "D")
  eq(R():Count(), 0)
end)

test("say and yell are collected, whispers are invited", function()
  local w = Wow.boot()
  w:chat("CHAT_MSG_SAY", "need a port", "Ann")
  w:chat("CHAT_MSG_YELL", "wtb portal", "Bob")
  whisper(w, "need a port", "Cid")
  eq(R():Count(), 2)
  eq(w.invites, { "Cid" })
end)

test("newest first, one per player, five at most", function()
  local w = Wow.boot()
  for i = 1, 6 do channel(w, "lf mage", "P" .. i); w:advance(1) end
  local function names()
    local t = {}
    for i, e in ipairs(R():List()) do t[i] = e.name end
    return t
  end
  eq(names(), { "P6", "P5", "P4", "P3", "P2" })
  channel(w, "wtb port", "P4")
  eq(names(), { "P4", "P6", "P5", "P3", "P2" })
end)

test("requests expire after two minutes and refresh the views", function()
  local w = Wow.boot()
  channel(w, "lf mage", "Ann")
  local n = 0
  MageMoneyMaker.Events.onChange = function() n = n + 1 end
  w:advance(119)
  eq(R():Count(), 1)
  w:advance(6)
  eq(R():Count(), 0)
  ok(n >= 1, "no refresh after expiry")
end)

test("an expiry noticed by one view only still refreshes the others", function()
  local w = Wow.boot()
  local button = w:byText("Anfragen 0", w:frame("MageMoneyMakerBar"))
  w:advance(1)
  w:slash("")
  channel(w, "lf mage", "Ann")
  w:advance(121)
  MageMoneyMaker.Window.Refresh()
  eq(w:textsOf(button), { "Anfragen 1" })
  w:advance(5)
  eq(w:textsOf(button), { "Anfragen 0" })
  local n = 0
  MageMoneyMaker.Events.onChange = function() n = n + 1 end
  w:advance(10)
  eq(n, 0)
end)

test("group members are not listed", function()
  local w = Wow.boot({ members = { "Ann" } })
  channel(w, "lf mage", "Ann")
  eq(R():Count(), 0)
end)

test("a new request refreshes the views", function()
  local w = Wow.boot()
  local n = 0
  MageMoneyMaker.Events.onChange = function() n = n + 1 end
  channel(w, "lf mage", "Ann")
  eq(n, 1)
end)

test("inviting a request asks for the city", function()
  local w = Wow.boot()
  channel(w, "lf mage", "Ann")
  eq(MageMoneyMaker.Inviter:InviteRequest("Ann"), "invited")
  eq(w.invites, { "Ann" })
  eq(w.sent[1], { ASK, "WHISPER", nil, "Ann" })
  eq(R():Count(), 0)
  eq(B():Label("Ann"), "?")
  has(lineWith(w, "eingeladen"), "Ann -> ? eingeladen")
end)

test("a refused request invite keeps the entry and says why", function()
  local w = Wow.boot({ members = others(4) })
  channel(w, "lf mage", "Ann")
  eq(MageMoneyMaker.Inviter:InviteRequest("Ann"), "Gruppe voll")
  eq(#w.invites, 0)
  eq(R():Count(), 1)
  has(lineWith(w, "nicht eingeladen"), "Ann nicht eingeladen (Gruppe voll)")
end)

test("a request of someone who joined meanwhile is dropped", function()
  local w = Wow.boot()
  channel(w, "lf mage", "Ann")
  w:join("Ann")
  eq(MageMoneyMaker.Inviter:InviteRequest("Ann"), "member")
  eq(#w.invites, 0)
  eq(R():Count(), 0)
end)

test("an auto invite removes the player's request", function()
  local w = Wow.boot()
  channel(w, "lf mage", "Ann")
  channel(w, "wtb port org", "Ann")
  eq(w.invites, { "Ann" })
  eq(R():Count(), 0)
end)

test("dismissing a request", function()
  local w = Wow.boot()
  channel(w, "lf mage", "Ann")
  R():Dismiss("Ann")
  eq(R():Count(), 0)
end)

test("collecting a request creates no timers", function()
  local w = Wow.boot()
  local before = w.timers
  channel(w, "lf mage", "Ann")
  eq(w.timers, before)
end)

test("paused: nothing automatic, bookkeeping continues", function()
  local w = Wow.boot()
  channel(w, "lf mage", "Ann")
  eq(R():Count(), 1)
  w:slash("off")
  eq(R():Count(), 0)
  channel(w, "lf mage", "Bob"); whisper(w, "inv"); whisper(w, "org", "Cid")
  eq(R():Count(), 0); eq(#w.invites, 0)
  eq(MageMoneyMaker.Inviter:InviteRequest("Ann"), "paused")
  w.state.trade.name = "Alice"
  w:fire("TRADE_SHOW")
  w.state.trade.money = 10000
  w:fire("TRADE_MONEY_CHANGED")
  w:fire("UI_INFO_MESSAGE", 1, ERR_TRADE_COMPLETE)
  eq(#w.sent, 0)
  eq(MageMoneyMaker.Stats:Bucket("session").income, 10000)
  w.state.hardware = true
  MageMoneyMaker.Messages:PostAd()
  w.state.hardware = false
  eq(#w.sent, 0); eq(#w.blocked, 0)
  has(w.printed[#w.printed], "Pausiert: Werbung wird nicht gepostet.")
  w:slash("on")
  eq(R():Count(), 0)
end)

local function foreignAdvert(german)
  local w = Wow.boot()
  w:db().settings.german = german
  local ad = MageMoneyMaker.Messages:BuildAd()
  has(ad, "'inv'")
  channel(w, ad, "Seller")
  w:chat("CHAT_MSG_YELL", ad, "Yeller")
  w:chat("CHAT_MSG_SAY", ad, "Sayer")
  whisper(w, ad, "Whisperer")
  eq(w.invites, {})
  eq(R():Count(), 0)
end

test("the own english advert of another seller is ignored", function() foreignAdvert(false) end)
test("the own german advert of another seller is ignored", function() foreignAdvert(true) end)

test("foreign german adverts are junk", function()
  local w = Wow.boot()
  channel(w, "VK Wasser // Flüstere 'inv'", "A")
  channel(w, "Portal nach Orgrimmar, flüstert mich an für inv", "B")
  channel(w, "mage port org, flüster inv", "C")
  eq(w.invites, {})
end)

test("german buy requests still match", function()
  local w = Wow.boot()
  local msgs = { "suche port nach org", "brauche Portal Orgrimmar bitte", "Suche Wasser", "brauche einen Magier für org pls" }
  for i, msg in ipairs(msgs) do channel(w, msg, "P" .. i) end
  eq(w.invites, { "P1", "P2", "P3", "P4" })
end)

test("weak words inside a sentence do not change a learned destination", function()
  local w = Wow.boot({ faction = "Alliance", known = { 10059, 11416 } })
  whisper(w, "inv sw")
  for _, msg in ipairs({ "ok if you can", "ei where are you" }) do
    whisper(w, msg)
    eq(B():Label("Buyer"), "Sturmwind", msg)
  end
  whisper(w, "ironforge if you can")
  eq(B():Label("Buyer"), "Eisenschmiede")

  w = Wow.boot()
  whisper(w, "inv uc")
  whisper(w, "og nice")
  eq(B():Label("Buyer"), "Unterstadt")
end)

test("a weak word alone is learned", function()
  local w = Wow.boot()
  whisper(w, "inv uc")
  whisper(w, "OG!")
  eq(B():Label("Buyer"), "Orgrimmar")
end)

test("whispered thanks and refusals never invite", function()
  local w = Wow.boot()
  local msgs = {
    "thanks for the inv", "ty for invite", "thx for the invite to org", "thank you for inviting me",
    "dont invite me", "don't invite me", "do not invite", "no inv pls", "no invite", "stop inviting me",
    "no need to invite", "danke für die einladung nach org", "danke fürs inv", "thx für den invite",
    "kein inv", "keine einladung nach org", "bitte nicht inviten", "nicht einladen, org",
  }
  for i, msg in ipairs(msgs) do
    whisper(w, msg, "P" .. i)
    eq(w.invites, {}, msg)
  end
  eq(#w.sent, 0)
end)

test("polite and unrelated wording still invites", function()
  local w = Wow.boot()
  w:db().settings.autoRaid = true
  local msgs = { "inv pls, thanks", "ty, inv", "danke, inv bitte", "no problem, inv me", "waiting for inv", "looking for invite" }
  for i, msg in ipairs(msgs) do
    whisper(w, msg, "P" .. i)
    eq(#w.invites, i, msg)
  end
end)

test("a repeated inv keeps the destination and does not ask again", function()
  local w = Wow.boot()
  whisper(w, "inv org")
  w:advance(61)
  whisper(w, "inv")
  eq(#w.invites, 2)
  eq(B():Label("Buyer"), "Orgrimmar")
  eq(w.sent[2], { GREETING, "WHISPER", nil, "Buyer" })
  has(lineWith(w, "eingeladen"), "Buyer -> Orgrimmar eingeladen")
end)

test("a request invite keeps a known destination", function()
  local w = Wow.boot()
  whisper(w, "inv")
  whisper(w, "org")
  eq(MageMoneyMaker.Inviter:InviteRequest("Buyer"), "invited")
  eq(B():Label("Buyer"), "Orgrimmar")
  eq(w.sent[2], { GREETING, "WHISPER", nil, "Buyer" })
end)

test("a known but switched off destination is neither asked nor offered", function()
  local w = Wow.boot()
  whisper(w, "inv org")
  w:db().settings.dest.ORG = false
  w:advance(61)
  whisper(w, "inv")
  eq(#w.invites, 2)
  eq(B():Label("Buyer"), "Orgrimmar")
  eq(#w.sent, 1)
end)

test("a port request needs a separate buy word or stands alone", function()
  Wow.boot()
  for _, msg in ipairs({ "port pls", "wtb portal", "need a port", "Portal?", "can i buy a port", "prt", "ports!" }) do
    eq(M():PortRequest(norm(msg)), true, msg)
  end
  for _, msg in ipairs({ "thanks for the port", "nice portal", "portal portal", "need a mage", "pls", "" }) do
    eq(M():PortRequest(norm(msg)), nil, msg)
  end
end)

test("a whispered port request without a city invites and asks for the city", function()
  local w = Wow.boot()
  w:db().settings.autoRaid = true
  for i, msg in ipairs({ "port pls", "wtb portal", "need a port", "portal?", "can i buy a port" }) do
    whisper(w, msg, "P" .. i)
    eq(#w.invites, i, msg)
    eq(w.sent[i], { ASK, "WHISPER", nil, "P" .. i }, msg)
    eq(B():Label("P" .. i), "?", msg)
  end
end)

test("port words without a request do not invite", function()
  local w = Wow.boot()
  for i, msg in ipairs({ "thanks for the port", "nice portal", "port to sw pls", "need a mage for ubrs" }) do
    whisper(w, msg, "P" .. i)
    eq(w.invites, {}, msg)
  end
  eq(#w.sent, 0)
end)

test("naming the city after a whispered request greets once with the price", function()
  local w = Wow.boot()
  whisper(w, "port pls")
  w:advance(5)
  whisper(w, "org")
  eq(#w.invites, 1)
  eq(w.sent, { { ASK, "WHISPER", nil, "Buyer" }, greeting("Orgrimmar") })
  eq(linesWith(w, "eingeladen"), 1)
  eq(B():Label("Buyer"), "Orgrimmar")
  w:advance(5)
  whisper(w, "org pls")
  whisper(w, "uc")
  eq(#w.sent, 2)
  eq(B():Label("Buyer"), "Unterstadt")
end)

test("an answer to an open invite ends the whisper even without cooldown", function()
  local w = Wow.boot()
  w:slash("cd 0")
  whisper(w, "inv")
  whisper(w, "org")
  eq(#w.invites, 1)
  eq(w.sent, { { ASK, "WHISPER", nil, "Buyer" }, greeting("Orgrimmar") })
  eq(linesWith(w, "eingeladen"), 1)
end)

test("a joined buyer is greeted when naming the city later", function()
  local w = Wow.boot()
  whisper(w, "inv")
  w:join("Buyer")
  w:advance(120)
  w:chat("CHAT_MSG_PARTY", "uc pls", "Buyer")
  eq(w.sent[2], greeting("Undercity"))
  w:chat("CHAT_MSG_RAID", "org", "Buyer")
  eq(#w.sent, 2)
  eq(B():Label("Buyer"), "Orgrimmar")

  w = Wow.boot()
  whisper(w, "inv")
  w:join("Buyer")
  w:advance(120)
  whisper(w, "org")
  eq(#w.invites, 1)
  eq(w.sent[2], greeting("Orgrimmar"))
end)

test("an answer to an expired invite invites and greets once", function()
  local w = Wow.boot()
  whisper(w, "inv")
  w:advance(61)
  whisper(w, "org")
  eq(w.invites, { "Buyer", "Buyer" })
  eq(w.sent, { { ASK, "WHISPER", nil, "Buyer" }, greeting("Orgrimmar") })
  eq(linesWith(w, "eingeladen"), 2)
end)

test("an answer is not greeted without the option or for an inactive destination", function()
  local w = Wow.boot()
  w:db().settings.whisperPrice = false
  whisper(w, "inv"); whisper(w, "org")
  eq(#w.sent, 0)
  eq(B():Label("Buyer"), "Orgrimmar")

  w = Wow.boot()
  w:db().settings.dest.ORG = false
  whisper(w, "inv"); whisper(w, "org")
  eq(#w.sent, 1)
  eq(B():Label("Buyer"), "Orgrimmar")
end)

test("learning never replaces a known city by water", function()
  local w = Wow.boot()
  whisper(w, "inv org")
  w:advance(5)
  whisper(w, "can i also get water")
  eq(B():Label("Buyer"), "Orgrimmar")
  w:join("Buyer")
  w:chat("CHAT_MSG_PARTY", "water too pls", "Buyer")
  eq(B():Label("Buyer"), "Orgrimmar")
  eq(#w.sent, 1)
end)

test("water is learned when nothing was known", function()
  local w = Wow.boot()
  whisper(w, "inv")
  whisper(w, "water pls")
  eq(B():Label("Buyer"), "Wasser")
  eq(w.sent[2][1], "Hi Buyer! Water: 20s per stack. Please open trade once you're in the group.")
end)

test("whispered thanks for a port or water never invite", function()
  local w = Wow.boot()
  for i, msg in ipairs({ "thanks for the port to org", "ty for the water", "danke für das portal" }) do
    whisper(w, msg, "P" .. i)
    eq(w.invites, {}, msg)
  end
  eq(#w.sent, 0)
  whisper(w, "thanks, another port to uc pls", "Next")
  eq(w.invites, { "Next" })
end)

test("thanks of an invited buyer are neither learned nor greeted", function()
  local w = Wow.boot()
  whisper(w, "inv")
  whisper(w, "thanks for the port to org")
  w:join("Buyer")
  w:chat("CHAT_MSG_PARTY", "thx for the portal to uc", "Buyer")
  eq(B():Label("Buyer"), "?")
  eq(#w.sent, 1)
end)

test("please, bitte and kaufe are buy words", function()
  local w = Wow.boot()
  channel(w, "org please", "A")
  channel(w, "Unterstadt bitte", "B")
  channel(w, "kaufe wasser", "C")
  whisper(w, "portal bitte", "D")
  channel(w, "verkaufe wasser", "E")
  eq(w.invites, { "A", "B", "C", "D" })
  ok(M():Request(norm("please, a port")))
end)

test("soft junk does not stop a clear buyer", function()
  local w = Wow.boot()
  channel(w, "WTB port to org pst", "A")
  channel(w, "LF port UC, w me", "B")
  channel(w, "suche port nach org, flüstert mich an", "C")
  eq(w.invites, { "A", "B", "C" })
end)

test("soft junk still stops offers without a strong buy word", function()
  local w = Wow.boot()
  channel(w, "ports to org, pst", "A")
  channel(w, "ports to uc, whisper me", "B")
  channel(w, "WTS ports to org pst", "C")
  whisper(w, "ports to uc, whisper me", "D")
  eq(w.invites, {})
  eq(R():Count(), 0)
end)

test("work offers are junk even with a buy word", function()
  local w = Wow.boot()
  channel(w, "LFW port to org", "A")
  channel(w, "lf work, port to org", "B")
  channel(w, "mage for hire, port org", "C")
  eq(w.invites, {})
end)

test("added junk words are hard", function()
  local w = Wow.boot()
  w:slash("junk dm me")
  channel(w, "wtb port org, dm me", "A")
  eq(w.invites, {})
end)

test("mage requests must be short and not for something else", function()
  Wow.boot()
  for _, msg in ipairs({ "any mage?", "need a mage pls", "LF mage", "lf port for my alt" }) do
    eq(M():Request(norm(msg)), true, msg)
  end
  for _, msg in ipairs({ "LF mage for strat", "brauche mage für dm",
    "mage", "any mage here who can help me" }) do
    eq(M():Request(norm(msg)), nil, msg)
  end
end)

test("only clear requests are listed", function()
  local w = Wow.boot()
  channel(w, "LF mage for strat", "A")
  channel(w, "where is the mage trainer, anyone?", "B")
  channel(w, "any mage?", "C")
  channel(w, "need a mage pls", "D")
  local names = {}
  for i, e in ipairs(R():List()) do names[i] = e.name end
  eq(names, { "D", "C" })
end)

test("requests of players who joined are dropped at once", function()
  local w = Wow.boot()
  local button = w:byText("Anfragen 0", w:frame("MageMoneyMakerBar"))
  channel(w, "lf mage", "Ann")
  channel(w, "lf mage", "Bob")
  eq(w:textsOf(button), { "Anfragen 2" })
  w:join("Ann")
  eq(w:textsOf(button), { "Anfragen 1" })
  eq(R():List()[1].name, "Bob")
end)

local function rowOf(name)
  for _, row in ipairs(R():List()) do
    if row.name == name then return { row.name, row.dest and row.dest.key } end
  end
end

test("recognized buyers who cannot be invited wait on the request list", function()
  local cases = {
    { why = "kein Leiter", members = 1, leader = false },
    { why = "Gruppe voll", members = 4 },
    { why = "Schlachtzug voll", members = 39, raid = true },
  }
  for _, case in ipairs(cases) do
    local w = Wow.boot({ members = others(case.members) })
    w.state.group.leader = case.leader ~= false
    w.state.group.raid = case.raid or false
    w:slash("debug")
    whisper(w, "org", "Ann")
    eq(#w.invites, 0, case.why)
    has(lineWith(w, "nicht eingeladen"), "nicht eingeladen (" .. case.why .. "): Ann", case.why)
    eq(rowOf("Ann"), { "Ann", "ORG" }, case.why)
    whisper(w, "org", "Member1")
    eq(R():Count(), 1, case.why)
  end
end)

test("a listed buyer is invited with the stored destination", function()
  local w = Wow.boot({ members = others(4) })
  channel(w, "wtb port org", "Ann")
  whisper(w, "inv", "Bob")
  channel(w, "wtb port uc", "Cid")
  eq({ rowOf("Ann"), rowOf("Bob"), rowOf("Cid") }, { { "Ann", "ORG" }, { "Bob" }, { "Cid", "UC" } })
  w:db().settings.dest.UC = false
  w:leave("Member1"); w:leave("Member2"); w:leave("Member3")
  for _, name in ipairs({ "Ann", "Bob", "Cid" }) do
    eq(MageMoneyMaker.Inviter:InviteRequest(name), "invited", name)
  end
  eq(w.invites, { "Ann", "Bob", "Cid" })
  eq(w.sent, {
    { "Hi Ann! Portal to Orgrimmar: 1g. Please open trade once you're in the group.", "WHISPER", nil, "Ann" },
    { ASK, "WHISPER", nil, "Bob" },
    { ASK, "WHISPER", nil, "Cid" },
  })
  eq({ B():Label("Ann"), B():Label("Bob"), B():Label("Cid") }, { "Orgrimmar", "?", "?" })
end)

test("at most ten automatic invites a minute, the rest is listed", function()
  local w = Wow.boot()
  w:db().settings.autoRaid = true
  eq(MageMoneyMaker.Inviter.MAX_PER_MINUTE, 10)
  w:slash("debug")
  for i = 1, 11 do whisper(w, "org", "P" .. i) end
  eq(#w.invites, 10)
  eq(rowOf("P11"), { "P11", "ORG" })
  has(lineWith(w, "nicht eingeladen"), "P11")
  w:advance(30)
  eq(MageMoneyMaker.Inviter:InviteRequest("P11"), "invited")
  w:advance(30)
  for i = 12, 21 do whisper(w, "org", "P" .. i) end
  eq(#w.invites, 21)
  whisper(w, "org", "P22")
  eq(#w.invites, 21)
  eq(rowOf("P22"), { "P22", "ORG" })
end)

test("a full party becomes a raid first and nobody is invited in that frame", function()
  local w = Wow.boot({ members = others(4) })
  w:db().settings.autoRaid = true
  w:slash("debug")
  whisper(w, "org", "Ann")
  eq(w.raidConversions, 1)
  has(lineWith(w, "nicht eingeladen"), "nicht eingeladen (Gruppe wird Schlachtzug): Ann")
  eq(rowOf("Ann"), { "Ann", "ORG" })
  whisper(w, "org", "Bob")
  eq(#w.invites, 0)
  eq(MageMoneyMaker.Inviter:InviteRequest("Ann"), "Gruppe wird Schlachtzug")
  eq(w.raidConversions, 1)
  w:advance(0.1)
  eq(MageMoneyMaker.Inviter:InviteRequest("Ann"), "invited")
  whisper(w, "org", "Cid")
  eq(w.invites, { "Ann", "Cid" })
end)

test("the click converts a full party too and asks for a second click", function()
  local w = Wow.boot({ members = others(4) })
  w:db().settings.autoRaid = true
  channel(w, "lf mage", "Ann")
  eq(MageMoneyMaker.Inviter:InviteRequest("Ann"), "Gruppe wird Schlachtzug")
  eq(w.raidConversions, 1)
  eq(lineWith(w, "Ann nicht eingeladen"),
    "|cff66ccffMoneyMaker|r: Ann nicht eingeladen (Gruppe wird Schlachtzug): bitte noch einmal klicken.")
  eq(R():Count(), 1)
  w:advance(1)
  eq(MageMoneyMaker.Inviter:InviteRequest("Ann"), "invited")
  eq(w.invites, { "Ann" })
end)

local INVITES_OFF = "Der Client blockiert automatische Einladungen. Käufer stehen ab jetzt unter Anfragen: ein Klick lädt sie ein."
local WHISPERS_OFF = "Der Client blockiert automatisches Flüstern. Begrüßung und Abschied entfallen."

-- the request list button runs inside a hardware event
local function clickInvite(w, name)
  w.state.hardware = true
  local result = MageMoneyMaker.Inviter:InviteRequest(name)
  w.state.hardware = false
  return result
end

test("a refused invite moves the buyer and all later buyers to the request list", function()
  local w = Wow.boot()
  w:refuse("InviteUnit")
  whisper(w, "org", "Ann")
  eq(w.invites, {})
  eq(rowOf("Ann"), { "Ann", "ORG" })
  eq(#w.sent, 0)
  eq(linesWith(w, " eingeladen"), 0)
  eq(B():Label("Ann"), nil)
  whisper(w, "inv", "Bob")
  channel(w, "wtb port uc", "Cid")
  eq({ rowOf("Bob"), rowOf("Cid") }, { { "Bob" }, { "Cid", "UC" } })
  eq(linesWith(w, INVITES_OFF), 1)
  -- the refused buyer has no cooldown mark, so a new wish replaces the request at once
  whisper(w, "uc pls", "Ann")
  eq(rowOf("Ann"), { "Ann", "UC" })
  eq(clickInvite(w, "Ann"), "invited")
  eq(w.invites, { "Ann" })
  eq(w.sent, { { "Hi Ann! Portal to Undercity: 1g. Please open trade once you're in the group.", "WHISPER", nil, "Ann" } })
  eq(B():Label("Ann"), "Unterstadt")
end)

test("a refusal that arrives later still moves the buyer to the request list", function()
  local w = Wow.boot()
  w:refuse("InviteUnit", true)
  whisper(w, "inv", "Ann")
  eq(w.sent, { { ASK, "WHISPER", nil, "Ann" } })
  w:flush()
  eq(rowOf("Ann"), { "Ann" })
  eq(B():Label("Ann"), nil)
  eq(linesWith(w, INVITES_OFF), 1)
  whisper(w, "org", "Ann")
  eq(rowOf("Ann"), { "Ann", "ORG" })
  eq(#w.sent, 1)
  eq(w.invites, {})
end)

test("only refusals of this addon count, forbidden ones too", function()
  local w = Wow.boot()
  w:fire("ADDON_ACTION_BLOCKED", "OtherAddon", "C_PartyInfo.InviteUnit()")
  whisper(w, "org", "Ann")
  eq(w.invites, { "Ann" })

  w = Wow.boot()
  w:fire("ADDON_ACTION_FORBIDDEN", "MageMoneyMaker", "InviteUnit()")
  whisper(w, "org", "Bob")
  eq(w.invites, {})
  eq(rowOf("Bob"), { "Bob", "ORG" })
  eq(linesWith(w, INVITES_OFF), 1)
end)

test("a refused whisper stops automatic whispers, clicks still whisper", function()
  local w = Wow.boot()
  w:refuse("SendChatMessage")
  whisper(w, "org", "Ann")
  whisper(w, "inv", "Bob")
  eq(w.invites, { "Ann", "Bob" })
  w.state.trade.name = "Ann"
  w:fire("TRADE_SHOW")
  w.state.trade.money = 10000
  w:fire("TRADE_MONEY_CHANGED")
  w:fire("UI_INFO_MESSAGE", 1, ERR_TRADE_COMPLETE)
  eq(#w.sent, 0)
  eq(linesWith(w, WHISPERS_OFF), 1)
  channel(w, "lf mage", "Cid")
  eq(clickInvite(w, "Cid"), "invited")
  eq(w.sent, { { ASK, "WHISPER", nil, "Cid" } })
  eq(linesWith(w, WHISPERS_OFF), 1)
end)

test("other refused functions are reported once each", function()
  local w = Wow.boot({ members = others(4) })
  w:db().settings.autoRaid = true
  w:refuse("ConvertToRaid")
  whisper(w, "org", "Ann")
  whisper(w, "org", "Bob")
  w:advance(1)
  whisper(w, "org", "Cid")
  eq(w.invites, {})
  eq(w.raidConversions, 0)
  eq(R():Count(), 3)
  eq(linesWith(w, "Der Client hat C_PartyInfo.ConvertToRaid() abgelehnt."), 1)
  w:fire("ADDON_ACTION_BLOCKED", "MageMoneyMaker", "UNKNOWN()")
  w:fire("ADDON_ACTION_FORBIDDEN", "MageMoneyMaker", "UNKNOWN()")
  eq(linesWith(w, "Der Client hat UNKNOWN() abgelehnt."), 1)
  w:fire("ADDON_ACTION_BLOCKED", "MageMoneyMaker", "C_PartyInfo.UninviteUnit()")
  eq(linesWith(w, INVITES_OFF), 0)
  eq(linesWith(w, "Der Client hat C_PartyInfo.UninviteUnit() abgelehnt."), 1)
end)

test("the default greeting of another seller never invites", function()
  for _, german in ipairs({ false, true }) do
    for _, wish in ipairs({ "org", "water" }) do
      local w = Wow.boot()
      w:db().settings.german = german
      whisper(w, wish, "Other")
      local text = w.sent[1][1]
      has(text, "Please open trade once you're in the group.")
      w = Wow.boot()
      whisper(w, text, "Seller")
      channel(w, text, "Shouter")
      eq(w.invites, {}, text)
      eq(R():Count(), 0, text)
    end
  end
end)
