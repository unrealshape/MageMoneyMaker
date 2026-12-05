local ADDON, ns = ...
local FP = {}
ns.FP = FP
_G.MageMoneyMaker = FP

local lower = string.lower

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

local Inviter, Trade, Merchant = ns.Inviter, ns.Trade, ns.Merchant

function FP:BuildAd() return ns.Messages:BuildAd() end
function FP:PostAd() ns.Messages:PostAd() end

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

f:SetScript("OnEvent", function(_, event, ...)
  if Inviter.CHANNEL_OF[event] then
    return Inviter:OnChat(event, ...)
  end

  if event == "ADDON_LOADED" then
    if ... ~= ADDON then return end
    ns.Settings:Load()
    ns.Stats:Load()
    FP:BuildLists()

  elseif event == "PLAYER_LOGIN" then
    Inviter:Start()
    Merchant:Start()
    RefreshAvailability()
    if ns.UI_Create then ns.UI_Create() end
    Print("geladen. |cffffff00/mmm|r öffnet das Fenster. Scanner ist "
      .. (ns.Settings.db.enabled and "|cff00ff00AN|r" or "|cffff0000AUS|r") .. ".")

  elseif event == "SPELLS_CHANGED" then
    RefreshAvailability()
    if ns.UI_Refresh then ns.UI_Refresh() end

  elseif event == "TRADE_SHOW" then
    Trade:Open()
  elseif event == "TRADE_MONEY_CHANGED" or event == "TRADE_ACCEPT_UPDATE" then
    Trade:UpdateMoney()
  elseif event == "UI_INFO_MESSAGE" then
    local _, msg = ...
    if IsSecret(msg) then return end
    if msg == ERR_TRADE_COMPLETE then
      Trade:Complete()
    elseif msg == ERR_TRADE_CANCELLED then
      Trade:Cancel()
    end

  elseif event == "PLAYER_MONEY" then
    Merchant:OnMoney()

  elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
    local unit, _, spellID = ...
    if unit ~= "player" or IsSecret(spellID) then return end
    if Availability:PortalBySpell(spellID) then ns.Stats:Add("portals", 1) end

  elseif event == "GROUP_ROSTER_UPDATE" then
    Inviter:OnRoster()
  end
end)

for e in pairs(Inviter.CHANNEL_OF) do f:RegisterEvent(e) end
for _, e in ipairs({
  "ADDON_LOADED", "PLAYER_LOGIN", "SPELLS_CHANGED",
  "TRADE_SHOW", "TRADE_MONEY_CHANGED", "TRADE_ACCEPT_UPDATE", "UI_INFO_MESSAGE",
  "PLAYER_MONEY", "GROUP_ROSTER_UPDATE",
}) do f:RegisterEvent(e) end
f:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")

-- keeps the cooldown list small
C_Timer.NewTicker(300, function() Inviter:Purge() end)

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
