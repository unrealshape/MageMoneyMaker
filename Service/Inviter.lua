local _, ns = ...

local Inviter = {}
ns.Inviter = Inviter

local GetTime = GetTime
local Matcher, Availability, Messages, Buyers = ns.Matcher, ns.Availability, ns.Messages, ns.Buyers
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
local playerName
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

local function IsSecret(v)
  return issecretvalue and issecretvalue(v) or false
end

local function GroupSize()
  return IsInGroup() and GetNumGroupMembers() or 0
end

local function CanInvite()
  if IsInGroup() then
    if not (UnitIsGroupLeader("player") or UnitIsGroupAssistant("player")) then return false, "kein Leiter" end
    if convertedAt == GetTime() then return false, CONVERTING end
    local n = GetNumGroupMembers()
    if not IsInRaid() and n >= 5 then
      if ns.Settings.db.autoRaid and C_PartyInfo and C_PartyInfo.ConvertToRaid then
        convertedAt = GetTime()
        C_PartyInfo.ConvertToRaid()
        return false, CONVERTING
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
  playerName = UnitName("player")
  lastGroupSize = GroupSize()
  loggedIn = true
end

-- a click on "Einladen" is the mage's decision, so it is neither limited nor counted;
-- returns false when the client refused the call while it ran
local function Invite(sender, short, d, s, clicked, msg)
  local now = GetTime()
  recent[sender] = now
  if not clicked then
    CountInvite(now)
    lastSender, lastMsg, lastDest = sender, msg, d
  end
  calling, refusedNow = clicked and "click" or "auto", false
  InviteFn(sender)
  calling = nil
  if refusedNow then return false end
  local known = Buyers:Remember(sender, d)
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

function Inviter:OnChat(event, msg, sender)
  -- destination answers count even inside the cooldown; an answered open invite is done
  if event == "CHAT_MSG_WHISPER" and Buyers:Has(sender) and Buyers:Learn(sender, msg) then return end
  local s = ns.Settings.db
  if not s.enabled or not s.channels[self.CHANNEL_OF[event]] then return end
  if IsSecret(msg) or IsSecret(sender) then return end
  if not msg or not sender or sender == "" then return end

  local short = Ambiguate(sender, "none")
  if short == playerName then return end

  local now = GetTime()
  local last = recent[sender]
  if last and now - last < s.cooldown then return end

  local text = Matcher.Normalize(msg)

  local junk = Matcher:Junk(text)
  if junk then Messages.Debug("ignoriert (Junk '" .. junk .. "'):", msg) return end
  if event == "CHAT_MSG_WHISPER" and Matcher:Refusal(text) then
    Messages.Debug("ignoriert (Dank/Absage):", msg)
    return
  end

  if not (event == "CHAT_MSG_WHISPER" and s.whisperLoose) and not Matcher:Intent(text) then
    return
  end

  local d = Matcher:Destination(text, Availability.available)
  if not d then
    if event ~= "CHAT_MSG_WHISPER" then
      if Matcher:Request(text) and not Matcher:NamesPlace(text) then ns.Requests:Add(sender, msg) end
      return
    end
    if Matcher:NamesPlace(text) or not (Matcher:Invite(text) or Matcher:PortRequest(text)) then return end
  else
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
  if UnitInParty(short) or UnitInRaid(short) then return end

  -- a recognized buyer who cannot be invited right now waits on the request list
  local ok, why
  if invitesBlocked then
    ok, why = false, REFUSED
  elseif OverLimit(now) then
    ok, why = false, LIMITED
  else
    ok, why = CanInvite()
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
  if UnitInParty(short) or UnitInRaid(short) then
    ns.Requests:Dismiss(sender)
    return "member"
  end
  local ok, why = CanInvite()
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
    local short = Ambiguate(lastSender, "none")
    if not (UnitInParty(short) or UnitInRaid(short)) then
      recent[lastSender] = nil
      local known = Buyers:Forget(lastSender)
      ns.Requests:Add(lastSender, lastMsg, lastDest or known)
    end
    lastSender, lastMsg, lastDest = nil, nil, nil
  end
  if invitesBlocked then return end
  invitesBlocked = true
  Messages.Print("Der Client blockiert automatische Einladungen. Käufer stehen ab jetzt unter Anfragen: ein Klick lädt sie ein.")
end

function Inviter:OnRoster()
  local n = GroupSize()
  if loggedIn and n > lastGroupSize and ns.Settings.db.joinSound then
    PlaySound(SOUNDKIT and SOUNDKIT.READY_CHECK or 8960, "Master")
  end
  lastGroupSize = n
end

function Inviter:Purge()
  local now = GetTime()
  for k, t in pairs(recent) do
    if now - t > math.max(600, ns.Settings.db.cooldown) then recent[k] = nil end
  end
end
