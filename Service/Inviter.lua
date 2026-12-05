local _, ns = ...

local Inviter = {}
ns.Inviter = Inviter

local GetTime = GetTime
local Matcher, Availability, Messages = ns.Matcher, ns.Availability, ns.Messages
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

function Inviter:OnChat(event, msg, sender)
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

  if not (event == "CHAT_MSG_WHISPER" and s.whisperLoose) and not Matcher:Intent(text) then
    return
  end

  local d = Matcher:Destination(text, Availability.available)
  if not d then return end
  -- "water and port tb" can still be served with water when the portal cannot
  if not Availability:IsActive(d) then
    local service = Matcher:Service(text, Availability.available)
    if service and Availability:IsActive(service) then d = service end
  end
  if not Availability:IsActive(d) then
    Messages.Debug("Ziel " .. d.name .. " aus" .. (Availability.known[d.key] and "" or " (nicht erlernt)") .. ":", msg)
    return
  end
  if UnitInParty(short) or UnitInRaid(short) then return end

  local ok, why = CanInvite()
  if not ok then Messages.Debug("nicht eingeladen (" .. why .. "):", short) return end

  recent[sender] = now
  InviteFn(sender)
  Messages.Debug("eingeladen:", short, "->", d.name)
  if s.whisperPrice then Messages:Greet(sender, d) end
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
