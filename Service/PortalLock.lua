local _, ns = ...

local PortalLock = {}
ns.PortalLock = PortalLock

local GetTime = GetTime
local floor, sqrt = math.floor, math.sqrt

PortalLock.RADIUS = 40
PortalLock.DURATION = 60
PortalLock.WARN_SECONDS = 5

-- session only: time of the cast, position at the cast ({ x, y, map, source } or nil)
local lockedAt, origin
local wasLocked, lastWarn = false, nil
-- the warning sound plays once per lock; later warnings only print
local soundPlayed = false

local function IsSecret(v)
  return issecretvalue and issecretvalue(v) or false
end

local function Usable(v)
  return type(v) == "number" and not IsSecret(v)
end

local function FromUnit()
  if type(UnitPosition) ~= "function" then return nil end
  local ok, posY, posX, _, instance = pcall(UnitPosition, "player")
  if not ok or not Usable(posX) or not Usable(posY) or IsSecret(instance) then return nil end
  return posX, posY, instance
end

local function FromMap()
  local map = C_Map
  if type(map) ~= "table" or not map.GetBestMapForUnit or not map.GetPlayerMapPosition
    or not map.GetWorldPosFromMapPos then
    return nil
  end
  local ok, x, y, continent = pcall(function()
    local mapID = map.GetBestMapForUnit("player")
    if not mapID or IsSecret(mapID) then return nil end
    local pos = map.GetPlayerMapPosition(mapID, "player")
    if not pos or IsSecret(pos) then return nil end
    local continentID, world = map.GetWorldPosFromMapPos(mapID, pos)
    if not world or IsSecret(world) or IsSecret(continentID) then return nil end
    local wx, wy = world:GetXY()
    return wx, wy, continentID
  end)
  if not ok or not Usable(x) or not Usable(y) then return nil end
  return x, y, continent
end

-- world position in yards from the first usable source
function PortalLock:Position()
  local x, y, map = FromUnit()
  if x then return x, y, map, "UnitPosition" end
  x, y, map = FromMap()
  if x then return x, y, map, "C_Map" end
  return nil
end

-- for the self check; changes nothing
function PortalLock:Source()
  local _, _, _, source = self:Position()
  return source or "keine"
end

function PortalLock:Start()
  lockedAt = GetTime()
  local x, y, map, source = self:Position()
  origin = x and { x = x, y = y, map = map, source = source } or nil
  wasLocked = true
  soundPlayed, lastWarn = false, nil
end

-- ends a running lock and reports the end once through onEnd (the controller resets the
-- payments there); a new cast while locked just restarts the lock without an end
local function Clear()
  if not lockedAt then return end
  lockedAt, origin = nil, nil
  if PortalLock.onEnd then ns.Safe(PortalLock.onEnd) end
end

function PortalLock:Release()
  Clear()
  wasLocked = false
end

-- ends the lock by time, by another map or by distance; without a comparable position it stays.
-- Every call re-evaluates the end conditions, so a click that arrives after the lock already
-- expired (60 s, distance, map) sees false here and ends the lock on the spot; callers need no
-- extra check. Tick only exists to notice that end when nobody asked.
function PortalLock:IsLocked()
  if not lockedAt then return false end
  if GetTime() - lockedAt >= self.DURATION then
    Clear()
    return false
  end
  if not origin then return true, nil end
  local x, y, map, source = self:Position()
  if not x or source ~= origin.source then return true, nil end
  if map ~= origin.map then
    Clear()
    return false
  end
  local dx, dy = x - origin.x, y - origin.y
  local distance = floor(sqrt(dx * dx + dy * dy))
  if distance >= self.RADIUS then
    Clear()
    return false
  end
  return true, distance
end

-- true when the lock state changed since the last tick, start or release
function PortalLock:Tick()
  local now = self:IsLocked()
  local changed = now ~= wasLocked
  wasLocked = now
  return changed
end

function PortalLock:Warn()
  local locked, distance = self:IsLocked()
  if not locked then return end
  local now = GetTime()
  if lastWarn and now - lastWarn < self.WARN_SECONDS then return end
  lastWarn = now
  if not soundPlayed then
    soundPlayed = true
    pcall(PlaySound, SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959, "Master")
  end
  ns.Messages.Print("Portal in der Nähe (" .. (distance and (distance .. " yd") or "Abstand unbekannt")
    .. ") – " .. self.RADIUS .. " yd weggehen oder 'Freigeben' klicken")
end
