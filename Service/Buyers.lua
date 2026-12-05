local _, ns = ...

local Buyers = {}
ns.Buyers = Buyers

local GetTime = GetTime
local Matcher, Availability, Messages = ns.Matcher, ns.Availability, ns.Messages

Buyers.PENDING_SECONDS = 300
-- an invite younger than this is still open; after it the normal chat path invites again
Buyers.INVITE_SECONDS = 60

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

-- a refused invite never reached the buyer, so answers must not count as answers to it;
-- returns the destination known so far
function Buyers:Forget(sender)
  if IsSecret(sender) or not sender then return nil end
  local key = Ambiguate(sender, "none")
  local entry = entries[key]
  entries[key] = nil
  return entry and entry.dest or nil
end

-- true when msg answered an open invite or came from a joined buyer: the caller must not
-- invite again, and the greeting for the newly named destination is already sent
function Buyers:Learn(sender, msg)
  if IsSecret(msg) or not msg or not self:Has(sender) then return false end
  local text = Matcher.Normalize(msg)
  -- "thanks for the port to org" names a city without asking for it
  if Matcher:Refusal(text) then return false end
  local entry = entries[Ambiguate(sender, "none")]
  local d = Matcher:ClearDestination(text, Availability.available)
  if not d or d == entry.dest then return false end
  -- "can i also get water" from a portal buyer still wants the portal first
  if d.service and entry.dest and not entry.dest.service then return false end
  local wasUnknown = not entry.dest
  entry.dest = d
  if self.onChange then self.onChange() end
  if not wasUnknown or not (entry.joined or GetTime() - entry.at < self.INVITE_SECONDS) then return false end
  if ns.Settings.db.whisperPrice and Availability:IsActive(d) then Messages:Greet(sender, d) end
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
