local _, ns = ...

local Commands = {}
ns.Commands = Commands

local lower = string.lower
local Print = ns.Messages.Print

-- stored in the same form as chat text, otherwise the word could never match
local function AddWord(list, input, label)
  local word = ns.Matcher.Normalize(input):match("^%s*(.-)%s*$")
  if word == "" then Print("kein gültiges Wort") return end
  for _, other in ipairs(list) do
    if other == word then Print("bereits vorhanden: " .. word) return end
  end
  table.insert(list, word)
  ns.Matcher:Rebuild(ns.Settings.db.extraIntent, ns.Settings.db.extraJunk)
  Print(label .. " hinzugefügt: " .. word)
end

local function IsSecret(v)
  return issecretvalue and issecretvalue(v) or false
end

local MISSING = "|cffff0000FEHLT|r"
local MAX_COOLDOWN = 3600

-- Functions other layers look up, in the order they try them. Group and Availability keep
-- their lists next to their lookups; the others are listed here. A chain is consulted one
-- function after the other, so every present one counts.
local CAPABILITIES = {
  { label = "Einladen", names = { "C_PartyInfo.InviteUnit", "InviteUnit" } },
  { label = "Chat", names = { "C_ChatInfo.SendChatMessage", "SendChatMessage" } },
  { label = "Entfernen", names = ns.Group.KICK_FUNCTIONS },
  { label = "Verlassen", names = ns.Group.LEAVE_FUNCTIONS },
  { label = "Schlachtzug", names = { "C_PartyInfo.ConvertToRaid" } },
  { label = "Ambiguate", names = { "Ambiguate" } },
  { label = "C_Timer", names = { "C_Timer.NewTicker" } },
  { label = "C_Timer.After", names = { "C_Timer.After" } },
  { label = "hooksecurefunc", names = { "hooksecurefunc" } },
  { label = "BuyMerchantItem", names = { "BuyMerchantItem" } },
  { label = "Händlerpreis", names = { "C_MerchantFrame.GetItemInfo", "GetMerchantItemInfo" }, chain = true },
  { label = "Händler-ID", names = { "GetMerchantItemID" } },
  { label = "Itemzahl", names = { "C_Item.GetItemCount", "GetItemCount" } },
  { label = "Zauber", names = ns.Availability.SPELL_FUNCTIONS, chain = true },
  { label = "Raid-Markierung", names = ns.RaidMarks.FUNCTIONS, chain = true,
    refused = function() return ns.RaidMarks:Blocked() end },
}

-- the same names as Messages tries when it posts the advert
local TRADE_CHANNELS = { "Trade", "Handel", "Trade - City", "Handel - Stadt" }

-- "C_PartyInfo.InviteUnit" -> the function, or nil when the client lacks it
local function Lookup(name)
  local library, field = name:match("^(.-)%.(.+)$")
  if not library then return _G[name] end
  local holder = _G[library]
  if type(holder) ~= "table" then return nil end
  return holder[field]
end

