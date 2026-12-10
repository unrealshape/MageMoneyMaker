local _, ns = ...

local Messages = {}
ns.Messages = Messages

local format, gsub = string.format, string.gsub
local SendChat = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage

function Messages.Print(...)
  print("|cff66ccffMoneyMaker|r:", ...)
end

local function Escape(v)
  if type(v) == "string" then return (gsub(v, "|", "||")) end
  return v
end

-- recursion instead of a table: a debug line allocates no table per chat message
local function EscapeAll(n, v, ...)
  if n == 0 then return end
  return Escape(v), EscapeAll(n - 1, ...)
end

-- debug lines repeat foreign chat text, which must not bring its own colour or link codes
function Messages.Debug(...)
  if not ns.Settings.db.debug then return end
  Messages.Print("|cffaaaaaa[debug]|r", EscapeAll(select("#", ...), ...))
end

function Messages.Money(c)
  c = math.floor(c or 0)
  local neg = c < 0
  if neg then c = -c end
  local f = (C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString) or GetCoinTextureString
  local s = f and f(c) or format("%dg %ds %dc", c / 10000, (c / 100) % 100, c % 100)
  return neg and ("-" .. s) or s
end

-- The chat API rejects a single pipe, so user texts are sent with literal pipes. Chat messages
-- are limited to 255 bytes; never cut inside a UTF-8 sequence or an escaped pipe.
local function Clip(text)
  text = gsub(gsub(text, "||", "|"), "|", "||")
  if #text <= 255 then return text end
  local cut = 255
  while cut > 0 do
    local byte = text:byte(cut + 1)
    if byte < 128 or byte > 191 then break end
    cut = cut - 1
  end
  text = text:sub(1, cut)
  if #text:match("|*$") % 2 == 1 then text = text:sub(1, -2) end
  return text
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

-- outside a city the trade channel keeps a valid looking id but has no name
local TRADE_CHANNELS = { "Trade - City", "Handel - Stadt", "Trade", "Handel" }

local function FindChannel()
  for _, channel in ipairs(TRADE_CHANNELS) do
    local id, name = GetChannelName(channel)
    if id and id > 0 and name ~= nil then return id end
  end
end

-- must be called from a click: public chat requires a hardware event
function Messages:PostAd()
  if self.notMage then self.Print("Kein Magier: Werbung wird nicht gepostet.") return end
  if not ns.Settings.db.enabled then self.Print("Pausiert: Werbung wird nicht gepostet.") return end
  if ns.PortalLock:IsLocked() then self.Print("Portal in der Nähe: Werbung gesperrt.") return end
  local msg = self:BuildAd()
  if not msg then self.Print("Kein Service aktiv: nichts zu posten.") return end
  msg = Clip(msg)
  local id = FindChannel()
  if id then
    SendChat(msg, "CHANNEL", nil, id)
  else
    SendChat(msg, "YELL")
    self.Print("Kein Handelschannel gefunden: stattdessen geschrien.")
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

-- set for the session once the client refused an automatic whisper
local whispersBlocked = false

-- clicked: the whisper follows the mage's click, which the client still allows
local function Whisper(text, target, clicked)
  if not ns.Settings.db.enabled then return end
  if whispersBlocked and not clicked then return end
  text = text and text:match("^%s*(.-)%s*$")
  if text and text ~= "" and target then
    local ok, err = pcall(SendChat, Clip(text), "WHISPER", nil, target)
    if not ok then Messages.Debug("Flüstern fehlgeschlagen:", err) end
  end
end

function Messages:BlockWhispers()
  if whispersBlocked then return end
  whispersBlocked = true
  self.Print("Der Client blockiert automatisches Flüstern. Begrüßung und Abschied entfallen.")
end

function Messages:Greet(target, d, clicked)
  local s = ns.Settings.db
  Whisper(Fill(s.greetText, {
    name = Ambiguate(target, "none"),
    angebot = Offer(d),
    ziel = d.service and (s.german and "Wasser" or "Water") or (s.german and d.name or d.en),
    preis = self:PriceText(d.service and s.waterPrice or s.portalPrice) or "",
  }), target, clicked)
end

function Messages:AskCity(target, clicked)
  Whisper(ns.Settings.db.german and "Welche Stadt brauchst du?" or "Which city do you need?", target, clicked)
end

function Messages:Bye(target, name)
  if not target then return end
  local s = ns.Settings.db
  if s.sendBye then Whisper(Fill(s.byeText, { name = Ambiguate(name or target, "none") }), target) end
end
