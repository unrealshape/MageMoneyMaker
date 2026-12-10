local ADDON, ns = ...

local Events = {}
ns.Events = Events
_G.MageMoneyMaker = ns

local Print = ns.Messages.Print
local Availability, Inviter, Trade, Merchant = ns.Availability, ns.Inviter, ns.Trade, ns.Merchant

local function IsSecret(v)
  return issecretvalue and issecretvalue(v) or false
end

-- request count the views were last refreshed with
local reportedRequests = 0

-- events this client refused to register, sorted
Events.missing = {}

function Events:Changed()
  -- first, so that a failing view is not refreshed again by every ticker run
  reportedRequests = ns.Requests:Count()
  if self.onChange then ns.Safe(self.onChange) end
end

ns.Buyers.onChange = function() Events:Changed() end
ns.Requests.onChange = function() Events:Changed() end
ns.Payments.onChange = function()
  ns.RaidMarks:Sync()
  Events:Changed()
end
-- the round ends with the lock, not with the cast: the reset syncs the marks and refreshes the views
ns.PortalLock.onEnd = function() ns.Payments:Reset() end

local function RefreshAvailability()
  for _, d in ipairs(Availability:Refresh() or {}) do
    local off = ns.Settings.db.dest[d.key] == false
    Print("Neu gelernt: " .. d.name
      .. (off and " - bleibt aus (von Hand ausgeschaltet)." or " - Einladungen dafür sind jetzt aktiv."))
  end
end

local handlers = {}

function handlers.ADDON_LOADED(name)
  if name ~= ADDON then return end
  ns.Settings:Load()
  ns.Stats:Load()
  ns.Matcher:Rebuild(ns.Settings.db.extraIntent, ns.Settings.db.extraJunk)
end

-- SPELLS_CHANGED can fire before login while the spellbook is still empty; a scan then
-- would record every spell as unknown and the next one would announce all of them as new
local loggedIn = false

function handlers.PLAYER_LOGIN()
  -- set first so that a failing start below cannot leave later spell changes ignored
  loggedIn = true
  Inviter:Start()
  -- the result is dropped on purpose: what is known now is the baseline, not news
  Availability:Refresh()
  -- hooks the client's merchant functions, which may differ and must not stop the login
  local started, err = pcall(Merchant.Start, Merchant)
  if not started then ns.Messages.Debug("Händlerüberwachung nicht gestartet:", err) end
  if Events.onLogin then ns.Safe(Events.onLogin) end
  local scanner = "Scanner ist " .. (ns.Settings.db.enabled and "|cff00ff00AN|r" or "|cffff0000AUS|r") .. "."
  if Inviter.notMage then scanner = "Kein Magier: Scanner bleibt aus." end
  Print("geladen. |cffffff00/mmm|r öffnet das Fenster. " .. scanner)
end

function handlers.SPELLS_CHANGED()
  if not loggedIn then return end
  RefreshAvailability()
  Events:Changed()
end

-- the rune count in the window follows the bags
function handlers.BAG_UPDATE_DELAYED() Events:Changed() end

function handlers.TRADE_SHOW() Trade:Open() end
function handlers.TRADE_MONEY_CHANGED() Trade:UpdateMoney() end
function handlers.TRADE_ACCEPT_UPDATE(player, target) Trade:Accept(player, target) end
function handlers.TRADE_CLOSED() Trade:Closed() end

-- the client may report the end of a trade as info message, as system chat line, or both
local function OnTradeText(msg)
  if IsSecret(msg) then return end
  if msg == ERR_TRADE_COMPLETE then
    Trade:Complete()
  elseif msg == ERR_TRADE_CANCELLED then
    Trade:Cancel()
  end
end

function handlers.UI_INFO_MESSAGE(_, msg) OnTradeText(msg) end

-- match patterns of the client's "%s ..." invite failure texts, built once
local inviteFailures = {}

