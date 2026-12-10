local _, ns = ...

local RaidMarks = {}
ns.RaidMarks = RaidMarks

local Names = ns.Names

RaidMarks.ICONS = 8
-- for the self check
RaidMarks.FUNCTIONS = { "SetRaidTarget", "GetRaidTargetIndex" }

-- an icon set a moment ago may not be readable yet; within this window it is not set again
RaidMarks.SETTLE_SECONDS = 2

local GetTime = GetTime

-- session only: Names.Key -> { icon, at, lost } for icons this addon put on a member; lost is set
-- once somebody else changed or removed that icon, which this addon then leaves alone
local assigned = {}
-- set for the session once the client refused a mark
local blocked = false

local function IsSecret(v)
  return issecretvalue and issecretvalue(v) or false
end

-- known: the icon could be read; a unit whose icon is unknown is left alone
local function Index(unit)
  local ok, icon = pcall(GetRaidTargetIndex, unit)
  if not ok or IsSecret(icon) then return false end
  if type(icon) ~= "number" or icon <= 0 then icon = nil end
  return true, icon
end

function RaidMarks:Available()
  return not blocked and type(SetRaidTarget) == "function" and type(GetRaidTargetIndex) == "function"
end

-- for the self check: the client refused a mark this session
function RaidMarks:Blocked()
  return blocked
end

function RaidMarks:CanMark()
  if not IsInGroup() then return false end
  if IsInRaid() then
    return (UnitIsGroupLeader("player") or UnitIsGroupAssistant("player")) and true or false
  end
  return UnitIsGroupLeader("player") and true or false
end

function RaidMarks:Block()
  wipe(assigned)
  if blocked then return end
  blocked = true
  ns.Messages.Print("Raid-Markierungen vom Client abgelehnt: bleiben für diese Sitzung aus.")
end

function RaidMarks:IconFor(name)
  local key = Names.Key(name)
  if not key then return nil end
  local mark = assigned[key]
  if not mark then
    for stored, m in pairs(assigned) do
      if Names.Same(stored, key) then mark = m break end
    end
  end
  if mark and not mark.lost then return mark.icon end
end

-- the client toggles an icon off when it is set on a unit that already carries it, so an icon
-- is only set where it is missing
local function Set(unit, icon)
  local ok = pcall(SetRaidTarget, unit, icon)
  if not ok then RaidMarks:Block() end
  return ok
end

local function Settled(mark, now)
  return now - mark.at >= RaidMarks.SETTLE_SECONDS
end

-- takes back every icon this addon set that is still where it put it; false when refused
local function ClearAll(unitOf)
  for key, mark in pairs(assigned) do
    local unit = unitOf[key]
    if unit and not mark.lost then
      local known, current = Index(unit)
      if known and current == mark.icon and not Set(unit, 0) then return false end
    end
  end
  wipe(assigned)
  return true
end

function RaidMarks:Sync()
  if not self:Available() then
    wipe(assigned)
    return
  end
  if not self:CanMark() then
    -- without the rights the icons cannot be taken back either
    wipe(assigned)
    return
  end
  local now = GetTime()
  local unitOf = {}
  for _, member in ipairs(ns.Group:Members()) do
    local key = member.name and Names.Key(member.name)
    if key then unitOf[key] = member.unit end
  end
  if not ns.Payments:Active() then
    ClearAll(unitOf)
    return
  end

  local unpaid = ns.Payments:Unpaid()
  local wanted = {}
  for _, entry in ipairs(unpaid) do
    local key = Names.Key(entry.name)
    if key then wanted[key] = true end
  end

  -- 1. what the units carry now: an icon this addon did not put there is foreign; an icon of
  -- ours that somebody changed or removed is lost and never set again
  local used, foreign, unknown = {}, {}, {}
  local function Look(unit, key)
    local known, current = Index(unit)
    if not known then
      if key then unknown[key] = true end
      return
    end
    local mark = key and assigned[key]
    if mark and not mark.lost and current ~= mark.icon and Settled(mark, now) then mark.lost = true end
    if current and not (mark and not mark.lost and current == mark.icon) then
      used[current] = true
      if key then foreign[key] = true end
    end
  end
  Look("player", nil)
  for key, unit in pairs(unitOf) do Look(unit, key) end

  -- 2. paid or gone: take back the icon this addon set, if it is still there
  for key, mark in pairs(assigned) do
    if not wanted[key] then
      local unit = unitOf[key]
      if unit and not mark.lost then
        local known, current = Index(unit)
        if known and current == mark.icon and not Set(unit, 0) then return end
      end
      assigned[key] = nil
    end
  end

  -- 3. icons still held by this addon stay taken
  for _, mark in pairs(assigned) do
    if not mark.lost then used[mark.icon] = true end
  end

  -- 4. the lowest free icon for every unpaid member without any icon; beyond ICONS none
  for _, entry in ipairs(unpaid) do
    local key = Names.Key(entry.name)
    if key and entry.unit and not assigned[key] and not foreign[key] and not unknown[key] then
      for icon = 1, self.ICONS do
        if not used[icon] then
          used[icon] = true
          if not Set(entry.unit, icon) then return end
          assigned[key] = { icon = icon, at = now }
          break
        end
      end
    end
  end
end
