local ADDON, ns = ...
local FP = {}
ns.FP = FP
_G.MageMoneyMaker = FP

local find, lower, gsub, format = string.find, string.lower, string.gsub, string.format
local GetTime, GetMoney = GetTime, GetMoney

-- weak keywords are ambiguous: they count only when no strong keyword matched
FP.DEST = {
  { key = "SW",   faction = "Alliance", name = "Sturmwind", en = "Stormwind",     portal = 10059, teleport = 3561,
    strong = { "sw", "stormwind", "sturmwind", "storm", "stw" }, weak = {} },
  { key = "IF",   faction = "Alliance", name = "Eisenschmiede", en = "Ironforge", portal = 11416, teleport = 3562,
    strong = { "ironforge", "eisenschmiede", "ifo", "iforge" }, weak = { "if", "ei" } },
  { key = "DARN", faction = "Alliance", name = "Darnassus", en = "Darnassus",     portal = 11419, teleport = 3565,
    strong = { "darn", "darna", "darnassus", "darnasus", "darnas" }, weak = {} },
  { key = "ORG",  faction = "Horde",    name = "Orgrimmar", en = "Orgrimmar",     portal = 11417, teleport = 3567,
    strong = { "org", "orgri", "orgrimmar", "orgrimar", "orgr" }, weak = { "og" } },
  { key = "UC",   faction = "Horde",    name = "Unterstadt", en = "Undercity",    portal = 11418, teleport = 3563,
    strong = { "uc", "undercity", "unterstadt" }, weak = {} },
  { key = "TB",   faction = "Horde",    name = "Donnerfels", en = "Thunder Bluff",    portal = 11420, teleport = 3566,
    strong = { "tb", "thunderbluff", "thunder bluff", "donnerfels", "bluff" }, weak = {} },
  -- water works for both factions and counts as learned with any rank
  { key = "WATER", service = true, name = "Wasser (Verkauf)", en = "Water",
    spells = { 5504, 5505, 5506, 6127, 10138, 10139, 10140 },
    strong = { "water", "waters", "wasser", "drink", "drinks", "h2o", "watter", "wata", "wtr" }, weak = {} },
}

FP.RUNES = { [17032] = "Rune der Portale", [17031] = "Rune der Teleportation" }

local INTENT = {
  "wtb", "lf", "lfp", "need", "needs", "ned", "port", "ports", "portal", "portals", "prt",
  "mage", "mages", "inv", "invite", "buy", "buying", "any", "anyone", "looking",
  "suche", "brauche", "pls", "plz",
}

local JUNK = {
  "wts", "selling", "sell", "verkaufe", "offering", "whisper", "pst", "w me",
  "guild", "gilde", "recruit", "recruiting", "tank", "healer", "heal", "dps",
  "lfm", "lfg", "all cities", "alle städte", "tips", "trinkgeld", "boost",
}

local DEFAULTS = {
  enabled    = true,
  dest       = {},     -- nil = automatic, true/false = manual
  channels   = { CHANNEL = true, SAY = true, YELL = true, WHISPER = true },
  whisperLoose = true,
  cooldown   = 60,
  autoRaid   = false,
  joinSound  = true,
  portalPrice = "1g",     -- a plain number is read as gold
  waterPrice  = "20s",
  whisperPrice = true,
  sendBye    = true,
  greetText  = "Hi {name}! {angebot}. Please open trade once you're in the group.",
  byeText    = "Thanks {name}, have a safe trip!",
  german     = false,
  extraJunk  = {},
  extraIntent = {},
  debug      = false,
  pos        = nil,
}

local function Print(...)
  print("|cff66ccffMoneyMaker|r:", ...)
end
FP.Print = Print

local function Money(c)
  c = math.floor(c or 0)
  local neg = c < 0
  if neg then c = -c end
  local f = (C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString) or GetCoinTextureString
  local s = f and f(c) or format("%dg %ds %dc", c / 10000, (c / 100) % 100, c % 100)
  return neg and ("-" .. s) or s
end
FP.Money = Money

local function IsSecret(v)
  return issecretvalue and issecretvalue(v) or false
end

