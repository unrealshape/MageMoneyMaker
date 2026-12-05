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

function Commands:Run(input)
  local s = ns.Settings.db
  local cmd, rest = (input or ""):match("^%s*(%S*)%s*(.-)%s*$")
  cmd = lower(cmd or "")

  if cmd == "" then
    if self.onToggle then self.onToggle() end
  elseif cmd == "on" or cmd == "off" then
    s.enabled = (cmd == "on")
    Print("Scanner " .. (s.enabled and "|cff00ff00AN|r" or "|cffff0000AUS|r"))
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
    Print("/mmm – Fenster | /mmm werbung (Vorschau) | /mmm on|off | /mmm leiste | /mmm debug | /mmm junk <wort> | /mmm kauf <wort> | /mmm cd <sek> | /mmm reset")
  end
end

SLASH_MAGEMONEYMAKER1 = "/mmm"
SLASH_MAGEMONEYMAKER2 = "/magemoneymaker"
SlashCmdList.MAGEMONEYMAKER = function(input) Commands:Run(input) end
