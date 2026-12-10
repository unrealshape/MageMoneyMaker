local _, ns = ...

local Buyers = {}
ns.Buyers = Buyers

local GetTime = GetTime
local Matcher, Availability, Messages, Names = ns.Matcher, ns.Availability, ns.Messages, ns.Names

Buyers.PENDING_SECONDS = 300
-- an invite younger than this is still open; after it the normal chat path invites again
Buyers.INVITE_SECONDS = 60

-- session only, keyed by Names.Key so every spelling of a sender matches the roster name
local entries = {}

local function IsSecret(v)
  return issecretvalue and issecretvalue(v) or false
end

function Buyers.DestLabel(d)
  if not d then return "?" end
  if d.service then return "Wasser" end
  return d.name
end

-- the stored key, also when the sender is spelled without or with a surname
local function Find(name)
  local key = Names.Key(name)
  if not key then return nil end
  if entries[key] then return key end
  for stored in pairs(entries) do
    if Names.Same(stored, key) then return stored end
  end
end

-- an invite without a destination keeps the one already known; returns what is stored
function Buyers:Remember(sender, d, msg)
  local key = Find(sender) or Names.Key(sender)
  if not key then return nil end
  local old = entries[key]
  local dest = d or (old and old.dest) or false
  entries[key] = { dest = dest, at = GetTime(), joined = false, sender = sender, msg = msg }
  return dest or nil
end

function Buyers:Has(sender)
  return Find(sender) ~= nil
end

-- invites that may still be accepted and so will take a group slot; except is the Names.Key
-- of the buyer about to be invited
function Buyers:PendingCount(except)
  local now, n = GetTime(), 0
  for key, entry in pairs(entries) do
    if key ~= except and not entry.joined and now - entry.at < self.INVITE_SECONDS then n = n + 1 end
  end
  return n
end

-- sender, destination and message of an invite that has not been accepted
function Buyers:Open(name)
  local key = Find(name)
  local entry = key and entries[key]
  if not entry or entry.joined then return nil end
  return entry.sender, entry.dest or nil, entry.msg
end

-- read-only: the destination a buyer asked for, also after joining; nil when unknown
function Buyers:Dest(name)
  if not name or IsSecret(name) then return nil end
  local key = Find(name)
  local entry = key and entries[key]
  return entry and entry.dest or nil
end

-- a refused invite never reached the buyer, so answers must not count as answers to it;
-- returns the destination known so far
function Buyers:Forget(sender)
  local key = Find(sender)
  if not key then return nil end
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
  local entry = entries[Find(sender)]
  local d = Matcher:ClearDestination(text, Availability.available)
  if not d or d == entry.dest then return false end
  -- "can i also get water" from a portal buyer still wants the portal first
  if d.service and entry.dest and not entry.dest.service then return false end
  local wasUnknown = not entry.dest
  entry.dest = d
  if self.onChange then ns.Safe(self.onChange) end
  if not wasUnknown or not (entry.joined or GetTime() - entry.at < self.INVITE_SECONDS) then return false end
  if ns.Settings.db.whisperPrice and Availability:IsActive(d) then Messages:Greet(sender, d) end
  return true
end

function Buyers:Label(name)
  local key = Find(name)
  local entry = key and entries[key]
  if entry then return Buyers.DestLabel(entry.dest) end
end

function Buyers:OnRoster()
  for key, entry in pairs(entries) do
    if Names.InGroup(key) then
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
    if not entry.joined and now - entry.at > self.PENDING_SECONDS then
      -- a roster event may have been missed
      if Names.InGroup(key) then entry.joined = true else entries[key] = nil end
    end
  end
end
