local function M() return MageMoneyMaker end
local function whisper(w, msg, sender) w:chat("CHAT_MSG_WHISPER", msg, sender or "Buyer") end
local function linesWith(w, needle)
  local n = 0
  for _, line in ipairs(w.printed) do
    if line:find(needle, 1, true) then n = n + 1 end
  end
  return n
end
local function broken() error("view") end

test("a failing view is reported and does not stop the invite or the roster handling", function()
  local w = Wow.boot()
  M().Events.onChange = broken
  M().Stats.onChange = broken
  M().Buyers.onChange = broken
  M().Requests.onChange = broken
  whisper(w, "wtb port org")
  eq(w.invites, { "Buyer" })
  M().Requests:Add("Other", "x")
  M().Stats:Add("portals", 1)
  whisper(w, "inv", "Third")
  whisper(w, "org", "Third")
  w:join("Buyer")
  ok(#w.errors >= 3, "errors reach the error handler")
end)

test("without an error handler a view error is swallowed", function()
  local w = Wow.boot({ without = { "geterrorhandler" } })
  M().Events.onChange = broken
  w:fire("GROUP_ROSTER_UPDATE")
end)

test("a failing view does not make the ticker refresh forever", function()
  local w = Wow.boot()
  local calls = 0
  M().Events.onChange = function() calls = calls + 1 error("view") end
  M().Requests:Add("Other", "x")
  w:advance(20)
  eq(calls, 1)
end)

test("a failing merchant start does not stop the rest of the login", function()
  local w = Wow.boot({ login = false })
  M().Merchant.Start = function() error("merchant") end
  local logins = 0
  M().Events.onLogin = function() logins = logins + 1 end
  w:fire("PLAYER_LOGIN")
  eq(logins, 1)
  eq(linesWith(w, "geladen"), 1)
  ok(M().Availability.known.ORG)
  whisper(w, "wtb port org")
  eq(w.invites, { "Buyer" })
end)

test("a failing login view does not stop the login", function()
  local w = Wow.boot({ login = false })
  M().Events.onLogin = broken
  w:fire("PLAYER_LOGIN")
  eq(linesWith(w, "geladen"), 1)
end)

test("an event the client does not know is skipped and named by check", function()
  local w = Wow.boot({ failEvents = { CHAT_MSG_YELL = true, BAG_UPDATE_DELAYED = true,
    UNIT_SPELLCAST_SUCCEEDED = true } })
  eq(M().Events.missing, { "BAG_UPDATE_DELAYED", "CHAT_MSG_YELL", "UNIT_SPELLCAST_SUCCEEDED" })
  whisper(w, "wtb port org")
  eq(w.invites, { "Buyer" })
  w:slash("check")
  eq(linesWith(w, "Ereignisse fehlen: BAG_UPDATE_DELAYED, CHAT_MSG_YELL, UNIT_SPELLCAST_SUCCEEDED"), 1)
end)

test("check says that every event is registered", function()
  local w = Wow.boot()
  eq(M().Events.missing, {})
  w:slash("check")
  eq(linesWith(w, "Ereignisse: alle registriert"), 1)
end)

test("a throwing join sound does not break the roster handling", function()
  local w = Wow.boot()
  PlaySound = function() error("sound") end
  whisper(w, "wtb port org")
  w:join("Buyer")
  eq(M().Buyers:Label("Buyer"), "Orgrimmar")
  w:leave("Buyer")
  eq(M().Buyers:Has("Buyer"), false)
end)

test("a throwing raid conversion counts as a full group and is not retried", function()
  local calls = 0
  local w = Wow.boot({ members = { "A", "B", "C", "D" } })
  w:db().settings.autoRaid = true
  C_PartyInfo.ConvertToRaid = function() calls = calls + 1 error("convert") end
  whisper(w, "wtb port org")
  whisper(w, "wtb port org", "Second")
  eq(calls, 1)
  eq(w.invites, {})
  eq(M().Requests:Count(), 2)
  -- a click is the mage's decision and may try again
  eq(M().Inviter:InviteRequest("Buyer"), "Gruppe voll")
  eq(calls, 2)
end)

test("a client without an invite function collects requests and says so once", function()
  local w = Wow.boot({ without = { "C_PartyInfo.InviteUnit" } })
  whisper(w, "wtb port org")
  whisper(w, "wtb port org", "Second")
  eq(M().Requests:Count(), 2)
  eq(linesWith(w, "Keine Einlade-Funktion"), 1)
  eq(M().Inviter:InviteRequest("Buyer"), "refused")
  eq(M().Requests:Count(), 2)
end)

test("a secret unit of a spellcast is not compared", function()
  local w = Wow.boot()
  local compared = false
  local secret = w:secret("player")
  local real = issecretvalue
  issecretvalue = function(v)
    if rawequal(v, secret) then compared = true end
    return real(v)
  end
  w:fire("UNIT_SPELLCAST_SUCCEEDED", secret, nil, 11417)
  ok(compared, "the unit is checked")
  eq(w:db().stats.total.portals, 0)
end)

test("on another class the scanner stays off without changing the saved setting", function()
  local w = Wow.boot({ class = "WARRIOR" })
  whisper(w, "wtb port org")
  eq(w.invites, {})
  eq(M().Requests:Count(), 0)
  eq(w:db().settings.enabled, true)
  eq(linesWith(w, "Kein Magier: Scanner bleibt aus."), 1)
end)

test("an unknown class behaves like a mage", function()
  for _, options in ipairs({ { class = false }, { without = { "UnitClass" } } }) do
    local w = Wow.boot(options)
    whisper(w, "wtb port org")
    eq(w.invites, { "Buyer" })
    eq(linesWith(w, "Kein Magier"), 0)
  end
end)

local function ask(w, ...)
  for _, name in ipairs({ ... }) do whisper(w, "wtb port org", name) end
end

test("open invites count against the party size", function()
  local w = Wow.boot({ members = { "A", "B" } })
  ask(w, "One", "Two", "Three")
  eq(w.invites, { "One", "Two" })
  eq(M().Buyers:PendingCount(), 2)
  eq(M().Requests:Count(), 1)
end)

test("joined and old invites no longer count as open", function()
  local w = Wow.boot({ members = { "A", "B" } })
  ask(w, "One", "Two")
  w:join("One")
  eq(M().Buyers:PendingCount(), 1)
  w:advance(60)
  eq(M().Buyers:PendingCount(), 0)
  ask(w, "Three")
  eq(w.invites, { "One", "Two", "Three" })
end)

test("a repeated invite does not count the buyer twice", function()
  local w = Wow.boot({ members = { "A", "B", "C" } })
  w:slash("cd 0")
  ask(w, "One", "One")
  eq(w.invites, { "One", "One" })
end)

test("open invites trigger the raid conversion and count in a raid", function()
  local w = Wow.boot({ members = { "A", "B", "C" } })
  w:db().settings.autoRaid = true
  ask(w, "One", "Two")
  eq(w.raidConversions, 1)
  local members = {}
  for i = 1, 38 do members[i] = "Member" .. i end
  w = Wow.boot({ members = members })
  w.state.group.raid = true
  ask(w, "One", "Two")
  eq(w.invites, { "One" })
end)

local function system(w, msg) w:fire("CHAT_MSG_SYSTEM", msg) end

test("a buyer who is already grouped moves to the request list and may ask again", function()
  local w = Wow.boot()
  ask(w, "Buyer")
  local sent = #w.sent
  system(w, "Buyer is already in a group.")
  eq(M().Buyers:Has("Buyer"), false)
  eq(M().Requests:Count(), 1)
  eq(M().Requests:Dest("Buyer").key, "ORG")
  eq(linesWith(w, "Buyer ist schon in einer Gruppe - steht unter Anfragen."), 1)
  eq(linesWith(w, "Anfrage:"), 0)
  eq(#w.sent, sent)
  ask(w, "Buyer")
  eq(w.invites, { "Buyer", "Buyer" })
end)

test("a declined or unknown buyer is only freed", function()
  for _, format in ipairs({ "%s declines your group invitation.", "Cannot find player '%s'." }) do
    local w = Wow.boot()
    w:db().settings.debug = true
    ask(w, "Buyer Smith")
    local sent = #w.sent
    system(w, string.format(format, "Buyer"))
    eq(M().Buyers:Has("Buyer Smith"), false, format)
    eq(M().Requests:Count(), 0)
    eq(#w.sent, sent)
    ok(linesWith(w, "[debug]") > 0)
    ask(w, "Buyer Smith")
    eq(#w.invites, 2, format)
  end
end)

test("invite failures of other players and joined buyers are ignored", function()
  local w = Wow.boot()
  ask(w, "Buyer")
  system(w, "Stranger declines your group invitation.")
  eq(M().Buyers:Has("Buyer"), true)
  w:join("Buyer")
  system(w, "Buyer is already in a group.")
  eq(M().Buyers:Has("Buyer"), true)
  eq(M().Requests:Count(), 0)
  system(w, w:secret("Buyer is already in a group."))
end)

test("a client without the failure texts still books trades", function()
  local w = Wow.boot({ without = { "ERR_ALREADY_IN_GROUP_S", "ERR_DECLINE_GROUP_S", "ERR_BAD_PLAYER_NAME_S" } })
  w.state.trade = { money = 100, name = "Alice" }
  w:fire("TRADE_SHOW")
  w:fire("TRADE_MONEY_CHANGED")
  system(w, ERR_TRADE_COMPLETE)
  eq(w:db().stats.total.income, 100)
end)

test("debug names messages ignored by cooldown or group membership", function()
  local w = Wow.boot()
  ask(w, "Buyer", "Buyer")
  eq(linesWith(w, "ignoriert (Cooldown)"), 0)
  w:db().settings.debug = true
  w:chat("CHAT_MSG_CHANNEL", "wtb port org", "Buyer")
  eq(linesWith(w, "ignoriert (Cooldown)"), 1)
  w = Wow.boot({ members = { "Buyer" } })
  w:db().settings.debug = true
  w:chat("CHAT_MSG_CHANNEL", "wtb port org", "Buyer")
  eq(linesWith(w, "ignoriert (schon in der Gruppe)"), 1)
end)

test("the purge keeps a buyer who is in the group", function()
  local w = Wow.boot()
  ask(w, "Buyer", "Gone")
  -- the roster event has not been seen
  w.state.group.members[1] = "Buyer"
  w:advance(900)
  eq(M().Buyers:Has("Buyer"), true)
  eq(M().Buyers:Has("Gone"), false)
end)

local function trade(w, name, surname)
  w.state.trade = { money = 10000, name = name, realm = surname }
  w:fire("TRADE_SHOW")
  w:fire("TRADE_MONEY_CHANGED")
  w:fire("UI_INFO_MESSAGE", 1, ERR_TRADE_COMPLETE)
end

test("the farewell names the full partner and is whispered in the hyphen form", function()
  local w = Wow.boot()
  trade(w, "Alice", "Smith")
  eq(w.sent[#w.sent], { "Thanks Alice Smith, have a safe trip!", "WHISPER", nil, "Alice-Smith" })
  trade(w, "Bob", "")
  eq(w.sent[#w.sent], { "Thanks Bob, have a safe trip!", "WHISPER", nil, "Bob" })
end)

local function bye(text)
  local w = Wow.boot()
  w:db().settings.byeText = text
  trade(w, "Alice")
  return w.sent[#w.sent][1]
end

test("a pipe in a user text is sent as a literal pipe", function()
  eq(bye("a | b || c ||| d"), "a || b || c |||| d")
  local w = Wow.boot()
  w:db().settings.portalPrice = "1g | tip"
  whisper(w, "wtb port org")
  has(w.sent[1][1], "1g || tip")
  w:click(w:byText("Werbung", w:frame("MageMoneyMakerBar")))
  has(w.sent[#w.sent][1], "1g || tip")
end)

test("clipping never splits an escaped pipe or a character", function()
  eq(bye(string.rep("a", 254) .. "|"), string.rep("a", 254))
  eq(bye(string.rep("a", 253) .. "|b"), string.rep("a", 253) .. "||")
  eq(bye(string.rep("a", 252) .. "|\195\164"), string.rep("a", 252) .. "||")
  eq(bye(string.rep("a", 254) .. "\195\164"), string.rep("a", 254))
  eq(bye(string.rep("|", 400)), string.rep("|", 254))
end)

test("cd rejects more than an hour", function()
  local w = Wow.boot()
  w:slash("cd 3600")
  eq(w:db().settings.cooldown, 3600)
  w:slash("cd 3601")
  eq(w:db().settings.cooldown, 3600)
  has(w.printed[#w.printed], "höchstens 3600")
end)

test("empty saved words are dropped on load", function()
  local w = Wow.boot({ db = { settings = { extraJunk = { "", "cheap", "  " }, extraIntent = { "" } } } })
  eq(w:db().settings.extraJunk, { "cheap" })
  eq(w:db().settings.extraIntent, {})
end)

test("a new request is announced once per player in two minutes", function()
  local w = Wow.boot()
  local R = M().Requests
  local ORG = M().Destinations.list
  for _, d in ipairs(ORG) do
    if d.key == "ORG" then ORG = d break end
  end
  R:Add("Buyer", "x", ORG)
  R:Add("Buyer", "y", ORG)
  eq(linesWith(w, "Anfrage: Buyer -> Orgrimmar"), 1)
  R:Add("Other", "x")
  eq(linesWith(w, "Anfrage: Other -> ?"), 1)
  R:Dismiss("Buyer")
  R:Add("Buyer", "x", ORG)
  eq(linesWith(w, "Anfrage: Buyer"), 1)
  R:Dismiss("Buyer")
  w:advance(120)
  R:Add("Buyer", "x", ORG)
  eq(linesWith(w, "Anfrage: Buyer"), 2)
end)
