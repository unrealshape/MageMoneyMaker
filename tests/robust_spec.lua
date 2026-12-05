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