local function AddFailure(text, reason)
  if type(text) ~= "string" then return end
  local escaped = text:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")
  inviteFailures[#inviteFailures + 1] = { pattern = "^" .. escaped:gsub("%%%%s", "(.+)") .. "$", reason = reason }
end

AddFailure(ERR_ALREADY_IN_GROUP_S, "grouped")
AddFailure(ERR_DECLINE_GROUP_S, "declined")
AddFailure(ERR_BAD_PLAYER_NAME_S, "unknown")

function handlers.CHAT_MSG_SYSTEM(msg)
  OnTradeText(msg)
  if IsSecret(msg) or type(msg) ~= "string" then return end
  for i = 1, #inviteFailures do
    local name = msg:match(inviteFailures[i].pattern)
    if name then
      if Inviter:OnInviteFailed(name, inviteFailures[i].reason) then Events:Changed() end
      return
    end
  end
end

function handlers.PLAYER_MONEY() Merchant:OnMoney() end

function handlers.UNIT_SPELLCAST_SUCCEEDED(unit, _, spellID)
  if IsSecret(unit) or unit ~= "player" or IsSecret(spellID) then return end
  if Availability:PortalBySpell(spellID) then
    ns.Stats:Add("portals", 1)
    ns.PortalLock:Start()
    Events:Changed()
  end
end

local function LearnFromGroupChat(msg, sender)
  if ns.Buyers:Has(sender) then ns.Buyers:Learn(sender, msg) end
end

handlers.CHAT_MSG_PARTY = LearnFromGroupChat
handlers.CHAT_MSG_PARTY_LEADER = LearnFromGroupChat
handlers.CHAT_MSG_RAID = LearnFromGroupChat
handlers.CHAT_MSG_RAID_LEADER = LearnFromGroupChat

function handlers.GROUP_ROSTER_UPDATE()
  Inviter:OnRoster()
  -- drops pending confirmations if the group is gone
  ns.Group:IsArmed()
  ns.Group:IsLeaveArmed()
  ns.Group:IsUnpaidArmed()
  ns.Buyers:OnRoster()
  ns.Payments:OnRoster()
  ns.RaidMarks:Sync()
  ns.Requests:OnRoster()
  Events:Changed()
end

function handlers.PARTY_LEADER_CHANGED()
  -- drops a pending kick-all confirmation if the lead is gone
  ns.Group:IsArmed()
  ns.Group:IsUnpaidArmed()
  ns.RaidMarks:Sync()
  Events:Changed()
end

-- somebody else may have set, moved or removed an icon; the sync leaves foreign icons alone
function handlers.RAID_TARGET_UPDATE()
  ns.RaidMarks:Sync()
  Events:Changed()
end

-- fires for every visible unit; only group members are listed
function handlers.UNIT_NAME_UPDATE(unit)
  if IsSecret(unit) or not unit then return end
  if unit:match("^party%d+$") or unit:match("^raid%d+$") then Events:Changed() end
end

-- the client refuses protected calls without a hardware event; reported once per function
local refusedOnce = {}

local function OnActionRefused(addon, fn)
  if IsSecret(addon) or IsSecret(fn) or addon ~= ADDON or type(fn) ~= "string" then return end
  if fn:find("Invite", 1, true) and not fn:find("Uninvite", 1, true) then
    Inviter:BlockInvites()
  elseif fn:find("SendChatMessage", 1, true) then
    ns.Messages:BlockWhispers()
  elseif fn:find("SetRaidTarget", 1, true) then
    ns.RaidMarks:Block()
  elseif not refusedOnce[fn] then
    refusedOnce[fn] = true
    Print("Der Client hat " .. fn .. " abgelehnt.")
  end
end

handlers.ADDON_ACTION_BLOCKED = OnActionRefused
handlers.ADDON_ACTION_FORBIDDEN = OnActionRefused

local frame = CreateFrame("Frame")

frame:SetScript("OnEvent", function(_, event, ...)
  if Inviter.CHANNEL_OF[event] then
    -- the sender GUID is the 12th chat event argument
    local msg, sender, _, _, _, _, _, _, _, _, _, guid = ...
    return Inviter:OnChat(event, msg, sender, guid)
  end
  local handler = handlers[event]
  if handler then handler(...) end
end)

-- an event name unknown to this client raises, which would skip every registration after it
local function Register(method, event, unit)
  if not pcall(method, frame, event, unit) then Events.missing[#Events.missing + 1] = event end
end

for event in pairs(Inviter.CHANNEL_OF) do Register(frame.RegisterEvent, event) end
for event in pairs(handlers) do
  if event == "UNIT_SPELLCAST_SUCCEEDED" then
    Register(frame.RegisterUnitEvent, event, "player")
  else
    Register(frame.RegisterEvent, event)
  end
end
table.sort(Events.missing)

-- keeps the cooldown list small
C_Timer.NewTicker(300, function()
  Inviter:Purge()
  ns.Buyers:Purge()
  ns.Payments:Purge()
end)

-- expired requests have to disappear from open views; comparing counts also catches
-- entries that a single view already removed by reading the list
C_Timer.NewTicker(5, function()
  -- the lock is checked on every run, also when the request count changed
  local lockChanged = ns.PortalLock:Tick()
  if lockChanged or ns.Requests:Count() ~= reportedRequests then Events:Changed() end
end)
