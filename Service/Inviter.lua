local _, ns = ...

local Inviter = {}
ns.Inviter = Inviter

local GetTime = GetTime
local Matcher, Availability, Messages, Buyers = ns.Matcher, ns.Availability, ns.Messages, ns.Buyers
local Names = ns.Names
local InviteFn = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit

Inviter.CHANNEL_OF = {
  CHAT_MSG_CHANNEL = "CHANNEL",
  CHAT_MSG_SAY     = "SAY",
  CHAT_MSG_YELL    = "YELL",
  CHAT_MSG_WHISPER = "WHISPER",
}

Inviter.MAX_PER_MINUTE = 10
Inviter.DECLINE_SECONDS = 600
Inviter.MAX_PER_PLAYER = 2
Inviter.PLAYER_WINDOW = 600

local CONVERTING = "Gruppe wird Schlachtzug"
local LIMITED = "Limit " .. Inviter.MAX_PER_MINUTE .. " pro Minute"
local PLAYER_LIMITED = "Limit " .. Inviter.MAX_PER_PLAYER .. " in " .. Inviter.PLAYER_WINDOW / 60 .. " Minuten"
local REFUSED = "Client blockiert"
local DECLINED = "hat abgelehnt"
local PORTAL = "Portal in der Nähe"

local recent = {}
-- Names.Key -> time the buyer declined an invite
local declined = {}
-- Names.Key of buyers who were in another group; they may ask once more inside the cooldown
local leftGroup = {}
-- Names.Key -> time of the last and of the second to last automatic invite
local lastAuto, previousAuto = {}, {}
local playerKey
local lastGroupSize = 0
local loggedIn = false

-- set for the session once the client refused an automatic invite
local invitesBlocked = false
-- the last automatic invite: a refusal can arrive after the call returned
local lastSender, lastMsg, lastDest
-- "auto" or "click" while the invite call runs; a refusal inside it cancels that invite
local calling, refusedNow = nil, false

-- times of the last automatic invites, the oldest at nextSlot; filled once so that
-- counting allocates nothing
local inviteTimes, nextSlot = {}, 1
for i = 1, Inviter.MAX_PER_MINUTE do inviteTimes[i] = false end

-- GetTime() of the last raid conversion: the client converts later and may need a click,
-- so nobody is invited in that frame
local convertedAt
-- set for the session once the conversion raised
local conversionFailed = false

local function IsSecret(v)
  return issecretvalue and issecretvalue(v) or false
end

local function GroupSize()
  return IsInGroup() and GetNumGroupMembers() or 0
end

local function Full(reason, pending, size, limit)
  if size >= limit or pending == 0 then return reason end
  return reason .. ", " .. pending .. (pending == 1 and " Einladung offen" or " Einladungen offen")
end

local function CanInvite(key, clicked)
  -- open invites take their slot once accepted; a click is judged by the real group size
  local pending = clicked and 0 or Buyers:PendingCount(key)
  if IsInGroup() then
    if not (UnitIsGroupLeader("player") or UnitIsGroupAssistant("player")) then return false, "kein Leiter" end
    if convertedAt == GetTime() then return false, CONVERTING end
    local size = GetNumGroupMembers()
    local n = size + pending
    if not IsInRaid() and n >= 5 then
      if ns.Settings.db.autoRaid and (clicked or not conversionFailed) and C_PartyInfo and C_PartyInfo.ConvertToRaid then
        convertedAt = GetTime()
        if pcall(C_PartyInfo.ConvertToRaid) then return false, CONVERTING end
        conversionFailed, convertedAt = true, nil
      end
      return false, Full("Gruppe voll", pending, size, 5)
    end
    if IsInRaid() and n >= 40 then return false, Full("Schlachtzug voll", pending, size, 40) end
  elseif pending >= 4 and not ns.Settings.db.autoRaid then
    -- without a group the client takes four invites; a raid cannot be formed yet
    return false, pending .. " Einladungen offen"
  end
  return true
end

local function OverLimit(now)
  local oldest = inviteTimes[nextSlot]
  return oldest and now - oldest < 60
end

local function OverPlayerLimit(key, now)
  local previous = previousAuto[key]
  return previous and now - previous < Inviter.PLAYER_WINDOW
end

local function CountInvite(key, now)
  previousAuto[key], lastAuto[key] = lastAuto[key], now
  inviteTimes[nextSlot] = now
  nextSlot = nextSlot % Inviter.MAX_PER_MINUTE + 1