local function Resolved(capability)
  if capability.refused and capability.refused() then return "abgelehnt" end
  local found = {}
  for _, name in ipairs(capability.names) do
    if type(Lookup(name)) == "function" then
      found[#found + 1] = name
      if not capability.chain then break end
    end
  end
  return #found > 0 and table.concat(found, ", ") or MISSING
end

-- joined channels only: the client answers 0 for every name it does not know
local function TradeChannel()
  if type(GetChannelName) ~= "function" then return nil end
  for _, name in ipairs(TRADE_CHANNELS) do
    local called, id, found = pcall(GetChannelName, name)
    if called and not IsSecret(id) and not IsSecret(found)
      and type(id) == "number" and id > 0 and type(found) == "string" and found ~= "" then
      return id .. " " .. found
    end
  end
end

local function SpellState(id)
  return id .. (ns.Availability:KnowsSpell(id) and " erlernt" or " nicht erlernt")
end

local function SpellStates(d)
  if not d.service then return SpellState(d.portal) end
  local states = {}
  for _, id in ipairs(d.spells) do states[#states + 1] = SpellState(id) end
  return table.concat(states, ", ")
end

local function Sources()
  local active = {}
  for _, key in pairs(ns.Inviter.CHANNEL_OF) do
    if ns.Settings.db.channels[key] then active[#active + 1] = key end
  end
  table.sort(active)
  return #active > 0 and table.concat(active, ", ") or "keine"
end

-- read-only: asks the client what it has and prints it, nothing is sent or stored
function Commands:SelfCheck()
  local lines = {}
  local function Add(label, value) lines[#lines + 1] = { label = label, value = value } end

  for _, capability in ipairs(CAPABILITIES) do
    Add(capability.label, Resolved(capability))
  end
  Add("issecretvalue", type(issecretvalue) == "function" and "vorhanden" or "nicht vorhanden")
  Add("ERR_TRADE_COMPLETE", type(ERR_TRADE_COMPLETE) == "string" and "vorhanden" or MISSING)
  Add("Handelschannel", TradeChannel() or "keiner")
  Add("Positionsquelle", ns.PortalLock:Source())
  for _, d in ipairs(ns.Destinations.list) do
    Add(d.name, SpellStates(d))
  end
  local scanner = ns.Settings.db.enabled and "AN" or "AUS"
  if ns.Inviter.notMage then scanner = "Kein Magier (inaktiv)" end
  Add("Scanner", scanner)
  Add("Quellen", Sources())
  local missing = ns.Events.missing
  if #missing == 0 then
    Add("Ereignisse", "alle registriert")
  else
    Add("Ereignisse fehlen", table.concat(missing, ", "))
  end

  Print("Selbstprüfung (nur lesen)")
  for _, line in ipairs(lines) do Print(line.label .. ": " .. line.value) end
  return lines
end

function Commands:Run(input)
  local s = ns.Settings.db
  local cmd, rest = (input or ""):match("^%s*(%S*)%s*(.-)%s*$")
  cmd = lower(cmd or "")

  if cmd == "" then
    if self.onToggle then self.onToggle() end
  elseif cmd == "on" or cmd == "off" then
    s.enabled = (cmd == "on")
    if s.enabled and ns.Inviter.notMage then
      Print("Kein Magier: Einstellung gespeichert, Scanner bleibt auf diesem Charakter inaktiv.")
    else
      Print("Scanner " .. (s.enabled and "|cff00ff00AN|r" or "|cffff0000AUS|r"))
    end
    ns.Events:Changed()
  elseif cmd == "leiste" then
    s.barShown = not s.barShown
    Print("Mini-Leiste " .. (s.barShown and "eingeblendet." or "ausgeblendet."))
    ns.Events:Changed()
  elseif cmd == "debug" then
    s.debug = not s.debug
    Print("Debug " .. (s.debug and "an" or "aus"))
  elseif cmd == "junk" and rest ~= "" then
    AddWord(s.extraJunk, rest, "Junk-Wort")
  elseif cmd == "kauf" and rest ~= "" then
    AddWord(s.extraIntent, rest, "Kaufwort")
  elseif cmd == "cd" then
    local seconds = rest:match("^%d+$") and tonumber(rest)
    if seconds and seconds > MAX_COOLDOWN then
      Print("Cooldown: höchstens " .. MAX_COOLDOWN .. " s")
    elseif seconds then
      s.cooldown = seconds
      Print("Cooldown pro Spieler: " .. s.cooldown .. " s")
    else
      Print("Cooldown: ganze Zahl ab 0, z. B. /mmm cd 60")
    end
  elseif cmd == "reset" then
    ns.Stats:ResetSession()
    Print("Sitzungsstatistik zurückgesetzt.")
  elseif cmd == "werbung" then
    local m = ns.Messages:BuildAd(); Print("Vorschau: " .. (m or "-"))
  elseif cmd == "check" then
    self:SelfCheck()
  else
    Print("/mmm - Fenster | /mmm werbung (Vorschau) | /mmm on|off | /mmm leiste | /mmm debug | /mmm junk <wort> | /mmm kauf <wort> | /mmm cd <sek> | /mmm reset | /mmm check (Selbstprüfung)")
  end
end

SLASH_MAGEMONEYMAKER1 = "/mmm"
SLASH_MAGEMONEYMAKER2 = "/magemoneymaker"
SlashCmdList.MAGEMONEYMAKER = function(input) Commands:Run(input) end
