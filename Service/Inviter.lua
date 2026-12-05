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

local CONVERTING = "Gruppe wird Schlachtzug"
local LIMITED = "Limit " .. Inviter.MAX_PER_MINUTE .. " pro Minute"
local REFUSED = "Client blockiert"

local recent = {}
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

local function CanInvite(key, clicked)
  if IsInGroup() then
    if not (UnitIsGroupLeader("player") or UnitIsGroupAssistant("player")) then return false, "kein Leiter" end
    if convertedAt == GetTime() then return false, CONVERTING end
    -- open invites take their slot once accepted
    local n = GetNumGroupMembers() + Buyers:PendingCount(key)
    if not IsInRaid() and n >= 5 then
      if ns.Settings.db.autoRaid and (clicked or not conversionFailed) and C_PartyInfo and C_PartyInfo.ConvertToRaid then
        convertedAt = GetTime()
        if pcall(C_PartyInfo.ConvertToRaid) then return false, CONVERTING end
        conversionFailed, convertedAt = true, nil
      end
      return false, "Gruppe voll"
    end
    if IsInRaid() and n >= 40 then return false, "Schlachtzug voll" end
  end
  return true
end

local function OverLimit(now)
  local oldest = inviteTimes[nextSlot]
  return oldest and now - oldest < 60
end

local function CountInvite(now)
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
  if not InviteFn and not invitesBlocked then
    invitesBlocked = true
    Messages.Print("Keine Einlade-Funktion im Client: Käufer stehen unter Anfragen.")
  end
end

-- a click on "Einladen" is the mage's decision, so it is neither limited nor counted;
-- returns false when the client refused the call while it ran
local function Invite(sender, short, d, s, clicked, msg)
  local now = GetTime()
  recent[Names.Key(sender)] = now
  if not clicked then
    CountInvite(now)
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
  local last = recent[key]
  if last and now - last < s.cooldown then
    Messages.Debug("ignoriert (Cooldown):", msg)
    return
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
  elseif OverLimit(now) then
    ok, why = false, LIMITED
  else
    ok, why = CanInvite(key)
  end
  if not ok then
    Messages.Debug("nicht eingeladen (" .. why .. "):", short)
    ns.Requests:Add(sender, msg, d)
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
  for stored in pairs(recent) do
    if Names.Same(stored, key) then recent[stored] = nil end
  end
  Buyers:Forget(sender)
  local short = Ambiguate(sender, "none")
  if reason == "grouped" then
    ns.Requests:Add(sender, msg or "", dest, true)
    Messages.Print(short .. " ist schon in einer Gruppe - steht unter Anfragen.")
  else
    Messages.Debug("Einladung nicht angenommen (" .. reason .. "):", short)
  end
  return true
end

function Inviter:OnRoster()
  local n = GroupSize()
  if loggedIn and n > lastGroupSize and ns.Settings.db.joinSound then
    -- the sound is optional; the roster handling after it is not
    pcall(PlaySound, SOUNDKIT and SOUNDKIT.READY_CHECK or 8960, "Master")
  end
  lastGroupSize = n
end

function Inviter:Purge()
  local now = GetTime()
  for k, t in pairs(recent) do
    if now - t > math.max(600, ns.Settings.db.cooldown) then recent[k] = nil end
  end
end
