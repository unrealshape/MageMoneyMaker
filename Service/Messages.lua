local _, ns = ...

local Messages = {}
ns.Messages = Messages

local format = string.format
local SendChat = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage

function Messages.Print(...)
  print("|cff66ccffMoneyMaker|r:", ...)
end

function Messages.Debug(...)
  if ns.Settings.db.debug then Messages.Print("|cffaaaaaa[debug]|r", ...) end
end

function Messages.Money(c)
  c = math.floor(c or 0)
  local neg = c < 0
  if neg then c = -c end
  local f = (C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString) or GetCoinTextureString
  local s = f and f(c) or format("%dg %ds %dc", c / 10000, (c / 100) % 100, c % 100)
  return neg and ("-" .. s) or s
end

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

function Messages:PriceText(raw)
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
  for _, d in ipairs(ns.Destinations.list) do
    if ns.Availability.available[d.key] and (d.service and true or false) == services
      and ns.Availability:IsActive(d) then
      t[#t + 1] = ns.Settings.db.german and d.name or d.en
    end
  end
  return t
end

function Messages:BuildAd()
  local s = ns.Settings.db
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
    .. (de and " // Flüstere 'inv' für sofortige Einladung!" or " // Whisper 'inv' for instant invite!")
end

local function FindChannel()
  for _, name in ipairs({ "Trade", "Handel", "Trade - City", "Handel - Stadt" }) do
    local id = GetChannelName(name)
    if id and id > 0 then return id end
  end
end

-- must be called from a click: public chat requires a hardware event
function Messages:PostAd()
  if not ns.Settings.db.enabled then self.Print("Pausiert – Werbung wird nicht gepostet.") return end
  local msg = self:BuildAd()
  if not msg then self.Print("Kein Service aktiv – nichts zu posten.") return end
  msg = Clip(msg)
  local id = FindChannel()
  if id then
    SendChat(msg, "CHANNEL", nil, id)
  else
    SendChat(msg, "YELL")
    self.Print("Kein Handelschannel gefunden – stattdessen geschrien.")
  end
end

local function Fill(template, vars)
  return (template or ""):gsub("{(%w+)}", function(k) return vars[k] or ("{" .. k .. "}") end)
end

local function Offer(d)
  local s = ns.Settings.db
  local de = s.german
  if d.service then
    local wp = Messages:PriceText(s.waterPrice)
    return (de and "Wasser: " or "Water: ") .. (wp and (wp .. (de and " pro Stack" or " per stack")) or (de and "Trinkgeld" or "tips"))
  end
  local pp = Messages:PriceText(s.portalPrice)
  return (de and ("Portal nach " .. d.name) or ("Portal to " .. d.en)) .. ": " .. (pp or (de and "Trinkgeld" or "tips"))
end

local function Whisper(text, target)
  if not ns.Settings.db.enabled then return end
  text = text and text:match("^%s*(.-)%s*$")
  if text and text ~= "" and target then
    local ok, err = pcall(SendChat, Clip(text), "WHISPER", nil, target)
    if not ok then Messages.Debug("Flüstern fehlgeschlagen:", err) end
  end
end

function Messages:Greet(target, d)
  local s = ns.Settings.db
  Whisper(Fill(s.greetText, {
    name = Ambiguate(target, "none"),
    angebot = Offer(d),
    ziel = d.service and (s.german and "Wasser" or "Water") or (s.german and d.name or d.en),
    preis = self:PriceText(d.service and s.waterPrice or s.portalPrice) or "",
  }), target)
end

function Messages:AskCity(target)
  Whisper(ns.Settings.db.german and "Welche Stadt brauchst du?" or "Which city do you need?", target)
end

function Messages:Bye(target)
  if not target then return end
  local s = ns.Settings.db
  if s.sendBye then Whisper(Fill(s.byeText, { name = Ambiguate(target, "none") }), target) end
end
