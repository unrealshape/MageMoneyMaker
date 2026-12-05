local ADDON, ns = ...
local FP = {}
ns.FP = FP
_G.MageMoneyMaker = FP

local lower = string.lower
local GetTime, GetMoney = GetTime, GetMoney

FP.DEST = ns.Destinations.list

local Print, Debug = ns.Messages.Print, ns.Messages.Debug
FP.Money = ns.Messages.Money

local function IsSecret(v)
  return issecretvalue and issecretvalue(v) or false
end

function FP:Bucket(which) return ns.Stats:Bucket(which) end

ns.Stats.onChange = function()
  if ns.UI_Refresh then ns.UI_Refresh() end
end

local Matcher, Availability = ns.Matcher, ns.Availability

function FP:BuildLists()
  Matcher:Rebuild(ns.Settings.db.extraIntent, ns.Settings.db.extraJunk)
end

local recent = {}
local playerName

local InviteFn = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit

local function CanInvite()
  if IsInGroup() then
    if not (UnitIsGroupLeader("player") or UnitIsGroupAssistant("player")) then return false, "kein Leiter" end
    local n = GetNumGroupMembers()
    if not IsInRaid() and n >= 5 then
      if ns.Settings.db.autoRaid and C_PartyInfo and C_PartyInfo.ConvertToRaid then
        C_PartyInfo.ConvertToRaid()
        return true
      end
      return false, "Gruppe voll"
    end
    if IsInRaid() and n >= 40 then return false, "Schlachtzug voll" end
  end
  return true
end

local EVENT_CHANNEL = {
  CHAT_MSG_CHANNEL = "CHANNEL",
  CHAT_MSG_SAY     = "SAY",
  CHAT_MSG_YELL    = "YELL",
  CHAT_MSG_WHISPER = "WHISPER",
}

local function OnChat(event, msg, sender)
  local s = ns.Settings.db
  if not s.enabled or not s.channels[EVENT_CHANNEL[event]] then return end
  if IsSecret(msg) or IsSecret(sender) then return end
  if not msg or not sender or sender == "" then return end

  local short = Ambiguate(sender, "none")
  if short == playerName then return end

  local now = GetTime()
  local last = recent[sender]
  if last and now - last < s.cooldown then return end

  local text = Matcher.Normalize(msg)

  local junk = Matcher:Junk(text)
  if junk then Debug("ignoriert (Junk '" .. junk .. "'):", msg) return end

  if not (event == "CHAT_MSG_WHISPER" and s.whisperLoose) and not Matcher:Intent(text) then
    return
  end

  local d = Matcher:Destination(text, Availability.available)
  if not d then return end
  -- "water and port tb" can still be served with water when the portal cannot
  if not Availability:IsActive(d) then
    local service = Matcher:Service(text, Availability.available)
    if service and Availability:IsActive(service) then d = service end
  end
  if not Availability:IsActive(d) then Debug("Ziel " .. d.name .. " aus" .. (Availability.known[d.key] and "" or " (nicht erlernt)") .. ":", msg) return end
  if UnitInParty(short) or UnitInRaid(short) then return end

  local ok, why = CanInvite()
  if not ok then Debug("nicht eingeladen (" .. why .. "):", short) return end

  recent[sender] = now
  InviteFn(sender)
  Debug("eingeladen:", short, "->", d.name)
  if s.whisperPrice then ns.Messages:Greet(sender, d) end
end

function FP:BuildAd() return ns.Messages:BuildAd() end
function FP:PostAd() ns.Messages:PostAd() end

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
  local runes = ns.Destinations.runes
  if id ~= runes.portal and id ~= runes.teleport then return end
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
    ns.Stats:Add("spent", paid)
    ns.Stats:Add("runesBought", buy.qty)
  end
end

-- UI.lua still reads the state from the destination entries
local function RefreshAvailability()
  local learned = Availability:Refresh()
  for _, d in ipairs(FP.DEST) do
    d.available, d.known = Availability.available[d.key], Availability.known[d.key]
  end
  for _, d in ipairs(learned or {}) do
    local off = ns.Settings.db.dest[d.key] == false
    Print("Neu gelernt: " .. d.name
      .. (off and " – bleibt aus (von Hand ausgeschaltet)." or " – Einladungen dafür sind jetzt aktiv."))
  end
end

function FP:IsDestActive(d) return Availability:IsActive(d) end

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
    ns.Settings:Load()
    ns.Stats:Load()
    FP:BuildLists()

  elseif event == "PLAYER_LOGIN" then
    playerName = UnitName("player")
    lastMoney = GetMoney()
    RefreshAvailability()
    if BuyMerchantItem then hooksecurefunc("BuyMerchantItem", OnBuyMerchantItem) end
    lastGroupSize = IsInGroup() and GetNumGroupMembers() or 0
    loggedIn = true
    if ns.UI_Create then ns.UI_Create() end
    Print("geladen. |cffffff00/mmm|r öffnet das Fenster. Scanner ist "
      .. (ns.Settings.db.enabled and "|cff00ff00AN|r" or "|cffff0000AUS|r") .. ".")

  elseif event == "SPELLS_CHANGED" then
    RefreshAvailability()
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
        ns.Stats:Add("income", tradeMoney)
        ns.Stats:Add("trades", 1)
        ns.Messages:Bye(tradePartner)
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
    if Availability:PortalBySpell(spellID) then ns.Stats:Add("portals", 1) end

  elseif event == "GROUP_ROSTER_UPDATE" then
    local n = IsInGroup() and GetNumGroupMembers() or 0
    if loggedIn and n > lastGroupSize and ns.Settings.db.joinSound then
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
    if now - t > math.max(600, ns.Settings.db.cooldown) then recent[k] = nil end
  end
end)

-- stored in the same form as chat text, otherwise the word could never match
local function AddWord(list, input, label)
  local word = Matcher.Normalize(input):match("^%s*(.-)%s*$")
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
  local s = ns.Settings.db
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
    ns.Stats:ResetSession()
    Print("Sitzungsstatistik zurückgesetzt.")
  elseif cmd == "werbung" then
    local m = ns.Messages:BuildAd(); Print("Vorschau: " .. (m or "–"))
  else
    Print("/mmm – Fenster | /mmm werbung (Vorschau) | /mmm on|off | /mmm debug | /mmm junk <wort> | /mmm kauf <wort> | /mmm cd <sek> | /mmm reset")
  end
end