local function CopyDefaults(src, dst)
  for k, v in pairs(src) do
    if type(v) == "table" then
      if type(dst[k]) ~= "table" then dst[k] = {} end
      CopyDefaults(v, dst[k])
    elseif dst[k] == nil then
      dst[k] = v
    end
  end
end

local function Today() return date("%Y-%m-%d") end

local function NewBucket() return { income = 0, spent = 0, trades = 0, portals = 0, runesBought = 0 } end

FP.session = NewBucket()

local function TableOr(v) return type(v) == "table" and v or {} end

local function FixCounters(bucket)
  for k in pairs(NewBucket()) do
    if type(bucket[k]) ~= "number" then bucket[k] = 0 end
  end
end

-- saved variables may come from an older version or a manual edit
local function Sanitize(s)
  for k, default in pairs(DEFAULTS) do
    if s[k] ~= nil and type(s[k]) ~= type(default) then s[k] = nil end
  end
  -- NaN fails this comparison too
  if s.cooldown and not (s.cooldown >= 0) then s.cooldown = nil end
  for _, key in ipairs({ "dest", "channels" }) do
    for k, v in pairs(s[key] or {}) do
      if type(v) ~= "boolean" then s[key][k] = nil end
    end
  end
  for _, key in ipairs({ "extraJunk", "extraIntent" }) do
    local words = {}
    for _, v in pairs(s[key] or {}) do
      if type(v) == "string" then words[#words + 1] = v end
    end
    s[key] = words
  end
  local p = s.pos
  if not (type(p) == "table" and type(p[1]) == "string" and type(p[2]) == "string"
    and type(p[3]) == "number" and type(p[4]) == "number") then
    s.pos = nil
  end
end

local function LoadSaved()
  MageMoneyMakerDB = TableOr(MageMoneyMakerDB)
  local db = MageMoneyMakerDB
  db.settings, db.stats = TableOr(db.settings), TableOr(db.stats)
  Sanitize(db.settings)
  local stats = db.stats
  stats.total, stats.days = TableOr(stats.total), TableOr(stats.days)
  FixCounters(stats.total)
  for _, day in pairs(stats.days) do
    if type(day) == "table" then FixCounters(day) end
  end
end

function FP:Bucket(which)
  local st = MageMoneyMakerDB.stats
  if which == "session" then return self.session end
  if which == "total" then return st.total end
  local d = Today()
  if type(st.days[d]) ~= "table" then st.days[d] = NewBucket() end
  return st.days[d]
end

function FP:Add(field, amount)
  amount = amount or 1
  for _, b in ipairs({ self.session, self:Bucket("today"), self:Bucket("total") }) do
    b[field] = (b[field] or 0) + amount
  end
  if ns.UI_Refresh then ns.UI_Refresh() end
end

-- prebuilt so the chat handler allocates nothing
local intentList, junkList = {}, {}

local function pad(w) return " " .. lower(w) .. " " end

function FP:BuildLists()
  wipe(intentList); wipe(junkList)
  for _, w in ipairs(INTENT) do intentList[#intentList + 1] = pad(w) end
  for _, w in ipairs(MageMoneyMakerDB.settings.extraIntent) do intentList[#intentList + 1] = pad(w) end
  for _, w in ipairs(JUNK) do junkList[#junkList + 1] = pad(w) end
  for _, w in ipairs(MageMoneyMakerDB.settings.extraJunk) do junkList[#junkList + 1] = pad(w) end
  for _, d in ipairs(self.DEST) do
    d.pStrong, d.pWeak = {}, {}
    for _, w in ipairs(d.strong) do d.pStrong[#d.pStrong + 1] = pad(w) end
    for _, w in ipairs(d.weak) do d.pWeak[#d.pWeak + 1] = pad(w) end
  end
end

local function hasAny(text, list)
  for i = 1, #list do
    if find(text, list[i], 1, true) then return list[i] end
  end
end

local function normalize(msg)
  msg = lower(msg)
  -- only spell links say what is wanted; item or quest names would cause false hits
  msg = gsub(msg, "|hspell:.-|h(.-)|h", " %1 ")
  msg = gsub(msg, "|h.-|h.-|h", " ")
  msg = gsub(msg, "[%p%c]", " ")
  msg = gsub(msg, "%s+", " ")
  return " " .. msg .. " "
end

local function matchDest(text)
  local weakHit
  for _, d in ipairs(FP.DEST) do
    if d.available then
      if hasAny(text, d.pStrong) then return d end
      if not weakHit and hasAny(text, d.pWeak) then weakHit = d end
    end
  end
  return weakHit
end

local function activeService(text)
  for _, d in ipairs(FP.DEST) do
    if d.service and hasAny(text, d.pStrong) and FP:IsDestActive(d) then return d end
  end
end

local recent = {}
local playerName

local InviteFn = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit

local function CanInvite()
  if IsInGroup() then
    if not (UnitIsGroupLeader("player") or UnitIsGroupAssistant("player")) then return false, "kein Leiter" end
    local n = GetNumGroupMembers()
    if not IsInRaid() and n >= 5 then
      if MageMoneyMakerDB.settings.autoRaid and C_PartyInfo and C_PartyInfo.ConvertToRaid then
        C_PartyInfo.ConvertToRaid()
        return true
      end
      return false, "Gruppe voll"
    end
    if IsInRaid() and n >= 40 then return false, "Schlachtzug voll" end
  end
  return true
end

local function Debug(...)
  if MageMoneyMakerDB.settings.debug then Print("|cffaaaaaa[debug]|r", ...) end
end

local EVENT_CHANNEL = {
  CHAT_MSG_CHANNEL = "CHANNEL",
  CHAT_MSG_SAY     = "SAY",
  CHAT_MSG_YELL    = "YELL",
  CHAT_MSG_WHISPER = "WHISPER",
}

local function OnChat(event, msg, sender)
  local s = MageMoneyMakerDB.settings
  if not s.enabled or not s.channels[EVENT_CHANNEL[event]] then return end
  if IsSecret(msg) or IsSecret(sender) then return end
  if not msg or not sender or sender == "" then return end

  local short = Ambiguate(sender, "none")
  if short == playerName then return end

  local now = GetTime()
  local last = recent[sender]
  if last and now - last < s.cooldown then return end

  local text = normalize(msg)

  local junk = hasAny(text, junkList)
  if junk then Debug("ignoriert (Junk '" .. junk .. "'):", msg) return end

  if not (event == "CHAT_MSG_WHISPER" and s.whisperLoose) and not hasAny(text, intentList) then
    return
  end

  local d = matchDest(text)
  if not d then return end
  -- "water and port tb" can still be served with water when the portal cannot
  if not FP:IsDestActive(d) then d = activeService(text) or d end
  if not FP:IsDestActive(d) then Debug("Ziel " .. d.name .. " aus" .. (d.known and "" or " (nicht erlernt)") .. ":", msg) return end
  if UnitInParty(short) or UnitInRaid(short) then return end

  local ok, why = CanInvite()
  if not ok then Debug("nicht eingeladen (" .. why .. "):", short) return end

  recent[sender] = now
  InviteFn(sender)
  Debug("eingeladen:", short, "->", d.name)
  if s.whisperPrice then FP:WhisperPrice(sender, d) end
end

local SendChat = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage

-- chat messages are limited to 255 bytes; never cut inside a UTF-8 sequence
local function Clip(text)
  if #text <= 255 then return text end
  local cut = 255
  while cut > 0 do
    local byte = text:byte(cut + 1)
    if byte < 128 or byte > 191 then break end
    cut = cut - 1
  end
  return text:sub(1, cut)
end

function FP:PriceText(raw)
  raw = (raw or ""):match("^%s*(.-)%s*$")
  if raw == "" then return nil end
  if raw:match("^%d+$") then return raw .. "g" end
  local gold, fraction = raw:match("^(%d+)[,.](%d+)$")
  if gold then return gold .. "." .. fraction .. "g" end
  local whole = raw:match("^(%d+)[,.]$")
  if whole then return whole .. "g" end
  return raw
end

local function ActiveNames(services)
  local t = {}
  for _, d in ipairs(FP.DEST) do
    if d.available and (d.service and true or false) == services and FP:IsDestActive(d) then
      t[#t + 1] = MageMoneyMakerDB.settings.german and d.name or d.en
    end
  end
  return t
end

function FP:BuildAd()
  local s = MageMoneyMakerDB.settings
  local de = s.german
  local parts = {}
  local portals = ActiveNames(false)
  local pp, wp = self:PriceText(s.portalPrice), self:PriceText(s.waterPrice)
  if #portals > 0 then
    parts[#parts + 1] = (de and "Portale nach " or "Portals to ") .. table.concat(portals, ", ")
      .. (pp and (" - " .. pp) or "")
  end
  if #ActiveNames(true) > 0 then
    parts[#parts + 1] = (de and "Wasser" or "Water") .. (wp and (" - " .. wp .. (de and " pro Stack" or " per stack")) or "")
  end
  if #parts == 0 then return nil end
  return (de and "VK " or "WTS ") .. table.concat(parts, " // ")
    .. (de and " // Einfach anschreiben, Einladung kommt sofort!" or " // Just whisper me, instant invite!")
end

local function FindChannel()
  for _, name in ipairs({ "Trade", "Handel", "Trade - City", "Handel - Stadt" }) do
    local id = GetChannelName(name)
    if id and id > 0 then return id end
  end
end

-- must be called from a click: public chat requires a hardware event
function FP:PostAd()
  local msg = self:BuildAd()
  if not msg then Print("Kein Service aktiv – nichts zu posten.") return end
  msg = Clip(msg)
  local id = FindChannel()
  if id then
    SendChat(msg, "CHANNEL", nil, id)
  else
    SendChat(msg, "YELL")
    Print("Kein Handelschannel gefunden – stattdessen geschrien.")
  end
end

local function Fill(template, vars)
  return (template or ""):gsub("{(%w+)}", function(k) return vars[k] or ("{" .. k .. "}") end)
end

function FP:Offer(d)
  local s = MageMoneyMakerDB.settings
  local de = s.german
  if d.service then
    local wp = self:PriceText(s.waterPrice)
    return (de and "Wasser: " or "Water: ") .. (wp and (wp .. (de and " pro Stack" or " per stack")) or (de and "Trinkgeld" or "tips"))
  end
  local pp = self:PriceText(s.portalPrice)
  return (de and ("Portal nach " .. d.name) or ("Portal to " .. d.en)) .. ": " .. (pp or (de and "Trinkgeld" or "tips"))
end

local function Whisper(text, target)
  text = text and text:match("^%s*(.-)%s*$")
  if text and text ~= "" and target then
    local ok, err = pcall(SendChat, Clip(text), "WHISPER", nil, target)
    if not ok then Debug("Flüstern fehlgeschlagen:", err) end
  end
end

function FP:WhisperPrice(target, d)
  local s = MageMoneyMakerDB.settings
  Whisper(Fill(s.greetText, {
    name = Ambiguate(target, "none"),
    angebot = self:Offer(d),
    ziel = d.service and (s.german and "Wasser" or "Water") or (s.german and d.name or d.en),
    preis = self:PriceText(d.service and s.waterPrice or s.portalPrice) or "",
  }), target)
end

function FP:SayBye(target)
  if not target then return end
  local s = MageMoneyMakerDB.settings
  if s.sendBye then Whisper(Fill(s.byeText, { name = Ambiguate(target, "none") }), target) end
end

local tradeMoney, tradePartner = 0, nil

local function UpdateTradeMoney()
  local m = GetTargetTradeMoney and GetTargetTradeMoney() or 0
  if not IsSecret(m) then tradeMoney = m or 0 end
end

local pending, lastMoney = {}, 0

local function MerchantPrice(index)
  if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
    local info = C_MerchantFrame.GetItemInfo(index)
    if info then return info.price, info.stackCount end
  end
  if GetMerchantItemInfo then
    local _, _, price, stack = GetMerchantItemInfo(index)
    return price, stack
  end
end

local function OnBuyMerchantItem(index, qty)
  local id = GetMerchantItemID and GetMerchantItemID(index)
  if not id or not FP.RUNES[id] then return end
  local price, stack = MerchantPrice(index)
  qty = qty or 1
  local cost
  if price and price > 0 then
    stack = (stack and stack > 0) and stack or 1
    cost = math.floor(price / stack * qty + 0.5)
  else
    cost = math.huge
  end
  pending[#pending + 1] = { cost = cost, qty = qty, at = GetTime() }
end

local function OnMoney()
  local m = GetMoney()
  local delta = lastMoney - m
  lastMoney = m
  local now = GetTime()
  while pending[1] and now - pending[1].at >= 10 do table.remove(pending, 1) end
  -- an exact payment identifies its purchase, so older unpaid ones have failed
  if delta > 0 then
    for i = 1, #pending do
      if pending[i].cost == delta then
        for _ = 1, i - 1 do table.remove(pending, 1) end
        break
      end
    end
  end
  -- a purchase counts only once money has left; failed ones expire unpaid
  while delta > 0 and pending[1] do
    local buy = table.remove(pending, 1)
    local paid = delta
    if buy.cost ~= math.huge and delta >= buy.cost then paid = buy.cost end
    delta = delta - paid
    FP:Add("spent", paid)
    FP:Add("runesBought", buy.qty)
  end
end

local portalSpells = {}

local function SpellKnown(id)
  if IsPlayerSpell then
    local ok, r = pcall(IsPlayerSpell, id)
    if ok and r then return true end
  end
  if C_SpellBook and C_SpellBook.IsSpellKnown then
    local ok, r = pcall(C_SpellBook.IsSpellKnown, id)
    if ok and r ~= nil then return r end
  end
  if IsSpellKnown then
    local ok, r = pcall(IsSpellKnown, id)
    if ok then return r end
  end
  return false
end

function FP:RefreshAvailability()
  local faction = UnitFactionGroup("player")
  for _, d in ipairs(self.DEST) do
    local wasKnown = d.known
    if d.service then
      d.available = true
      d.known = false
      for _, id in ipairs(d.spells) do
        if SpellKnown(id) then d.known = true break end
      end
    else
      d.available = (d.faction == faction)
      d.known = SpellKnown(d.portal)
      portalSpells[d.portal] = d
    end
    if wasKnown == false and d.known and d.available then
      local off = MageMoneyMakerDB.settings.dest[d.key] == false
      Print("Neu gelernt: " .. d.name
        .. (off and " – bleibt aus (von Hand ausgeschaltet)." or " – Einladungen dafür sind jetzt aktiv."))
    end
  end
end

function FP:IsDestActive(d)
  local v = MageMoneyMakerDB.settings.dest[d.key]
  if v == nil then return d.known and true or false end
  return v
end

local f = CreateFrame("Frame")
FP.frame = f
local lastGroupSize = 0
local loggedIn = false

f:SetScript("OnEvent", function(_, event, ...)
  if EVENT_CHANNEL[event] then
    return OnChat(event, ...)
  end

  if event == "ADDON_LOADED" then
    if ... ~= ADDON then return end
    LoadSaved()
    CopyDefaults(DEFAULTS, MageMoneyMakerDB.settings)
    if not MageMoneyMakerDB.settings.destAuto then
      -- migration from 1.0.0: drop the old "everything on" values
      wipe(MageMoneyMakerDB.settings.dest)
      MageMoneyMakerDB.settings.destAuto = true
    end
    FP:BuildLists()

  elseif event == "PLAYER_LOGIN" then
    playerName = UnitName("player")
    lastMoney = GetMoney()
    FP:RefreshAvailability()
    if BuyMerchantItem then hooksecurefunc("BuyMerchantItem", OnBuyMerchantItem) end
    lastGroupSize = IsInGroup() and GetNumGroupMembers() or 0
    loggedIn = true
    if ns.UI_Create then ns.UI_Create() end
    Print("geladen. |cffffff00/mmm|r öffnet das Fenster. Scanner ist "
      .. (MageMoneyMakerDB.settings.enabled and "|cff00ff00AN|r" or "|cffff0000AUS|r") .. ".")

  elseif event == "SPELLS_CHANGED" then
    FP:RefreshAvailability()
    if ns.UI_Refresh then ns.UI_Refresh() end

  elseif event == "TRADE_SHOW" then
    tradeMoney = 0
    tradePartner = nil
    local n, r = UnitName("NPC")
    if n and not IsSecret(n) and not IsSecret(r) then tradePartner = (r and r ~= "") and (n .. "-" .. r) or n end
  elseif event == "TRADE_MONEY_CHANGED" or event == "TRADE_ACCEPT_UPDATE" then
    UpdateTradeMoney()
  elseif event == "UI_INFO_MESSAGE" then
    local _, msg = ...
    if IsSecret(msg) then return end
    if msg == ERR_TRADE_COMPLETE then
      if tradeMoney > 0 then
        FP:Add("income", tradeMoney)
        FP:Add("trades", 1)
        FP:SayBye(tradePartner)
      end
      tradeMoney = 0
    elseif msg == ERR_TRADE_CANCELLED then
      tradeMoney = 0
    end

  elseif event == "PLAYER_MONEY" then
    OnMoney()

  elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
    local unit, _, spellID = ...
    if unit ~= "player" or IsSecret(spellID) then return end
    if portalSpells[spellID] then FP:Add("portals", 1) end

  elseif event == "GROUP_ROSTER_UPDATE" then
    local n = IsInGroup() and GetNumGroupMembers() or 0
    if loggedIn and n > lastGroupSize and MageMoneyMakerDB.settings.joinSound then
      PlaySound(SOUNDKIT and SOUNDKIT.READY_CHECK or 8960, "Master")
    end
    lastGroupSize = n
  end
end)

for e in pairs(EVENT_CHANNEL) do f:RegisterEvent(e) end
for _, e in ipairs({
  "ADDON_LOADED", "PLAYER_LOGIN", "SPELLS_CHANGED",
  "TRADE_SHOW", "TRADE_MONEY_CHANGED", "TRADE_ACCEPT_UPDATE", "UI_INFO_MESSAGE",
  "PLAYER_MONEY", "GROUP_ROSTER_UPDATE",
}) do f:RegisterEvent(e) end
f:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")

-- keeps the cooldown list small
C_Timer.NewTicker(300, function()
  local now = GetTime()
  for k, t in pairs(recent) do
    if now - t > math.max(600, MageMoneyMakerDB.settings.cooldown) then recent[k] = nil end
  end
end)

-- stored in the same form as chat text, otherwise the word could never match
local function AddWord(list, input, label)
  local word = normalize(input):match("^%s*(.-)%s*$")
  if word == "" then Print("kein gültiges Wort") return end
  for _, other in ipairs(list) do
    if other == word then Print("bereits vorhanden: " .. word) return end
  end
  table.insert(list, word)
  FP:BuildLists()
  Print(label .. " hinzugefügt: " .. word)
end

SLASH_MAGEMONEYMAKER1 = "/mmm"
SLASH_MAGEMONEYMAKER2 = "/magemoneymaker"
SlashCmdList.MAGEMONEYMAKER = function(input)
  local s = MageMoneyMakerDB.settings
  local cmd, rest = (input or ""):match("^%s*(%S*)%s*(.-)%s*$")
  cmd = lower(cmd or "")

  if cmd == "" then
    if ns.UI_Toggle then ns.UI_Toggle() end
  elseif cmd == "on" or cmd == "off" then
    s.enabled = (cmd == "on")
    Print("Scanner " .. (s.enabled and "|cff00ff00AN|r" or "|cffff0000AUS|r"))
    if ns.UI_Refresh then ns.UI_Refresh() end
  elseif cmd == "debug" then
    s.debug = not s.debug
    Print("Debug " .. (s.debug and "an" or "aus"))
  elseif cmd == "junk" and rest ~= "" then
    AddWord(s.extraJunk, rest, "Junk-Wort")
  elseif cmd == "kauf" and rest ~= "" then
    AddWord(s.extraIntent, rest, "Kaufwort")
  elseif cmd == "cd" then
    if rest:match("^%d+$") then
      s.cooldown = tonumber(rest)
      Print("Cooldown pro Spieler: " .. s.cooldown .. " s")
    else
      Print("Cooldown: ganze Zahl ab 0, z. B. /mmm cd 60")
    end
  elseif cmd == "reset" then
    FP.session = NewBucket()
    Print("Sitzungsstatistik zurückgesetzt.")
    if ns.UI_Refresh then ns.UI_Refresh() end
  elseif cmd == "werbung" then
    local m = FP:BuildAd(); Print("Vorschau: " .. (m or "–"))
  else
    Print("/mmm – Fenster | /mmm werbung (Vorschau) | /mmm on|off | /mmm debug | /mmm junk <wort> | /mmm kauf <wort> | /mmm cd <sek> | /mmm reset")
  end
end
