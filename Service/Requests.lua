local _, ns = ...

local Requests = {}
ns.Requests = Requests

local GetTime = GetTime

Requests.MAX = 5
Requests.TTL = 120

-- session only, newest first
local list = {}

local function Remove(sender)
  for i = 1, #list do
    if list[i].sender == sender then
      table.remove(list, i)
      return true
    end
  end
  return false
end

local function Changed()
  if Requests.onChange then Requests.onChange() end
end

-- the destination lets a later click greet with the price instead of asking for the city
function Requests:Add(sender, msg, d)
  local short = Ambiguate(sender, "none")
  if UnitInParty(short) or UnitInRaid(short) then return end
  Remove(sender)
  table.insert(list, 1, { sender = sender, name = short, text = msg, at = GetTime(), dest = d })
  list[self.MAX + 1] = nil
  Changed()
end

function Requests:Dest(sender)
  for i = 1, #list do
    if list[i].sender == sender then return list[i].dest end
  end
end

-- never calls onChange: views read the list while refreshing
function Requests:Expire()
  local enabled, now = ns.Settings.db.enabled, GetTime()
  local removed = false
  for i = #list, 1, -1 do
    if not enabled or now - list[i].at >= self.TTL then
      table.remove(list, i)
      removed = true
    end
  end
  return removed
end

function Requests:List()
  self:Expire()
  return list
end

function Requests:Count()
  return #self:List()
end

function Requests:Dismiss(sender)
  if Remove(sender) then Changed() end
end

-- never calls onChange: the roster handler refreshes the views right after
function Requests:OnRoster()
  local removed = false
  for i = #list, 1, -1 do
    local name = list[i].name
    if UnitInParty(name) or UnitInRaid(name) then
      table.remove(list, i)
      removed = true
    end
  end
  return removed
end
