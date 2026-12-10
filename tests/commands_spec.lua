local function request(w, msg)
  w:chat("CHAT_MSG_CHANNEL", msg, "Buyer")
end

local function last(w)
  return w.printed[#w.printed]
end

test("login prints the status line and registers both slash commands", function()
  local w = Wow.boot()
  has(w.printed[#w.printed], "/mmm")
  w:slash("on")
  eq(w:db().settings.enabled, true)
end)

test("on and off switch the scanner", function()
  local w = Wow.boot()
  w:slash("off")
  eq(w:db().settings.enabled, false)
  has(last(w), "Scanner")
  w:slash("on")
  eq(w:db().settings.enabled, true)
  has(last(w), "Scanner")
end)

test("debug toggles", function()
  local w = Wow.boot()
  w:slash("debug")
  eq(w:db().settings.debug, true)
  w:slash("debug")
  eq(w:db().settings.debug, false)
end)

test("junk adds an ignore word", function()
  local w = Wow.boot()
  w:slash("junk cheap")
  request(w, "wtb cheap port org")
  eq(#w.invites, 0)
  eq(w:db().settings.extraJunk, { "cheap" })
end)

test("kauf adds a buy word", function()
  local w = Wow.boot()
  w:slash("kauf gimme")
  request(w, "gimme org")
  eq(#w.invites, 1)
end)

test("cd sets the cooldown", function()
  local w = Wow.boot()
  w:slash("cd 30")
  eq(w:db().settings.cooldown, 30)
end)

test("an unknown command prints the help line", function()
  local w = Wow.boot()
  w:slash("bogus")
  has(last(w), "/mmm cd <sek>")
end)

local function whisperOrg(w)
  w:chat("CHAT_MSG_WHISPER", "org", "Buyer")
end

test("cd rejects anything but a whole number from zero", function()
  local w = Wow.boot()
  for _, input in ipairs({ "cd -5", "cd abc", "cd 1.5", "cd" }) do
    w:slash(input)
    eq(w:db().settings.cooldown, 60, input)
    has(last(w), "/mmm cd 60", input)
  end
end)

test("cd zero allows an invite for every message", function()
  local w = Wow.boot()
  w:slash("cd 0")
  eq(w:db().settings.cooldown, 0)
  whisperOrg(w)
  whisperOrg(w)
  eq(#w.invites, 2)
end)

test("a cooldown longer than the cleanup age is honoured", function()
  local w = Wow.boot()
  w:slash("cd 2000")
  whisperOrg(w)
  w:advance(1000)
  whisperOrg(w)
  eq(#w.invites, 1)
  w:advance(1001)
  whisperOrg(w)
  eq(#w.invites, 2)
end)

test("a custom junk word with punctuation and capitals matches", function()
  local w = Wow.boot()
  w:slash("junk No-Tip")
  request(w, "wtb port org no-tip")
  eq(#w.invites, 0)
  eq(w:db().settings.extraJunk, { "no tip" })
end)

test("a keyword without any letters is rejected", function()
  local w = Wow.boot()
  w:slash("junk !!!")
  eq(w:db().settings.extraJunk, {})
  has(last(w), "kein gültiges Wort")
end)

test("a keyword is stored only once", function()
  local w = Wow.boot()
  w:slash("kauf gimme")
  w:slash("kauf gimme")
  eq(w:db().settings.extraIntent, { "gimme" })
  has(last(w), "bereits vorhanden")
end)

local function copy(value)
  if type(value) ~= "table" then return value end
  local result = {}
  for k, v in pairs(value) do result[k] = copy(v) end
  return result
end

-- label -> value of the "label: value" lines printed after the first `from` lines,
-- without color codes
local function items(w, from)
  local result = {}
  for i = from + 1, #w.printed do
    local label, value = w.printed[i]:match("^|cff66ccffMoneyMaker|r: ([^:]+): (.*)$")
    if label then result[label] = value:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") end
  end
  return result
end

local function check(w)
  local from = #w.printed
  w:slash("check")
  return items(w, from), from
end

test("check names the function every capability resolved to", function()
  local w = Wow.boot()
  local item = check(w)
  eq(item["Einladen"], "C_PartyInfo.InviteUnit")
  eq(item["Chat"], "C_ChatInfo.SendChatMessage")
  eq(item["Entfernen"], "C_PartyInfo.UninviteUnit")
  eq(item["Verlassen"], "C_PartyInfo.LeaveParty")
  eq(item["Schlachtzug"], "C_PartyInfo.ConvertToRaid")
  eq(item["Ambiguate"], "Ambiguate")
  eq(item["C_Timer"], "C_Timer.NewTicker")
  eq(item["C_Timer.After"], "C_Timer.After")
  eq(item["hooksecurefunc"], "hooksecurefunc")
  eq(item["issecretvalue"], "vorhanden")
  eq(item["BuyMerchantItem"], "BuyMerchantItem")
  eq(item["Händlerpreis"], "C_MerchantFrame.GetItemInfo")
  eq(item["Händler-ID"], "GetMerchantItemID")
  eq(item["Itemzahl"], "C_Item.GetItemCount")
  eq(item["Zauber"], "C_SpellBook.IsSpellKnown")
  eq(item["ERR_TRADE_COMPLETE"], "vorhanden")
end)

test("check reports the fallbacks of a legacy client", function()
  local w = Wow.boot({ api = "legacy" })
  local item = check(w)
  eq(item["Einladen"], "InviteUnit")
  eq(item["Chat"], "SendChatMessage")
  eq(item["Entfernen"], "UninviteUnit")
  eq(item["Verlassen"], "LeaveParty")
  eq(item["Schlachtzug"], "FEHLT")
  eq(item["Händlerpreis"], "GetMerchantItemInfo")
  eq(item["Itemzahl"], "GetItemCount")
  eq(item["Zauber"], "IsSpellKnown")
end)

test("check lists every spell function the scan consults", function()
  local w = Wow.boot()
  IsPlayerSpell = function(id) return id == 10059 end
  IsSpellKnown = function() return false end
  local item = check(w)
  eq(item["Zauber"], "IsPlayerSpell, C_SpellBook.IsSpellKnown, IsSpellKnown")
  eq(item["Sturmwind"], "10059 erlernt")
end)

test("check marks every missing function", function()
  local w = Wow.boot({ without = {
    "C_PartyInfo.InviteUnit", "C_ChatInfo.SendChatMessage", "C_PartyInfo.UninviteUnit",
    "C_PartyInfo.LeaveParty", "C_PartyInfo.ConvertToRaid", "C_MerchantFrame.GetItemInfo",
    "C_Item.GetItemCount", "C_SpellBook.IsSpellKnown",
  } })
  Ambiguate, hooksecurefunc, issecretvalue, BuyMerchantItem, GetMerchantItemID = nil, nil, nil, nil, nil
  C_Timer, ERR_TRADE_COMPLETE, GetChannelName = nil, nil, nil
  local item = check(w)
  for _, label in ipairs({
    "Einladen", "Chat", "Entfernen", "Verlassen", "Schlachtzug", "Ambiguate", "C_Timer", "C_Timer.After",
    "hooksecurefunc", "BuyMerchantItem", "Händlerpreis", "Händler-ID", "Itemzahl", "Zauber", "ERR_TRADE_COMPLETE",
  }) do
    eq(item[label], "FEHLT", label)
  end
  eq(item["issecretvalue"], "nicht vorhanden")
  eq(item["Handelschannel"], "keiner")
  eq(item["Orgrimmar"], "11417 nicht erlernt")
end)

test("check agrees with the group about kick and leave", function()
  for _, case in ipairs({
    { "modern", "C_PartyInfo.UninviteUnit", "C_PartyInfo.LeaveParty" },
    { "legacy", "UninviteUnit", "LeaveParty" },
  }) do
    local w = Wow.boot({ api = case[1], members = { "Bob" } })
    local item = check(w)
    eq({ item["Entfernen"], item["Verlassen"] }, { case[2], case[3] }, case[1])
    local canKick, canLeave = MageMoneyMaker.Group:CanKick(), MageMoneyMaker.Group:CanLeave()
    eq({ canKick, canLeave }, { true, true }, case[1])

    local bare = Wow.boot({ api = case[1], members = { "Bob" }, without = { case[2], case[3] } })
    item = check(bare)
    eq({ item["Entfernen"], item["Verlassen"] }, { "FEHLT", "FEHLT" }, case[1])
    canKick, canLeave = MageMoneyMaker.Group:CanKick(), MageMoneyMaker.Group:CanLeave()
    eq({ canKick, canLeave }, { false, false }, case[1])
  end
end)

test("check shows each portal and each water rank as learned or not", function()
  local w = Wow.boot()
  local item = check(w)
  eq(item["Sturmwind"], "10059 nicht erlernt")
  eq(item["Eisenschmiede"], "11416 nicht erlernt")
  eq(item["Darnassus"], "11419 nicht erlernt")
  eq(item["Orgrimmar"], "11417 erlernt")
  eq(item["Unterstadt"], "11418 erlernt")
  eq(item["Donnerfels"], "11420 nicht erlernt")
  eq(item["Wasser (Verkauf)"], "5504 nicht erlernt, 5505 nicht erlernt, 5506 nicht erlernt, "
    .. "6127 nicht erlernt, 10138 nicht erlernt, 10139 nicht erlernt, 10140 erlernt")
end)

test("check asks the client now, not the last scan", function()
  local w = Wow.boot()
  w.state.known[11420] = true
  eq(check(w)["Donnerfels"], "11420 erlernt")
  eq(MageMoneyMaker.Availability.known.TB, false)
end)

test("check shows the trade channel only with an id and a name", function()
  local w = Wow.boot()
  eq(check(w)["Handelschannel"], "2 Trade")
  GetChannelName = function() return 3 end
  eq(check(w)["Handelschannel"], "keiner")
  GetChannelName = function() return 0, "Trade" end
  eq(check(w)["Handelschannel"], "keiner")
  GetChannelName = function() return 3, "" end
  eq(check(w)["Handelschannel"], "keiner")
  GetChannelName = function(name)
    if name == "Handel - Stadt" then return 7, "Handel - Stadt" end
    return 0
  end
  eq(check(w)["Handelschannel"], "7 Handel - Stadt")
  GetChannelName = function() return w:secret(3), w:secret("Trade") end
  eq(check(w)["Handelschannel"], "keiner")
  GetChannelName = function() error("no channel list yet") end
  eq(check(w)["Handelschannel"], "keiner")
  GetChannelName = nil
  eq(check(w)["Handelschannel"], "keiner")
  eq(check(Wow.boot({ channels = {} }))["Handelschannel"], "keiner")
end)

test("check shows the scanner state and the active chat sources", function()
  local w = Wow.boot()
  local item = check(w)
  eq(item["Scanner"], "AN")
  eq(item["Quellen"], "CHANNEL, SAY, WHISPER, YELL")
  w:slash("off")
  local channels = w:db().settings.channels
  channels.SAY, channels.CHANNEL = false, false
  item = check(w)
  eq(item["Scanner"], "AUS")
  eq(item["Quellen"], "WHISPER, YELL")
  for key in pairs(channels) do channels[key] = false end
  eq(check(w)["Quellen"], "keine")
end)

test("check changes nothing and sends nothing", function()
  local w = Wow.boot({ members = { "Bob" } })
  -- with a hardware event every protected call would go through and be recorded
  w.state.hardware = true
  local saved, scanned = copy(w:db()), copy(MageMoneyMaker.Availability.known)
  local function effects()
    return { #w.sent, #w.blocked, #w.invites, #w.kicks, w.leaves, w.raidConversions, w.timers }
  end
  local before = effects()
  local item, from = check(w)
  ok(next(item), "the check listed no items")
  ok(#w.printed > from, "the check printed nothing")
  eq(effects(), before)
  eq(w:db(), saved)
  eq(MageMoneyMaker.Availability.known, scanned)
end)

-- the check keeps its own copy of the channel names, so it has to follow the advert
test("check finds the trade channels the advert is posted to", function()
  for _, name in ipairs({ "Trade", "Handel", "Trade - City", "Handel - Stadt" }) do
    local w = Wow.boot({ channels = { [name] = 5 } })
    eq(check(w)["Handelschannel"], "5 " .. name)
    w.state.hardware = true
    MageMoneyMaker.Messages:PostAd()
    eq({ w.sent[1][2], w.sent[1][4] }, { "CHANNEL", 5 }, name)
  end
  local w = Wow.boot({ channels = { General = 1 } })
  eq(check(w)["Handelschannel"], "keiner")
  w.state.hardware = true
  MageMoneyMaker.Messages:PostAd()
  eq(w.sent[1][2], "YELL")
end)

test("the help line mentions the check", function()
  local w = Wow.boot()
  w:slash("bogus")
  has(last(w), "/mmm check")
end)

test("check reports the position source", function()
  eq(check(Wow.boot())["Positionsquelle"], "UnitPosition")
  eq(check(Wow.boot({ position = "map" }))["Positionsquelle"], "C_Map")
  eq(check(Wow.boot({ position = "none" }))["Positionsquelle"], "keine")
end)

test("check reports the raid marking functions", function()
  eq(check(Wow.boot())["Raid-Markierung"], "SetRaidTarget, GetRaidTargetIndex")
  local w = Wow.boot({ raidMarks = false })
  local from = #w.printed
  w:slash("check")
  local found = false
  for i = from + 1, #w.printed do
    if w.printed[i]:find("Raid-Markierung: |cffff0000FEHLT|r", 1, true) then found = true end
  end
  ok(found, "Raid-Markierung line with the FEHLT marker")
end)

test("check shows raid marks as refused once the client blocked them", function()
  local w = Wow.boot({ members = { "Alice" } })
  eq(check(w)["Raid-Markierung"], "SetRaidTarget, GetRaidTargetIndex")
  MageMoneyMaker.RaidMarks:Block()
  eq(check(w)["Raid-Markierung"], "abgelehnt")
end)
