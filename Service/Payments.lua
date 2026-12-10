local _, ns = ...

local Payments = {}
ns.Payments = Payments

local GetTime = GetTime
local Names = ns.Names
local floor = math.floor

-- a payment from a player outside the group waits this long for them to join
Payments.PENDING_SECONDS = 300

-- session only, keyed by Names.Key; { name, amount, at, joined }
local entries = {}

local function IsSecret(v)
  return issecretvalue and issecretvalue(v) or false
end

-- the stored key, also when the name is spelled without or with a surname
local function Find(name)
  local key = Names.Key(name)
  if not key then return nil end
  if entries[key] then return key end
  for stored in pairs(entries) do
    if Names.Same(stored, key) then return stored end
  end
end

local function Expired(entry, now)
  return not entry.joined and now - entry.at >= Payments.PENDING_SECONDS
end

local function Changed()
  if Payments.onChange then ns.Safe(Payments.onChange) end
end

-- compact amount for the group list: "1g50s", "20s", "5c"
function Payments.Short(copper)
  copper = floor(copper or 0)
  local g, s, c = floor(copper / 10000), floor(copper / 100) % 100, copper % 100
  local text = (g > 0 and (g .. "g") or "") .. (s > 0 and (s .. "s") or "") .. (c > 0 and (c .. "c") or "")
  if text == "" then return "0c" end
  return text
end

function Payments:Amount(name)
  if not name or IsSecret(name) then return nil end
  local key = Find(name)
  local entry = key and entries[key]
  if not entry or Expired(entry, GetTime()) then return nil end
  return entry.amount
end

-- marks, the payment column and kick-unpaid only work for a mage with the scanner on
function Payments:Active()
  return not ns.Inviter.notMage and ns.Settings.db.enabled and true or false
end

-- the price text of the settings in copper: a plain number (also "1.5" / "1,5") is gold,
-- otherwise "Xg Ys Zc" in any combination; nil when the text cannot be read
function Payments.ParsePrice(raw)
  if type(raw) ~= "string" or IsSecret(raw) then return nil end
  raw = raw:match("^%s*(.-)%s*$"):lower()
  if raw == "" then return nil end
  local gold, fraction = raw:match("^(%d+)[,.]?(%d*)$")
  if gold then
    local copper = tonumber(gold) * 10000
    if fraction ~= "" then copper = copper + floor(tonumber("0." .. fraction) * 10000 + 0.5) end
    return copper
  end
  local copper, rest = 0, raw
  local factor = { g = 10000, s = 100, c = 1 }
  local seen = false
  while rest ~= "" do
    local n, unit, after = rest:match("^(%d+)%s*([gsc])%s*(.*)$")
    if not n then return nil end
    copper, rest, seen = copper + tonumber(n) * factor[unit], after, true
  end
  return seen and copper or nil
end

-- copper a member has to pay: the price of the destination they asked for, the portal price
-- when it is unknown; nil when the price text cannot be read
function Payments:Required(name)
  local s = ns.Settings.db
  local d = ns.Buyers:Dest(name)
  return self.ParsePrice(d and d.service and s.waterPrice or s.portalPrice)
end

-- "paid" | "partial" | "unpaid", the amount received (or nil) and the required copper (or nil);
-- without a readable price any positive amount counts as paid
function Payments:Status(name)
  local amount = self:Amount(name)
  if not amount or amount <= 0 then return "unpaid", amount, nil end
  local required = self:Required(name)
  if required and amount < required then return "partial", amount, required end
  return "paid", amount, required
end

-- readable other members and those of them who paid in full
function Payments:Summary()
  local paid, members = 0, 0
  for _, member in ipairs(ns.Group:Members()) do
    if member.name then
      members = members + 1
      if self:Status(member.name) == "paid" then paid = paid + 1 end
    end
  end
  return paid, members
end

-- readable members without a full payment (partial counts as unpaid), in roster order
function Payments:Unpaid()
  local result = {}
  for _, member in ipairs(ns.Group:Members()) do
    if member.name and self:Status(member.name) ~= "paid" then
      result[#result + 1] = { name = member.name, unit = member.unit }
    end
  end
  return result
end

function Payments:Record(name, copper)
  if not name or IsSecret(name) or IsSecret(copper) or type(copper) ~= "number" or copper <= 0 then return end
  local now = GetTime()
  local key = Find(name)
  local entry = key and entries[key]
  if entry and not Expired(entry, now) then
    entry.amount = entry.amount + copper
  else
    if key then entries[key] = nil end
    key = Names.Key(name)
    if not key then return end
    entries[key] = { name = name, amount = copper, at = now, joined = Names.InGroup(name) }
  end
  local paid, members = self:Summary()
  local line = "Gold von " .. name .. " erhalten (" .. ns.Messages.Money(copper) .. ") – bezahlt "
    .. paid .. "/" .. members
  local status, amount, required = self:Status(name)
  if status == "partial" then
    line = line .. " – Teilzahlung (" .. ns.Messages.Money(amount) .. "/" .. ns.Messages.Money(required) .. ")"
  end
  ns.Messages.Print(line)
  Changed()
end

-- called when the portal lock ends: whoever stays pays again for the next portal; payments
-- of players who have not joined yet are kept for them
function Payments:Reset()
  for key, entry in pairs(entries) do
    if entry.joined then entries[key] = nil end
  end
  Changed()
end

-- the roster handler refreshes the views itself
function Payments:OnRoster()
  local now = GetTime()
  for key, entry in pairs(entries) do
    if Expired(entry, now) then
      entries[key] = nil
    elseif Names.InGroup(key) then
      entry.joined = true
    elseif entry.joined then
      entries[key] = nil
    end
  end
end

function Payments:Purge()
  local now = GetTime()
  for key, entry in pairs(entries) do
    if Expired(entry, now) then entries[key] = nil end
  end
end
