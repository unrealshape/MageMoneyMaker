local _, ns = ...

local Group = {}
ns.Group = Group

local GetTime = GetTime
local KickFn = (C_PartyInfo and C_PartyInfo.UninviteUnit) or UninviteUnit
local LeaveFn = (C_PartyInfo and C_PartyInfo.LeaveParty) or LeaveParty

-- the lookups above in the order they try them; the self check reports which one was found
Group.KICK_FUNCTIONS = { "C_PartyInfo.UninviteUnit", "UninviteUnit" }
Group.LEAVE_FUNCTIONS = { "C_PartyInfo.LeaveParty", "LeaveParty" }

Group.CONFIRM_SECONDS = 3

local armedAt, leaveArmedAt

local function IsSecret(v)
  return issecretvalue and issecretvalue(v) or false
end

local function Member(unit)
  local n, surname = UnitName(unit)
  if IsSecret(n) or IsSecret(surname) then
    return { display = "Unbekannt", secret = true }
  end
  -- the roster can be ahead of the unit data; the client then reports a localised placeholder
  if not n or n == UNKNOWNOBJECT then return { display = "Unbekannt", secret = false } end
  local name = ns.Names.Full(n, surname)
  return { name = name, display = name, secret = false }
end

function Group:Count()
  return IsInGroup() and GetNumGroupMembers() - 1 or 0
end

function Group:Members()
  local members = {}
  local count = self:Count()
  if count == 0 then return members end
  local raid = IsInRaid()
  local prefix = raid and "raid" or "party"
  -- raid units include the player, party units do not
  for i = 1, raid and count + 1 or count do
    local unit = prefix .. i
    if not (raid and UnitIsUnit(unit, "player")) then
      members[#members + 1] = Member(unit)
    end
  end
  return members
end

function Group:CanKick()
  -- a missing function cannot be fixed by any group state, so it is reported first
  if not KickFn then return false, "Entfernen ist in diesem Client nicht verfügbar." end
  if self:Count() == 0 then return false, "Niemand in der Gruppe" end
  if IsInRaid() then
    if not (UnitIsGroupLeader("player") or UnitIsGroupAssistant("player")) then
      return false, "Nur Leiter oder Assistenten können Spieler entfernen."
    end
  elseif not UnitIsGroupLeader("player") then
    return false, "Nur der Gruppenleiter kann Spieler entfernen."
  end
  return true
end

-- protected by the client: call only from a click handler; the client expects the full name
function Group:Kick(name)
  if IsSecret(name) or not name or not self:CanKick() or not KickFn then return false end
  KickFn(name, nil, true)
  return true
end

function Group:KickAll()
  if not self:CanKick() then return 0 end
  local count = 0
  for _, member in ipairs(self:Members()) do
    if self:Kick(member.name) then count = count + 1 end
  end
  return count
end

-- a confirmation must not survive into a state where it could not have been given
function Group:IsArmed()
  if armedAt and (GetTime() - armedAt > self.CONFIRM_SECONDS or not self:CanKick()) then
    armedAt = nil
  end
  return armedAt ~= nil
end

function Group:RequestKickAll()
  local armed = self:IsArmed()
  if self:Count() == 0 then return "empty" end
  if not self:CanKick() then return "denied" end
  if armed then
    armedAt = nil
    self:KickAll()
    return "kicked"
  end
  armedAt = GetTime()
  return "armed"
end

function Group:CanLeave()
  if not LeaveFn then return false, "Verlassen ist in diesem Client nicht verfügbar." end
  if not IsInGroup() then return false, "Niemand in der Gruppe" end
  return true
end

function Group:Leave()
  if not self:CanLeave() then return false end
  armedAt, leaveArmedAt = nil, nil
  LeaveFn()
  return true
end

function Group:IsLeaveArmed()
  if leaveArmedAt and (GetTime() - leaveArmedAt > self.CONFIRM_SECONDS or not IsInGroup()) then
    leaveArmedAt = nil
  end
  return leaveArmedAt ~= nil
end

-- protected by the client: call only from a click handler
function Group:RequestLeave()
  local armed = self:IsLeaveArmed()
  if not IsInGroup() then return "empty" end
  if not self:CanLeave() then return "denied" end
  if armed then
    return self:Leave() and "left" or "denied"
  end
  leaveArmedAt = GetTime()
  return "armed"
end
