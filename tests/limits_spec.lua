local function whisper(w, msg, sender) w:chat("CHAT_MSG_WHISPER", msg, sender or "Buyer") end
local function channel(w, msg, sender) w:chat("CHAT_MSG_CHANNEL", msg, sender or "Buyer") end
local function system(w, msg) w:fire("CHAT_MSG_SYSTEM", msg) end
local function M() return MageMoneyMaker end
local function linesWith(w, needle)
  local n = 0
  for _, line in ipairs(w.printed) do
    if line:find(needle, 1, true) then n = n + 1 end
  end
  return n
end
local function declines(w, name) system(w, name .. " declines your group invitation.") end
local function grouped(w, name) system(w, name .. " is already in a group.") end
local function unknown(w, name) system(w, "Cannot find player '" .. name .. "'.") end

test("a buyer who declined is only listed for ten minutes", function()
  local w = Wow.boot()
  whisper(w, "wtb port org")
  declines(w, "Buyer")
  local sent = #w.sent
  eq(M().Requests:Count(), 0)
  whisper(w, "inv org")
  eq(M().Requests:Dest("Buyer").key, "ORG")
  w:advance(599)
  channel(w, "wtb port org")
  eq(w.invites, { "Buyer" })
  eq(#w.sent, sent)
  eq(M().Requests:Count(), 1)
  w:advance(1)
  channel(w, "wtb port org")
  eq(w.invites, { "Buyer", "Buyer" })
end)

test("a click still invites a buyer who declined", function()
  local w = Wow.boot()
  whisper(w, "wtb port org")
  declines(w, "Buyer")
  whisper(w, "inv")
  eq(M().Inviter:InviteRequest("Buyer"), "invited")
  eq(w.invites, { "Buyer", "Buyer" })
end)

test("the purge keeps a fresh decline", function()
  local w = Wow.boot()
  whisper(w, "wtb port org")
  declines(w, "Buyer")
  w:advance(300)
  M().Inviter:Purge()
  whisper(w, "wtb port org")
  eq(w.invites, { "Buyer" })
end)

test("a grouped buyer may bypass the cooldown once with an invite whisper", function()
  local w = Wow.boot()
  whisper(w, "wtb port org")
  grouped(w, "Buyer")
  whisper(w, "wtb port org")
  channel(w, "inv")
  whisper(w, "no inv pls")
  eq(w.invites, { "Buyer" })
  whisper(w, "inv")
  eq(w.invites, { "Buyer", "Buyer" })
  whisper(w, "no")
  w:advance(1)
  whisper(w, "inv org")
  eq(#w.invites, 2)
end)

test("a declined buyer gets no bypass", function()
  local w = Wow.boot()
  whisper(w, "wtb port org")
  declines(w, "Buyer")
  whisper(w, "inv")
  eq(w.invites, { "Buyer" })
end)

test("an unknown name frees the buyer and lists the wish", function()
  local w = Wow.boot()
  whisper(w, "wtb port org")
  unknown(w, "Buyer")
  eq(M().Buyers:Has("Buyer"), false)
  eq(M().Requests:Dest("Buyer").key, "ORG")
  eq(linesWith(w, "Buyer konnte nicht eingeladen werden - steht unter Anfragen."), 1)
  eq(linesWith(w, "Anfrage:"), 0)
  whisper(w, "wtb port org")
  eq(w.invites, { "Buyer", "Buyer" })
end)

test("at most two automatic invites per player in ten minutes", function()
  local w = Wow.boot()
  w:db().settings.debug = true
  whisper(w, "wtb port org")
  w:advance(61)
  whisper(w, "wtb port org")
  w:advance(61)
  whisper(w, "wtb port org")
  eq(#w.invites, 2)
  eq(M().Requests:Dest("Buyer").key, "ORG")
  eq(linesWith(w, "nicht eingeladen (Limit 2 in 10 Minuten): Buyer"), 1)
  whisper(w, "wtb port org", "Other")
  eq(#w.invites, 3)
  w:advance(478)
  M().Inviter:Purge()
  whisper(w, "wtb port org")
  eq(#w.invites, 4)
  w:advance(60)
  whisper(w, "wtb port org")
  eq(#w.invites, 4, "the second invite is still inside the window")
  w:advance(1)
  whisper(w, "inv")
  eq(#w.invites, 5)
end)

test("clicks are neither limited nor counted per player", function()
  local w = Wow.boot()
  for _ = 1, 3 do eq(M().Inviter:InviteRequest("Buyer"), "invited") end
  w:advance(61)
  whisper(w, "wtb port org")
  w:advance(61)
  whisper(w, "wtb port org")
  eq(#w.invites, 5)
  eq(M().Inviter:InviteRequest("Buyer"), "invited")
end)

test("the player limit ignores the spelling of the name", function()
  local w = Wow.boot()
  whisper(w, "wtb port org", "Jan Smith")
  w:advance(61)
  whisper(w, "wtb port org", "Jan-Smith")
  w:advance(61)
  whisper(w, "wtb port org", "Jan Smith")
  eq(#w.invites, 2)
end)

local function ask(w, ...)
  for _, name in ipairs({ ... }) do whisper(w, "wtb port org", name) end
end

local function clickInvite(w, name) return M().Inviter:InviteRequest(name) end

test("four open invites fill an empty party for automatic invites", function()
  local w = Wow.boot()
  w:db().settings.debug = true
  ask(w, "One", "Two", "Three", "Four", "Five")
  eq(#w.invites, 4)
  eq(linesWith(w, "nicht eingeladen (4 Einladungen offen): Five"), 1)
  eq(M().Requests:Dest("Five").key, "ORG")
  eq(clickInvite(w, "Five"), "invited")
  w:advance(60)
  ask(w, "Six")
  eq(#w.invites, 6)
end)

test("with auto raid an empty party is not limited by open invites", function()
  local w = Wow.boot()
  w:db().settings.autoRaid = true
  ask(w, "One", "Two", "Three", "Four", "Five")
  eq(#w.invites, 5)
  eq(w.raidConversions, 0)
end)

test("a party filled by open invites says so but does not block a click", function()
  local w = Wow.boot({ members = { "A", "B" } })
  w:db().settings.debug = true
  ask(w, "One", "Two", "Three")
  eq(w.invites, { "One", "Two" })
  eq(linesWith(w, "nicht eingeladen (Gruppe voll, 2 Einladungen offen): Three"), 1)
  eq(clickInvite(w, "Three"), "invited")
  eq(#w.invites, 3)
end)

test("one open invite is named in the singular", function()
  local w = Wow.boot({ members = { "A", "B", "C" } })
  w:db().settings.debug = true
  ask(w, "One", "Two")
  eq(linesWith(w, "nicht eingeladen (Gruppe voll, 1 Einladung offen): Two"), 1)
end)

test("a click is refused only by the real group size", function()
  local w = Wow.boot({ members = { "A", "B", "C", "D" } })
  eq(clickInvite(w, "One"), "Gruppe voll")
  local members = {}
  for i = 1, 38 do members[i] = "Member" .. i end
  w = Wow.boot({ members = members })
  w.state.group.raid = true
  w:db().settings.debug = true
  ask(w, "One", "Two")
  eq(linesWith(w, "nicht eingeladen (Schlachtzug voll, 1 Einladung offen): Two"), 1)
  eq(clickInvite(w, "Two"), "invited")
end)

local function paidTrade(w)
  w.state.trade = { money = 10000, name = "Alice" }
  w:fire("TRADE_SHOW")
  w:fire("TRADE_MONEY_CHANGED")
  w:fire("UI_INFO_MESSAGE", 1, ERR_TRADE_COMPLETE)
end

test("another class books no trade and sends no farewell", function()
  local w = Wow.boot({ class = "WARRIOR" })
  paidTrade(w)
  eq(w:db().stats.total.income, 0)
  eq(w:db().stats.total.trades, 0)
  eq(#w.sent, 0)
end)

test("another class hears no join sound", function()
  local w = Wow.boot({ class = "WARRIOR" })
  w:join("Friend")
  eq(#w.sounds, 0)
  w = Wow.boot()
  w:join("Friend")
  eq(#w.sounds, 1)
end)

test("on another class mmm on is stored but reported as inactive", function()
  local w = Wow.boot({ class = "WARRIOR" })
  w:slash("off")
  eq(w:db().settings.enabled, false)
  w:slash("on")
  eq(w:db().settings.enabled, true)
  eq(linesWith(w, "Kein Magier: Einstellung gespeichert, Scanner bleibt auf diesem Charakter inaktiv."), 1)
end)

test("check names another class as the scanner state", function()
  local w = Wow.boot({ class = "WARRIOR" })
  w:slash("check")
  eq(linesWith(w, "Scanner: Kein Magier (inaktiv)"), 1)
end)

test("another class posts no advert", function()
  local w = Wow.boot({ class = "WARRIOR" })
  w.state.hardware = true
  M().Messages:PostAd()
  w.state.hardware = false
  eq(#w.sent, 0)
  eq(#w.blocked, 0)
  eq(linesWith(w, "Kein Magier: Werbung wird nicht gepostet."), 1)
end)

local function openTrade(w, money, given)
  w.state.trade = { money = money, given = given, name = "Alice" }
  w:fire("TRADE_SHOW")
  w:fire("TRADE_MONEY_CHANGED")
end

local function amounts(w, money, given)
  w.state.trade.money, w.state.trade.given = money, given
  w:fire("TRADE_MONEY_CHANGED")
end

local function completeTrade(w) w:fire("UI_INFO_MESSAGE", 1, ERR_TRADE_COMPLETE) end

test("a different amount after an unaccept replaces the latch", function()
  local w = Wow.boot()
  openTrade(w, 10000)
  w:fire("TRADE_ACCEPT_UPDATE", 1, 1)
  w:fire("TRADE_ACCEPT_UPDATE", 0, 0)
  amounts(w, 4000)
  completeTrade(w)
  eq(w:db().stats.total.income, 4000)
end)

test("the new amount counts when it is seen before the unaccept", function()
  local w = Wow.boot()
  openTrade(w, 10000)
  w:fire("TRADE_ACCEPT_UPDATE", 1, 1)
  amounts(w, 4000)
  w:fire("TRADE_ACCEPT_UPDATE", 0, 0)
  completeTrade(w)
  eq(w:db().stats.total.income, 4000)
end)

test("a changed amount without an unaccept keeps the latch", function()
  local w = Wow.boot()
  openTrade(w, 10000)
  w:fire("TRADE_ACCEPT_UPDATE", 1, 1)
  amounts(w, 4000)
  completeTrade(w)
  eq(w:db().stats.total.income, 10000)
end)

test("fields cleared one by one around the completion keep the latch", function()
  for _, order in ipairs({ { { 0, 3000 }, { 0, 0 } }, { { 10000, 0 }, { 0, 0 } } }) do
    local w = Wow.boot()
    openTrade(w, 10000, 3000)
    w:fire("TRADE_ACCEPT_UPDATE", 1, 1)
    w:fire("TRADE_ACCEPT_UPDATE", 0, 0)
    for _, step in ipairs(order) do amounts(w, step[1], step[2]) end
    completeTrade(w)
    eq(w:db().stats.total.income, 7000)
  end
end)

test("a new double accept needs a new unaccept before the latch drops", function()
  local w = Wow.boot()
  openTrade(w, 10000)
  w:fire("TRADE_ACCEPT_UPDATE", 1, 1)
  w:fire("TRADE_ACCEPT_UPDATE", 0, 0)
  w:fire("TRADE_ACCEPT_UPDATE", 1, 1)
  amounts(w, 4000)
  completeTrade(w)
  eq(w:db().stats.total.income, 10000)
end)

local function destination(key)
  for _, d in ipairs(M().Destinations.list) do
    if d.key == key then return d end
  end
end

local function listed()
  local t = {}
  for i, e in ipairs(M().Requests:List()) do t[i] = e.name end
  return t
end

test("a new unclear request never pushes out a recognized one", function()
  local w = Wow.boot()
  local R, org = M().Requests, destination("ORG")
  for i = 1, 5 do R:Add("P" .. i, "x", org) end
  w:advance(5)
  local before = linesWith(w, "Anfrage:")
  eq(R:Add("Unclear", "x"), false)
  eq(listed(), { "P5", "P4", "P3", "P2", "P1" })
  eq(linesWith(w, "Anfrage:"), before)
  eq(R:Add("P6", "x", org), true)
  eq(listed(), { "P6", "P5", "P4", "P3", "P2" })
end)

test("the oldest unclear request is pushed out first", function()
  Wow.boot()
  local R, org = M().Requests, destination("ORG")
  R:Add("A", "x", org)
  R:Add("B", "x")
  R:Add("C", "x", org)
  R:Add("D", "x")
  R:Add("E", "x", org)
  R:Add("F", "x")
  eq(listed(), { "F", "E", "D", "C", "A" })
  R:Add("G", "x", org)
  eq(listed(), { "G", "F", "E", "C", "A" })
end)

test("an unclear repeat keeps the recognized destination", function()
  Wow.boot()
  local R = M().Requests
  R:Add("A", "x", destination("ORG"))
  R:Add("A", "lf mage")
  eq(R:Dest("A").key, "ORG")
end)

test("a failed buyer who does not fit on the list is not said to be listed", function()
  local w = Wow.boot()
  whisper(w, "inv")
  local org = destination("ORG")
  for i = 1, 5 do M().Requests:Add("P" .. i, "x", org) end
  grouped(w, "Buyer")
  eq(linesWith(w, "steht unter Anfragen"), 0)
  eq(linesWith(w, "Buyer ist schon in einer Gruppe."), 1)
end)

test("request lines are printed at most once in five seconds", function()
  local w = Wow.boot()
  local R = M().Requests
  R:Add("A", "x")
  R:Add("B", "x")
  w:advance(4)
  R:Add("C", "x")
  eq(linesWith(w, "Anfrage:"), 1)
  w:advance(1)
  R:Add("D", "x")
  eq(linesWith(w, "Anfrage:"), 2)
  eq(linesWith(w, "Anfrage: D -> ?"), 1)
end)
