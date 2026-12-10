local Wow = {}

local ADDON = "MageMoneyMaker"
local PUBLIC = { CHANNEL = true, SAY = true, YELL = true, EMOTE = true }

local STUBS = {
  "CreateFrame", "UIParent", "GameTooltip", "GameTooltip_Hide", "STANDARD_TEXT_FONT",
  "UISpecialFrames", "MageMoneyMakerFrame", "MageMoneyMakerBar",
  "tinsert", "wipe", "date", "print",
  "GetTime", "GetMoney", "UnitName", "UnitFactionGroup", "IsInGroup", "IsInRaid",
  "GetNumGroupMembers", "UnitIsGroupLeader", "UnitIsGroupAssistant", "UnitInParty",
  "UnitInRaid", "Ambiguate", "GetChannelName", "issecretvalue", "hooksecurefunc",
  "BuyMerchantItem", "GetMerchantItemID", "GetTargetTradeMoney", "GetPlayerTradeMoney", "PlaySound", "SOUNDKIT",
  "ERR_TRADE_COMPLETE", "ERR_TRADE_CANCELLED", "UNKNOWNOBJECT", "SlashCmdList", "SLASH_MAGEMONEYMAKER1",
  "SLASH_MAGEMONEYMAKER2", "MageMoneyMakerDB", "MageMoneyMaker", "C_Timer",
  "C_PartyInfo", "C_ChatInfo", "C_SpellBook", "C_Item", "C_MerchantFrame", "C_AddOns",
  "C_CurrencyInfo", "C_Spell", "GetCursorPosition",
  "InviteUnit", "UninviteUnit", "LeaveParty", "UnitIsUnit", "SendChatMessage", "IsPlayerSpell", "IsSpellKnown", "GetItemCount",
  "GetMerchantItemInfo", "GetAddOnMetadata", "GetCoinTextureString",
  "geterrorhandler", "UnitClass", "ERR_ALREADY_IN_GROUP_S", "ERR_DECLINE_GROUP_S", "ERR_BAD_PLAYER_NAME_S",
  "InCombatLockdown", "UnitPosition", "C_Map", "SetRaidTarget", "GetRaidTargetIndex",
}

