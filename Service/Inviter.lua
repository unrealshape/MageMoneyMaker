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

local recent = {}
local playerName
local lastGroupSize = 0
local loggedIn = false

local function IsSecret(v)
  return issecretvalue and issecretvalue(v) or false
end

local function GroupSize()
  return IsInGroup() and GetNumGroupMembers() or 0
end

local function CanInvite()
  if IsInGroup() then
    if not (UnitIsGroupLeader("player") or UnitIsGroupAssistant("player")) then return false, "kein Leiter" end
    local n = GetNumGroupMembers()
    if not IsInRaid() and n >= 5 then
      if ns.Settings.db.autoRaid and C_PartyInfo and C_PartyInfo.ConvertToRaid then
        C_PartyInfo.ConvertToRaid()
        return true
      end
      return false, "Gruppe voll"
    end
    if IsInRaid() and n >= 40 then return false, "Schlachtzug voll" end
  end
  return true
end

function Inviter:Start()
  playerName = UnitName("player")
  lastGroupSize = GroupSize()
  loggedIn = true
end

local function Invite(sender, short, d, s)
  recent[sender] = GetTime()
  InviteFn(sender)
  local known = Buyers:Remember(sender, d)
  ns.Requests:Dismiss(sender)
  Messages.Print(short .. " -> " .. Buyers.DestLabel(known) .. " eingeladen")
  if s.whisperPrice then
    if not known then
      Messages:AskCity(sender)
    elseif d or Availability:IsActive(known) then
      Messages:Greet(sender, known)
    end
  end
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

  local ok, why = CanInvite()
  if not ok then Messages.Debug("nicht eingeladen (" .. why .. "):", short) return end
  Invite(sender, short, d, s)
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
    Messages.Print(short .. " nicht eingeladen (" .. why .. ")")
    return why
  end
  Invite(sender, short, nil, s)
  return "invited"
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
