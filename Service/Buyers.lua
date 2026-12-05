local _, ns = ...

local Buyers = {}
ns.Buyers = Buyers

local GetTime = GetTime
local Matcher, Availability = ns.Matcher, ns.Availability

Buyers.PENDING_SECONDS = 300

-- session only, keyed by Ambiguate(name, "none") so chat senders match roster names
local entries = {}

local function IsSecret(v)
  return issecretvalue and issecretvalue(v) or false
end

function Buyers.DestLabel(d)
  if not d then return "?" end
  if d.service then return "Wasser" end
  return d.name
end

-- an invite without a destination keeps the one already known; returns what is stored
function Buyers:Remember(sender, d)
  local key = Ambiguate(sender, "none")
  local old = entries[key]
  local dest = d or (old and old.dest) or false
  entries[key] = { dest = dest, at = GetTime(), joined = false }
  return dest or nil
end

function Buyers:Has(sender)
  if IsSecret(sender) or not sender then return false end
  return entries[Ambiguate(sender, "none")] ~= nil
end

function Buyers:Learn(sender, msg)
  if IsSecret(msg) or not msg or not self:Has(sender) then return false end
  local entry = entries[Ambiguate(sender, "none")]
  local d = Matcher:ClearDestination(Matcher.Normalize(msg), Availability.available)
  if not d or d == entry.dest then return false end
  entry.dest = d
  if self.onChange then self.onChange() end
  return true
end

function Buyers:Label(name)
  if IsSecret(name) or not name then return nil end
  local entry = entries[Ambiguate(name, "none")]
  if entry then return Buyers.DestLabel(entry.dest) end
end

function Buyers:OnRoster()
  for key, entry in pairs(entries) do
    if UnitInParty(key) or UnitInRaid(key) then
      entry.joined = true
    elseif entry.joined then
      entries[key] = nil
    end
  end
end

-- invites that were never accepted would otherwise stay for the whole session
function Buyers:Purge()
  local now = GetTime()
  for key, entry in pairs(entries) do
    if not entry.joined and now - entry.at > self.PENDING_SECONDS then entries[key] = nil end
  end
end