end

function Inviter:Start()
  playerKey = Names.OfUnit("player")
  lastGroupSize = GroupSize()
  loggedIn = true
  -- only a class the client actually names turns the scanner off; the setting stays untouched
  local class = UnitClass and select(2, UnitClass("player"))
  self.notMage = not IsSecret(class) and type(class) == "string" and class ~= "MAGE"
  -- Messages loads before this file and cannot ask for it
  Messages.notMage = self.notMage
  if not InviteFn and not invitesBlocked then
    invitesBlocked = true
    Messages.Print("Keine Einlade-Funktion im Client: Käufer stehen unter Anfragen.")
  end
end

local function AsksAgain(msg)
  local text = Matcher.Normalize(msg)
  return Matcher:Invite(text) and not Matcher:Refusal(text)
end

-- a click on "Einladen" is the mage's decision, so it is neither limited nor counted;
-- returns false when the client refused the call while it ran
local function Invite(sender, short, d, s, clicked, msg)
  local now = GetTime()
  local key = Names.Key(sender)
  recent[key], leftGroup[key] = now, nil
  if not clicked then
    CountInvite(key, now)
    lastSender, lastMsg, lastDest = sender, msg, d
  end
  calling, refusedNow = clicked and "click" or "auto", false
  InviteFn(sender)
  calling = nil
  if refusedNow then return false end
  local known = Buyers:Remember(sender, d, msg)
  ns.Requests:Dismiss(sender)
  Messages.Print(short .. " -> " .. Buyers.DestLabel(known) .. " eingeladen")
  if s.whisperPrice then
    if not known then
      Messages:AskCity(sender, clicked)
    elseif d or Availability:IsActive(known) then
      Messages:Greet(sender, known, clicked)
    end
  end
  return true
end

function Inviter:OnChat(event, msg, sender, guid)
  -- destination answers count even inside the cooldown; an answered open invite is done
  if event == "CHAT_MSG_WHISPER" and Buyers:Has(sender) and Buyers:Learn(sender, msg) then return end
  local s = ns.Settings.db
  if not s.enabled or self.notMage or not s.channels[self.CHANNEL_OF[event]] then return end
  if IsSecret(msg) or IsSecret(sender) then return end
  if not msg or not sender or sender == "" then return end

  local key = Names.Key(sender)
  if Names.Same(key, playerKey) then return end

  local now = GetTime()
  local declinedAt = declined[key]
  local hasDeclined = declinedAt and now - declinedAt < Inviter.DECLINE_SECONDS
  local last = recent[key]
  -- a buyer who declined is only listed, so the cooldown has nothing to protect
  if last and now - last < s.cooldown and not hasDeclined then
    if not (leftGroup[key] and event == "CHAT_MSG_WHISPER" and AsksAgain(msg)) then
      Messages.Debug("ignoriert (Cooldown):", msg)
      return
    end
    leftGroup[key] = nil
  end

  local text = Matcher.Normalize(msg)
  local whisper = event == "CHAT_MSG_WHISPER"
  local action, d, why, word = Matcher:Classify(text, whisper, whisper and s.whisperLoose, Availability.available)
  if not action then
    if s.debug then
      Messages.Debug("ignoriert (" .. why .. (word and (" '" .. word .. "'") or "") .. "):", msg)
    end
    return
  end
  if action == "list" then
    ns.Requests:Add(sender, msg, d)
    if ns.PortalLock:IsLocked() then ns.PortalLock:Warn() end
    return
  end
  if d then
    -- "water and port tb" can still be served with water when the portal cannot
    if not Availability:IsActive(d) then
      local service = Matcher:Service(text, Availability.available)
      if service and Availability:IsActive(service) then d = service end
    end
    if not Availability:IsActive(d) then
      Messages.Debug("Ziel " .. d.name .. " aus" .. (Availability.known[d.key] and "" or " (nicht erlernt)") .. ":", msg)
      return
    end
  end
  if Names.InGroup(sender, guid) then
    Messages.Debug("ignoriert (schon in der Gruppe):", msg)
    return
  end
  local short = Ambiguate(sender, "none")

  -- a recognized buyer who cannot be invited right now waits on the request list
  local ok, why
  if invitesBlocked then
    ok, why = false, REFUSED
  elseif ns.PortalLock:IsLocked() then
    -- a fresh portal is still open next to the mage: new buyers would travel without paying
    ok, why = false, PORTAL
  elseif hasDeclined then
    ok, why = false, DECLINED
  elseif OverPlayerLimit(key, now) then
    ok, why = false, PLAYER_LIMITED
  elseif OverLimit(now) then
    ok, why = false, LIMITED
  else
    ok, why = CanInvite(key)
  end
  if not ok then
    Messages.Debug("nicht eingeladen (" .. why .. "):", short)
    ns.Requests:Add(sender, msg, d)
    if why == PORTAL then ns.PortalLock:Warn() end
    return
  end
  Invite(sender, short, d, s, false, msg)
