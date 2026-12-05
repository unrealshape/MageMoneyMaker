local _, ns = ...

local Names = {}
ns.Names = Names

local find, byte = string.find, string.byte

local SPACE = 32

-- unit tokens built once so that roster scans allocate no tables or token strings
local PARTY, RAID = {}, {}
for i = 1, 4 do PARTY[i] = "party" .. i end
for i = 1, 40 do RAID[i] = "raid" .. i end

local function IsSecret(v)
  return issecretvalue and issecretvalue(v) or false
end

-- players have a first name and a surname; chat may deliver it with a hyphen or a space
function Names.Key(name)
  if not name or IsSecret(name) then return nil end
  if Ambiguate then name = Ambiguate(name, "none") end
  if find(name, "-", 1, true) then name = (name:gsub("-", " ")) end
  return name
end

-- what UnitName returns as two values, joined as the client writes a full name
function Names.Full(first, surname)
  if type(surname) == "string" and surname ~= "" then return first .. " " .. surname end
  return first
end

function Names.OfUnit(unit)
  if not unit then return nil end
  local first, surname = UnitName(unit)
  if not first or IsSecret(first) or IsSecret(surname) or first == UNKNOWNOBJECT then return nil end
  return Names.Full(first, surname)
end

-- keys are equal, or one has no surname and is the first word of the other
function Names.Same(a, b)
  if a == b then return true end
  if not a or not b then return false end
  local la, lb = #a, #b
  if la < lb then
    return find(b, a, 1, true) == 1 and byte(b, la + 1) == SPACE and not find(a, " ", 1, true)
  elseif lb < la then
    return find(a, b, 1, true) == 1 and byte(a, lb + 1) == SPACE and not find(b, " ", 1, true)
  end
  return false
end

local function Scan(key, prefix, count)
  for i = 1, count do
    if Names.Same(key, Names.OfUnit(prefix[i])) then return true end
  end
  return false
end

function Names.InGroup(name, guid)
  if not name or IsSecret(name) then return false end
  if guid and not IsSecret(guid) and C_PartyInfo and C_PartyInfo.IsGUIDInGroup
    and C_PartyInfo.IsGUIDInGroup(guid) then
    return true
  end
  if UnitInParty(name) or UnitInRaid(name) then return true end
  local key = Names.Key(name)
  if key ~= name and (UnitInParty(key) or UnitInRaid(key)) then return true end
  if not IsInGroup() then return false end
  local total = GetNumGroupMembers()
  if IsInRaid() then return Scan(key, RAID, total > 40 and 40 or total) end
  return Scan(key, PARTY, total > 5 and 4 or total - 1)
end