function Wow.tocFiles(root)
  local files = {}
  for line in io.lines(root .. "/" .. ADDON .. ".toc") do
    line = line:match("^%s*(.-)%s*$")
    if line ~= "" and line:sub(1, 1) ~= "#" then
      files[#files + 1] = (line:gsub("\\", "/"))
    end
  end
  return files
end

local function set(...)
  local result = {}
  for i = 1, select("#", ...) do
    for name in (select(i, ...)):gmatch("%a+") do result[name] = true end
  end
  return result
end

local REGION = "SetPoint GetPoint SetWidth SetHeight SetSize GetWidth Show Hide IsShown SetShown "
  .. "SetScale GetScale GetLeft GetTop GetHeight ClearAllPoints GetEffectiveScale"
local FRAME = "SetScript CreateTexture CreateFontString EnableMouse RegisterEvent RegisterUnitEvent "
  .. "SetFrameStrata GetFrameStrata SetFrameLevel GetFrameLevel SetClampedToScreen SetMovable RegisterForDrag StartMoving StopMovingOrSizing"
local BACKDROP = "SetBackdrop SetBackdropColor SetBackdropBorderColor"

local ALLOWED = {
  Frame = set(REGION, FRAME),
  Button = set(REGION, FRAME, "RegisterForClicks"),
  EditBox = set(REGION, FRAME, "SetAutoFocus SetMaxLetters SetFont SetTextColor SetTextInsets "
    .. "ClearFocus HasFocus SetText GetText"),
  Texture = set(REGION, "SetTexture SetVertexColor SetTexCoord SetDesaturated SetAlpha"),
  FontString = set(REGION, "SetFont SetTextColor SetJustifyH SetText GetText SetSpacing GetStringWidth SetWordWrap"),
  GameTooltip = set(REGION, "SetOwner AddLine IsOwned"),
  Slider = set(REGION, FRAME,
    "SetOrientation SetMinMaxValues SetValueStep SetObeyStepOnDrag SetThumbTexture SetValue GetValue "
    .. "SetHitRectInsets"),
}

local methods = {}
-- defined below; declared here because SetPoint uses it
local checkSecure

local function nothing() end
for _, name in ipairs({
  "EnableMouse", "SetClampedToScreen", "SetMovable", "RegisterForDrag",
  "StartMoving", "StopMovingOrSizing", "SetBackdrop", "SetBackdropColor",
  "SetBackdropBorderColor", "SetAutoFocus", "SetMaxLetters", "SetFont",
  "SetTextInsets", "SetJustifyH", "SetSpacing", "SetTexture", "SetVertexColor", "SetTexCoord",
  "SetDesaturated", "SetAlpha", "SetWordWrap", "SetOrientation", "SetMinMaxValues", "SetValueStep",
  "SetObeyStepOnDrag", "SetThumbTexture",
}) do
  methods[name] = nothing
end

local newWidget

function methods.SetScript(self, name, fn) self._scripts[name] = fn end
-- the client throws on an event name it does not know
local function register(self, event)
  assert(not self._w.failEvents[event], "unknown event " .. event)
  self._events[event] = true
end
methods.RegisterEvent = register
methods.RegisterUnitEvent = register
function methods.CreateTexture(self) return newWidget(self._w, "Texture", self) end
function methods.CreateFontString(self)
  local fs = newWidget(self._w, "FontString", self)
  local list = self._w.fontStrings
  list[#list + 1] = fs
  return fs
end

local ANCHORS = set("TOPLEFT TOP TOPRIGHT LEFT CENTER RIGHT BOTTOMLEFT BOTTOM BOTTOMRIGHT")

-- the client throws on an unknown anchor name or an offset that is not a finite number
local function checkPoint(point, relativePoint, x, y)
  assert(ANCHORS[point], "SetPoint: unknown anchor " .. tostring(point))
  assert(ANCHORS[relativePoint], "SetPoint: unknown relative anchor " .. tostring(relativePoint))
  for _, offset in ipairs({ x or 0, y or 0 }) do
    assert(type(offset) == "number" and offset == offset and math.abs(offset) < math.huge,
      "SetPoint: bad offset " .. tostring(offset))
  end
end

function methods.SetPoint(self, point, a, b, c, d)
  checkSecure(self)
  local relativeTo, relativePoint, x, y
  if type(a) == "number" then
    relativePoint, x, y = point, a, b
  else
    relativeTo, relativePoint, x, y = a, b or point, c or 0, d or 0
  end
  checkPoint(point, relativePoint, x, y)
  local entry = { point, relativeTo, relativePoint, x or 0, y or 0 }
  if point == "TOPLEFT" and relativeTo == UIParent and relativePoint == "BOTTOMLEFT" then
    self._left, self._top = x, y
  end
  for i, existing in ipairs(self._points) do
    if existing[1] == point then
      self._points[i] = entry
      return
    end
  end
  self._points[#self._points + 1] = entry
end

function methods.GetPoint(self)
  local p = self._points[1]
  if p then return p[1], p[2], p[3], p[4], p[5] end
end

function methods.SetFrameStrata(self, strata) self._strata = strata end
function methods.GetFrameStrata(self)
  if self._strata then return self._strata end
  return self._parent and self._parent.GetFrameStrata and self._parent:GetFrameStrata() or "MEDIUM"
end
function methods.SetFrameLevel(self, level) self._level = level end
function methods.GetFrameLevel(self) return self._level or (self._parent and self._parent.GetFrameLevel and self._parent:GetFrameLevel() + 1) or 1 end
function methods.RegisterForClicks(self, ...) self._clicks = { ... } end

function methods.SetWidth(self, width) self._width = width end
function methods.SetHeight(self, height) self._height = height end
function methods.SetSize(self, width, height) self._width, self._height = width, height end
function methods.GetWidth(self) return self._width or 0 end
function methods.GetHeight(self) return self._height or 0 end

function methods.SetScale(self, scale) self._scale = scale end
function methods.GetScale(self) return self._scale or 1 end
function methods.GetEffectiveScale() return 1 end
function methods.GetLeft(self) return self._left or 100 end
function methods.GetTop(self) return self._top or 600 end
-- the client refuses changes to a secure frame during combat lockdown
function checkSecure(self)
  if self._secure then assert(not self._w.state.combat, "secure frame changed in combat") end
end

function methods.ClearAllPoints(self)
  checkSecure(self)
  self._points = {}
end

function methods.SetAttribute(self, k, v)
  checkSecure(self)
  self._attrs[k] = v
end
function methods.GetAttribute(self, k) return self._attrs[k] end

function methods.Show(self)
  checkSecure(self)
  if self._shown then return end
  self._shown = true
  if self._scripts.OnShow then self._scripts.OnShow(self) end
end

function methods.Hide(self)
  checkSecure(self)
  local was = self._shown
  self._shown = false
  if was and self._scripts.OnHide then self._scripts.OnHide(self) end
end
function methods.IsShown(self) return self._shown end

function methods.SetShown(self, shown)
  if shown then methods.Show(self) else methods.Hide(self) end
end

function methods.SetText(self, text) self._text = text and tostring(text) or "" end
function methods.GetText(self) return self._text or "" end
function methods.GetStringWidth(self) return #(self._text or "") * 6 end
function methods.HasFocus(self) return self._focus or false end
function methods.ClearFocus(self) self._focus = false end

function methods.SetHitRectInsets(self, left, right, top, bottom) self._hit = { left, right, top, bottom } end

function methods.SetValue(self, value)
  self._value = value
  if self._scripts.OnValueChanged then self._scripts.OnValueChanged(self, value, false) end
end
function methods.GetValue(self) return self._value end

function methods.SetTextColor(self, r, g, b, a) self._color = { r, g, b, a } end

-- replaces the no-op from the list at the top, so that a test can tell whether a frame hears the mouse
function methods.EnableMouse(self, enabled) self._mouse = enabled and true or false end

-- the same for the border colour, which marks a state that is otherwise easy to overlook
function methods.SetBackdropBorderColor(self, r, g, b, a) self._border = { r, g, b, a } end

function methods.SetOwner(self, owner) self._owner, self._lines = owner, {} end
function methods.IsOwned(self, owner) return self._owner == owner end
function methods.AddLine(self, text) self._lines[#self._lines + 1] = text end

-- Uppercase keys are widget methods; anything else is a field the addon may probe.
local widgetMeta = {
  __index = function(self, key)
    local allowed = rawget(self, "_allowed")
    if allowed[key] then return methods[key] end
    if type(key) == "string" and key:match("^%u") then
      error("unstubbed method " .. key, 2)
    end
  end,
}

newWidget = function(w, kind, parent, template)
  local allowed = assert(ALLOWED[kind], "unstubbed widget type " .. tostring(kind))
  if template == "BackdropTemplate" then
    local extended = set(BACKDROP)
    for name in pairs(allowed) do extended[name] = true end
    allowed = extended
  end
  local secure = template == "SecureActionButtonTemplate"
  if secure then
    local extended = set("SetAttribute GetAttribute")
    for name in pairs(allowed) do extended[name] = true end
    allowed = extended
  end
  return setmetatable({
    _w = w, _kind = kind, _parent = parent, _allowed = allowed,
    _shown = true, _scripts = {}, _events = {}, _points = {},
    _secure = secure or nil, _attrs = secure and {} or nil,
  }, widgetMeta)
end

local function isVisible(widget)
  while widget do
    if not widget._shown then return false end
    widget = widget._parent
  end
  return true
end

local function coins(copper)
  return string.format("%dg %ds %dc",
    math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100)
end

local function parseCoins(text)
  local sign, g, s, c = text:match("^(%-?)(%d+)g (%d+)s (%d+)c$")
  assert(g, "not a money text: " .. text)
  local copper = g * 10000 + s * 100 + c
  return sign == "-" and -copper or copper
end

local Instance = {}
Instance.__index = Instance

function Instance:fire(event, ...)
  for _, frame in ipairs(self.frames) do
    if frame._events[event] and frame._scripts.OnEvent then
      frame._scripts.OnEvent(frame, event, ...)
    end
  end
end

function Instance:chat(event, msg, sender, guid)
  self:fire(event, msg, sender, nil, nil, nil, nil, nil, nil, nil, nil, nil, guid)
end

function Instance:slash(input)
  assert(SLASH_MAGEMONEYMAKER1 == "/mmm", "SLASH_MAGEMONEYMAKER1")
  assert(SLASH_MAGEMONEYMAKER2 == "/magemoneymaker", "SLASH_MAGEMONEYMAKER2")
  SlashCmdList.MAGEMONEYMAKER(input)
end

-- Tickers run at their due time so that callbacks see a consistent clock.
function Instance:advance(seconds)
  local target = self.state.time + seconds
  while true do
    local due
    for _, ticker in ipairs(self.tickers) do
      if ticker.next <= target and (not due or ticker.next < due.next) then due = ticker end
    end
    if not due then break end
    self.state.time = due.next
    due.next = due.next + due.interval
    due.fn()
  end
  self.state.time = target
end

function Instance:join(name)
  local members = self.state.group.members
  members[#members + 1] = name
  self:fire("GROUP_ROSTER_UPDATE")
end

function Instance:leave(name)
  local members = self.state.group.members
  for i = #members, 1, -1 do
    if members[i] == name then table.remove(members, i) end
  end
  self:fire("GROUP_ROSTER_UPDATE")
end

-- moves the player in world coordinates (yards); map stays unless given
function Instance:moveTo(x, y, map)
  self.state.pos.x, self.state.pos.y = x, y
  self.state.pos.map = map or self.state.pos.map
end

-- the disable event still allows secure changes; the enable event comes after lockdown ends
function Instance:combat(on)
  if on then
    self:fire("PLAYER_REGEN_DISABLED")
    self.state.combat = true
  else
    self.state.combat = false
    self:fire("PLAYER_REGEN_ENABLED")
  end
end

function Instance:cast(spellID)
  self:fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", spellID)
end

function Instance:learn(spellID)
  self.state.known[spellID] = true
  self:fire("SPELLS_CHANGED")
end

function Instance:buy(index, qty)
  local before = self.state.money
  BuyMerchantItem(index, qty)
  if self.state.money ~= before then self:fire("PLAYER_MONEY") end
end

function Instance:spend(copper)
  self.state.money = self.state.money - copper
  self:fire("PLAYER_MONEY")
end

function Instance:earn(copper)
  self.state.money = self.state.money + copper
  self:fire("PLAYER_MONEY")
end

function Instance:secret(value)
  local function forbidden() error("operation on a secret value", 2) end
  local secret = setmetatable({}, {
    __concat = forbidden, __index = forbidden, __lt = forbidden, __le = forbidden,
    __add = forbidden, __sub = forbidden, __call = forbidden,
  })
  self.secrets[secret] = value
  return secret
end

function Instance:db()
  return MageMoneyMakerDB
end

function Instance:frame(name)
  return assert(self.named[name], "no frame named " .. name)
end

local function isWithin(widget, container)
  while widget do
    if widget == container then return true end
    widget = widget._parent
  end
  return false
end

function Instance:byText(text, container)
  local found, seen = {}, {}
  for _, fs in ipairs(self.fontStrings) do
    if fs._text == text and not seen[fs._parent] and (not container or isWithin(fs, container)) then
      seen[fs._parent] = true
      found[#found + 1] = fs._parent
    end
  end
  assert(#found == 1, #found .. " widgets carry the text " .. text)
  return found[1]
end

function Instance:click(widget, button)
  local handler = assert(widget._scripts.OnClick, "widget has no OnClick")
  self.state.hardware = true
  local success, message = pcall(handler, widget, button or "LeftButton")
  self.state.hardware = false
  if not success then error(message, 0) end
end

function Instance:type(editbox, text)
  editbox:SetText(text)
  editbox._scripts.OnTextChanged(editbox, true)
end

function Instance:focus(editbox)
  editbox._focus = true
  editbox._scripts.OnEditFocusGained(editbox)
end

function Instance:blur(editbox)
  editbox._focus = false
  editbox._scripts.OnEditFocusLost(editbox)
end

function Instance:hover(widget)
  widget._scripts.OnEnter(widget)
end

function Instance:tooltip()
  return GameTooltip._lines
end

function Instance:drag(grip, fromX, toX)
  self.state.cursor.x = fromX
  grip._scripts.OnMouseDown(grip, "LeftButton")
  self.state.cursor.x = toX
  grip._scripts.OnUpdate(grip, 0.01)
  grip._scripts.OnMouseUp(grip, "LeftButton")
end

function Instance:allText()
  local texts = {}
  for _, fs in ipairs(self.fontStrings) do
    if fs._text and fs._text ~= "" and isVisible(fs) then texts[#texts + 1] = fs._text end
  end
  return texts
end

function Instance:textsOf(widget)
  local texts = {}
  for _, fs in ipairs(self.fontStrings) do
    if fs._parent == widget then texts[#texts + 1] = fs._text end
  end
  return texts
end

-- The session figures live in memory only, so they are read from the window.
function Instance:session()
  local window = self:frame("MageMoneyMakerFrame")
  local wasShown = window:IsShown()
  if not wasShown then self:slash("") end
  self:click(self:byText("Sitzung"))
  local result = {}
  local function value(fs) return self:textsOf(fs._parent)[2] end
  for _, fs in ipairs(self.fontStrings) do
    local text = fs._text or ""
    local trades = text:match("^Einnahmen %((%d+) Trades%)$")
    local runes = text:match("^Runen %((%d+) gekauft%)$")
    if trades then
      result.trades, result.income = tonumber(trades), parseCoins(value(fs))
    elseif runes then
      result.runesBought, result.spent = tonumber(runes), parseCoins(value(fs))
    elseif text == "Portale gewirkt" then
      result.portals = tonumber(value(fs))
    end
  end
  if not wasShown then self:slash("") end
  return result
end

-- calls of key ("InviteUnit", "SendChatMessage", "ConvertToRaid") without a hardware event are
-- refused from now on; with later the event waits for Instance:flush
function Instance:refuse(key, later, event)
  self.refusals = self.refusals or {}
  self.queued = self.queued or {}
  self.refusals[key] = { later = later, event = event or "ADDON_ACTION_BLOCKED" }
end

function Instance:flush()
  local queued = self.queued or {}
  self.queued = {}
  for _, event in ipairs(queued) do self:fire(unpack(event)) end
end

local function install(w, opts)
  local state = w.state

  local function createFrame(kind, name, parent, template)
    local frame = newWidget(w, kind, parent, template)
    w.frames[#w.frames + 1] = frame
    if name then
      w.named[name] = frame
      _G[name] = frame
    end
    return frame
  end

  CreateFrame = createFrame
  UIParent = newWidget(w, "Frame")
  UIParent:SetSize(1366, 768)
  GameTooltip = newWidget(w, "GameTooltip")
  GameTooltip._lines = {}
  GameTooltip_Hide = function() GameTooltip:Hide() end
  STANDARD_TEXT_FONT = "Fonts/FRIZQT__.TTF"
  UISpecialFrames = {}
  tinsert = table.insert
  wipe = function(t)
    for k in pairs(t) do t[k] = nil end
    return t
  end
  date = function(format)
    assert(format == "%Y-%m-%d", "unstubbed date format")
    return state.date
  end
  print = function(...)
    local parts = {}
    for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
    w.printed[#w.printed + 1] = table.concat(parts, " ")
  end

  -- noLookup mimics a client whose UnitInParty does not know the string it was given
  local function member(name)
    if state.group.noLookup then return false end
    for _, other in ipairs(state.group.members) do
      if other == name then return true end
    end
    return false
  end

  GetCursorPosition = function() return state.cursor.x, state.cursor.y end
  GetTime = function() return state.time end
  GetMoney = function() return state.money end
  UnitName = function(unit)
    local function split(full)
      local first, surname = full:match("^(.-)[%- ](.+)$")
      if first then return first, surname end
      return full
    end
    if unit == "player" then return split(opts.player) end
    if unit == "NPC" then return state.trade.name, state.trade.realm end
    local kind, index = unit:match("^(%a+)(%d+)$")
    if kind ~= "party" and kind ~= "raid" then return end
    index = tonumber(index)
    -- the player takes the raid slot after the other members
    if kind == "raid" and index == #state.group.members + 1 then return split(opts.player) end
    local name = state.group.members[index]
    if name == nil or w.secrets[name] ~= nil then return name end
    return split(name)
  end
  UnitIsUnit = function(a, b)
    return a == b or (b == "player" and a == "raid" .. (#state.group.members + 1))
  end
  UnitFactionGroup = function() return opts.faction end
  IsInGroup = function() return #state.group.members > 0 end
  IsInRaid = function() return state.group.raid and IsInGroup() end
  GetNumGroupMembers = function() return IsInGroup() and #state.group.members + 1 or 0 end
  UnitIsGroupLeader = function() return state.group.leader end
  UnitIsGroupAssistant = function() return state.group.assistant end
  UnitInParty = member
  UnitInRaid = function(name) return state.group.raid and member(name) end
  Ambiguate = function(name, context)
    assert(context == "none", "unstubbed Ambiguate context")
    local short, realm = name:match("^(.-)%-(.+)$")
    if realm == opts.realm then return short end
    return name
  end
  -- a number is a joined channel; { id = n } is an id without a name, as outside a city
  GetChannelName = function(name)
    local channel = state.channels[name]
    if type(channel) == "table" then return channel.id, nil end
    if channel then return channel, name end
    return 0
  end
  issecretvalue = function(value) return w.secrets[value] ~= nil end
  hooksecurefunc = function(name, hook)
    local original = _G[name]
    _G[name] = function(...)
      original(...)
      hook(...)
    end
  end
  BuyMerchantItem = function(index, qty)
    local item = state.merchant.items[index]
    if item and not state.merchant.fail then
      state.money = state.money - math.floor(item.price / item.stack * (qty or item.stack) + 0.5)
    end
  end
  GetMerchantItemID = function(index)
    local item = state.merchant.items[index]
    return item and item.id
  end
  GetTargetTradeMoney = function() return state.trade.money end
  GetPlayerTradeMoney = function() return state.trade.given or 0 end
  PlaySound = function(id) w.sounds[#w.sounds + 1] = id end
  SOUNDKIT = { READY_CHECK = 8960 }
  ERR_TRADE_COMPLETE = "Trade complete."
  ERR_TRADE_CANCELLED = "Trade cancelled."
  UNKNOWNOBJECT = "Unknown"
  ERR_ALREADY_IN_GROUP_S = "%s is already in a group."
  ERR_DECLINE_GROUP_S = "%s declines your group invitation."
  ERR_BAD_PLAYER_NAME_S = "Cannot find player '%s'."
  UnitClass = function() return opts.class, opts.class end
  InCombatLockdown = function() return state.combat end
  if opts.position == "unit" then
    UnitPosition = function(unit)
      if unit ~= "player" then return nil end
      return state.pos.y, state.pos.x, 0, state.pos.map
    end
  elseif opts.position == "map" then
    C_Map = {
      GetBestMapForUnit = function() return 1415 end,
      GetPlayerMapPosition = function() return { GetXY = function() return 0.5, 0.5 end } end,
      GetWorldPosFromMapPos = function()
        return state.pos.map, { GetXY = function() return state.pos.x, state.pos.y end }
      end,
    }
  else
    assert(opts.position == "none", "unknown position mode")
  end
  if opts.raidMarks ~= false then
    SetRaidTarget = function(unit, icon)
      if opts.markFails then error("blocked") end
      w.markCalls[#w.markCalls + 1] = { unit, icon }
      -- Classic toggles an icon off when it is set twice on the same unit
      if icon == 0 or w.marks[unit] == icon then
        w.marks[unit] = nil
      else
        w.marks[unit] = icon
      end
    end
    GetRaidTargetIndex = function(unit) return w.marks[unit] end
  end
  geterrorhandler = function()
    return function(message) w.errors[#w.errors + 1] = message end
  end
  SlashCmdList = {}
  C_Timer = {
    After = function() w.timers = w.timers + 1 end,
    NewTimer = function()
      w.timers = w.timers + 1
      return { Cancel = nothing }
    end,
    NewTicker = function(interval, fn)
      w.tickers[#w.tickers + 1] = { interval = interval, fn = fn, next = state.time + interval }
      return { Cancel = nothing }
    end,
  }

  local function invite(name) w.invites[#w.invites + 1] = name end

  local function uninvite(name, a, b)
    assert(state.hardware, "uninvite without hardware event")
    w.kicks[#w.kicks + 1] = name
    w.kickArgs[#w.kicks] = { a, b }
  end

  local function leaveParty()
    assert(state.hardware, "leave without hardware event")
    w.leaves = w.leaves + 1
  end

  local function send(text, kind, language, target)
    assert(type(text) == "string", "chat message is not a string")
    assert(#text <= 255, "chat message is longer than 255 bytes")
    local unescaped = text:gsub("||", ""):gsub("|[crHh]", "")
    assert(not unescaped:find("|", 1, true), "invalid escape code in chat message")
    if kind == "WHISPER" then
      assert(target, "whisper without target")
      if state.whisperError then error(state.whisperError) end
    end
    local log = (PUBLIC[kind] and not state.hardware) and w.blocked or w.sent
    log[#log + 1] = { text, kind, language, target }
  end

  local function known(spellID) return state.known[spellID] or false end
  local function itemCount(itemID) return state.items[itemID] or 0 end
  local function metadata(_, field)
    if field == "Version" then return opts.version end
  end

  if opts.api == "legacy" then
    InviteUnit = invite
    UninviteUnit = uninvite
    LeaveParty = leaveParty
    SendChatMessage = send
    IsSpellKnown = known
    GetItemCount = itemCount
    GetAddOnMetadata = metadata
    GetCoinTextureString = coins
    GetMerchantItemInfo = function(index)
      local item = state.merchant.items[index]
      if item then return "item", 134400, item.price, item.stack end
    end
  else
    assert(opts.api == "modern", "unknown api mode")
    C_PartyInfo = {
      InviteUnit = invite,
      UninviteUnit = uninvite,
      LeaveParty = leaveParty,
      IsGUIDInGroup = function(guid) return state.group.guids and state.group.guids[guid] or false end,
      ConvertToRaid = function()
        w.raidConversions = w.raidConversions + 1
        state.group.raid = true
      end,
    }
    C_ChatInfo = { SendChatMessage = send }
    C_SpellBook = { IsSpellKnown = known }
    C_Item = { GetItemCount = itemCount }
    C_AddOns = { GetAddOnMetadata = metadata }
    C_CurrencyInfo = { GetCoinTextureString = coins }
    C_Spell = { GetSpellTexture = function(spellID) return spellID end }
    C_MerchantFrame = {
      GetItemInfo = function(index)
        local item = state.merchant.items[index]
        if item then return { price = item.price, stackCount = item.stack } end
      end,
    }
  end

  -- the client refuses a protected call without a hardware event silently: no Lua error,
  -- ADDON_ACTION_BLOCKED instead, while the call runs or later (Instance:refuse, Instance:flush)
  local function refusable(key, prefix, fn)
    return function(...)
      local how = w.refusals and w.refusals[key]
      if how and not state.hardware then
        local event = { how.event, ADDON, prefix .. key .. "()" }
        if how.later then
          w.queued[#w.queued + 1] = event
        else
          w:fire(unpack(event))
        end
        return
      end
      return fn(...)
    end
  end
  if opts.api == "legacy" then
    InviteUnit = refusable("InviteUnit", "", InviteUnit)
    SendChatMessage = refusable("SendChatMessage", "", SendChatMessage)
  else
    C_PartyInfo.InviteUnit = refusable("InviteUnit", "C_PartyInfo.", C_PartyInfo.InviteUnit)
    C_PartyInfo.ConvertToRaid = refusable("ConvertToRaid", "C_PartyInfo.", C_PartyInfo.ConvertToRaid)
    C_ChatInfo.SendChatMessage = refusable("SendChatMessage", "C_ChatInfo.", C_ChatInfo.SendChatMessage)
  end
end

local DEFAULT_OPTS = {
  faction = "Horde", player = "Mage", realm = "Home", known = { 11417, 11418, 10140 },
  members = {}, money = 1000000, api = "modern", login = true, time = 1000,
  date = "2026-12-05", channels = { Trade = 2 }, version = "1.9.1", class = "MAGE",
  position = "unit", raidMarks = true,
}

local function copy(value)
  if type(value) ~= "table" then return value end
  local result = {}
  for k, v in pairs(value) do result[k] = copy(v) end
  return result
end

function Wow.boot(options)
  local opts = {}
  for k, v in pairs(DEFAULT_OPTS) do opts[k] = copy(v) end
  for k, v in pairs(options or {}) do opts[k] = v end

  local w = setmetatable({
    state = {
      time = opts.time, date = opts.date, money = opts.money, known = {},
      group = { members = copy(opts.members), leader = true, assistant = false, raid = false },
      trade = { money = 0 },
      cursor = { x = 0, y = 0 },
      merchant = { items = {}, fail = false },
      channels = copy(opts.channels), items = {}, hardware = false, whisperError = nil,
      combat = false, pos = { x = 0, y = 0, map = 1 },
    },
    invites = {}, kicks = {}, kickArgs = {}, leaves = 0, sent = {}, blocked = {}, printed = {}, sounds = {},
    raidConversions = 0, timers = 0, errors = {}, failEvents = opts.failEvents or {},
    frames = {}, named = {}, fontStrings = {}, tickers = {}, marks = {}, markCalls = {},
    secrets = setmetatable({}, { __mode = "k" }),
  }, Instance)
  for _, spellID in ipairs(opts.known) do w.state.known[spellID] = true end

  for _, name in ipairs(STUBS) do _G[name] = nil end
  install(w, opts)
  -- functions this client lacks, such as "C_PartyInfo.UninviteUnit" or "InviteUnit"
  for _, name in ipairs(opts.without or {}) do
    local library, field = name:match("^(.-)%.(.+)$")
    if library then
      if _G[library] then _G[library][field] = nil end
    else
      _G[name] = nil
    end
  end
  MageMoneyMakerDB = opts.db

  local ns = {}
  for _, path in ipairs(Wow.tocFiles(ROOT)) do
    assert(loadfile(ROOT .. "/" .. path))(ADDON, ns)
  end
  w:fire("ADDON_LOADED", ADDON)
  if opts.login then w:fire("PLAYER_LOGIN") end
  return w
end

return Wow