end

-- runs from the "Einladen" click; no cooldown check, the mage decided
function Inviter:InviteRequest(sender)
  local s = ns.Settings.db
  if not s.enabled then return "paused" end
  local short = Ambiguate(sender, "none")
  if Names.InGroup(sender) then
    ns.Requests:Dismiss(sender)
    return "member"
  end
  if not InviteFn then
    Messages.Print(short .. " nicht eingeladen (keine Einlade-Funktion im Client)")
    return "refused"
  end
  local ok, why = CanInvite(Names.Key(sender), true)
  if not ok then
    Messages.Print(short .. " nicht eingeladen (" .. why .. ")"
      .. (why == CONVERTING and ": bitte noch einmal klicken." or ""))
    return why
  end
  -- a destination switched off since the request is asked for again
  local d = ns.Requests:Dest(sender)
  if d and not Availability:IsActive(d) then d = nil end
  return Invite(sender, short, d, s, true) and "invited" or "refused"
end

-- the client refused an invite: from now on every buyer waits on the request list for a click
function Inviter:BlockInvites()
  if calling then refusedNow = true end
  -- a refused click keeps its own request; the last automatic invite is the refused one
  if calling ~= "click" and lastSender then
    if not Names.InGroup(lastSender) then
      recent[Names.Key(lastSender)] = nil
      local known = Buyers:Forget(lastSender)
      ns.Requests:Add(lastSender, lastMsg, lastDest or known)
    end
    lastSender, lastMsg, lastDest = nil, nil, nil
  end
  if invitesBlocked then return end
  invitesBlocked = true
  Messages.Print("Der Client blockiert automatische Einladungen. Käufer stehen ab jetzt unter Anfragen: ein Klick lädt sie ein.")
end

-- the client could not deliver an invite: "grouped", "declined" or "unknown";
-- true when it belonged to an open invite
function Inviter:OnInviteFailed(name, reason)
  local sender, dest, msg = Buyers:Open(name)
  if not sender then return false end
  local key = Names.Key(sender)
  Buyers:Forget(sender)
  local short = Ambiguate(sender, "none")
  -- the cooldown stays unless nobody was reached: the buyer must not be invited again at once
  if reason == "declined" then
    declined[key] = GetTime()
    Messages.Debug("Einladung abgelehnt:", short)
    return true
  end
  local what
  if reason == "grouped" then
    leftGroup[key] = true
    what = " ist schon in einer Gruppe"
  else
    for stored in pairs(recent) do
      if Names.Same(stored, key) then recent[stored] = nil end
    end
    what = " konnte nicht eingeladen werden"
  end
  local isListed = ns.Requests:Add(sender, msg or "", dest, true)
  Messages.Print(short .. what .. (isListed and " - steht unter Anfragen." or "."))
  return true
end

function Inviter:OnRoster()
  local n = GroupSize()
  if loggedIn and not self.notMage and n > lastGroupSize and ns.Settings.db.joinSound then
    -- the sound is optional; the roster handling after it is not
    pcall(PlaySound, SOUNDKIT and SOUNDKIT.READY_CHECK or 8960, "Master")
  end
  lastGroupSize = n
end

function Inviter:Purge()
  local now = GetTime()
  for k, t in pairs(recent) do
    if now - t > math.max(600, ns.Settings.db.cooldown) then recent[k], leftGroup[k] = nil, nil end
  end
  for k, t in pairs(lastAuto) do
    if now - t >= self.PLAYER_WINDOW then lastAuto[k], previousAuto[k] = nil, nil end
  end
  for k, t in pairs(declined) do
    if now - t >= self.DECLINE_SECONDS then declined[k] = nil end
  end
end
