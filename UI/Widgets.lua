local _, ns = ...

local WHITE = "Interface\\Buttons\\WHITE8x8"
local W, PAD = 270, 8
local INNER = W - 2 * PAD

local C = {
  bg      = { 0.055, 0.059, 0.067, 0.96 },
  panel   = { 0.086, 0.090, 0.102, 1 },
  hover   = { 0.115, 0.120, 0.135, 1 },
  border  = { 0.165, 0.173, 0.192, 1 },
  text    = { 0.93, 0.93, 0.94, 1 },
  muted   = { 0.52, 0.54, 0.58, 1 },
  accent  = { 0.96, 0.76, 0.32, 1 },
  accentBg = { 0.96, 0.76, 0.32, 0.12 },
  green   = { 0.36, 0.80, 0.50, 1 },
  red     = { 0.90, 0.38, 0.38, 1 },
}
local WARN = { 0.35, 0.13, 0.11, 1 }
local NOT_MAGE = "Auf diesem Charakter bleibt der Scanner aus."

local Widgets = { C = C, W = W, PAD = PAD, INNER = INNER, WHITE = WHITE, checks = {}, fields = {} }
ns.Widgets = Widgets

local function Changed()
  if Widgets.onChange then Widgets.onChange() end
end

local function Flat(f, bg, border)
  if not f.SetBackdrop then Mixin(f, BackdropTemplateMixin) end
  f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
  f:SetBackdropColor(unpack(bg))
  f:SetBackdropBorderColor(unpack(border or C.border))
end

local function Text(parent, size, color, justify)
  local fs = parent:CreateFontString(nil, "OVERLAY")
  fs:SetFont(STANDARD_TEXT_FONT, size, "")
  fs:SetTextColor(unpack(color or C.text))
  if justify then fs:SetJustifyH(justify) end
  return fs
end

local function Line(parent, y)
  local t = parent:CreateTexture(nil, "ARTWORK")
  t:SetTexture(WHITE)
  t:SetVertexColor(unpack(C.border))
  t:SetHeight(1)
  t:SetPoint("TOPLEFT", 0, y)
  t:SetPoint("TOPRIGHT", 0, y)
end

local function Tooltip(owner, title, ...)
  local lines = { ... }
  owner:SetScript("OnEnter", function(self)
    if self.hoverBg then self:SetBackdropColor(unpack(C.hover)) end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(title, 1, 1, 1)
    for _, l in ipairs(lines) do GameTooltip:AddLine(l, 0.7, 0.7, 0.72, true) end
    GameTooltip:Show()
  end)
  owner:SetScript("OnLeave", function(self)
    GameTooltip:Hide()
    if self.hoverBg then Changed() end
  end)
end

local function Field(parent, w, label, get, set, tip)
  local e = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
  e:SetSize(w, 26)
  e:SetAutoFocus(false)
  e:SetMaxLetters(240)
  e:SetFont(STANDARD_TEXT_FONT, 11, "")
  e:SetTextColor(unpack(C.text))
  Flat(e, C.panel)
  e.label = Text(e, 10, C.muted)
  e.label:SetPoint("LEFT", 9, 0)
  e.label:SetText(label)
  e:SetTextInsets(math.ceil(e.label:GetStringWidth()) + 16, 8, 0, 0)
  e.get = get
  e:SetScript("OnEditFocusGained", function(self)
    self.original = self:GetText()
    self:SetBackdropBorderColor(unpack(C.accent))
  end)
  e:SetScript("OnEditFocusLost", function(self)
    self:SetBackdropBorderColor(unpack(C.border))
    set(self:GetText())
  end)
  e:SetScript("OnTextChanged", function(self, user) if user then set(self:GetText()) end end)
  e:SetScript("OnEnterPressed", e.ClearFocus)
  -- the fields save while typing, so the saved value is put back as well
  e:SetScript("OnEscapePressed", function(self)
    if self.original then
      self:SetText(self.original)
      set(self.original)
    end
    self:ClearFocus()
  end)
  if tip then
    e:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:AddLine(label, 1, 1, 1)
      GameTooltip:AddLine(tip, 0.7, 0.7, 0.72, true)
      GameTooltip:Show()
    end)
    e:SetScript("OnLeave", GameTooltip_Hide)
  end
  Widgets.fields[#Widgets.fields + 1] = e
  return e
end

local function ClearFocus()
  for _, e in ipairs(Widgets.fields) do
    if e:HasFocus() then e:ClearFocus() end
  end
end

local function StatusPill(parent)
  local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
  b.dot = b:CreateTexture(nil, "OVERLAY")
  b.dot:SetTexture(WHITE)
  b.dot:SetSize(6, 6)
  -- "Kein Magier" is longer than the usual labels and needs a tighter dot
  b.dot:SetPoint("LEFT", ns.Inviter.notMage and 5 or 10, 0)
  b.text = Text(b, 11)
  b.text:SetPoint("LEFT", b.dot, "RIGHT", 7, 0)
  b:SetScript("OnClick", function()
    -- the setting is account-wide, another character must not flip it
    if ns.Inviter.notMage then return end
    local s = ns.Settings.db
    s.enabled = not s.enabled
    Changed()
  end)
  Tooltip(b, "Scanner", ns.Inviter.notMage and NOT_MAGE or "Klick: Einladungen an- oder ausschalten.")
  return b
end

local function StyleStatus(b, on)
  local notMage = ns.Inviter.notMage
  on = on and not notMage
  local color = on and C.green or C.muted
  if on then
    Flat(b, { 0.36, 0.80, 0.50, 0.12 }, { 0.36, 0.80, 0.50, 0.6 })
  else
    Flat(b, C.panel, C.border)
  end
  b.dot:SetVertexColor(unpack(color))
  b.text:SetText(notMage and "Kein Magier" or on and "Aktiv" or "Pausiert")
  b.text:SetTextColor(unpack(color))
end

-- while a fresh portal locks the advert, the same button releases the lock
local function StyleAd(b, on)
  local locked = ns.PortalLock:IsLocked()
  b.locked = locked
  if locked then
    -- release works also while the scanner is paused
    b.paused = false
    b.text:SetText("Freigeben")
    Flat(b, C.panel, C.red)
    b.text:SetTextColor(unpack(C.red))
    return
  end
  b.text:SetText(b.label)
  on = on and not ns.Inviter.notMage
  b.paused = not on
  Flat(b, C.panel, on and C.accent or C.border)
  b.text:SetTextColor(unpack(on and C.accent or C.muted))
end

-- the click handler must call PostAd directly: public chat requires a hardware event
local function AdButton(parent, label)
  local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
  b.label = label
  b.text = Text(b, 12)
  b.text:SetPoint("CENTER")
  b.text:SetText(label)
  b:SetScript("OnClick", function(self)
    if ns.PortalLock:IsLocked() then
      ns.PortalLock:Release()
      self.releasedAt = GetTime()
      Changed()
      return
    end
    -- the lock ended by itself while the button still offered release: the click counts as an
    -- advert click, with the paused state read anew (release forced it off)
    if self.locked then
      StyleAd(self, ns.Settings.db.enabled)
      Changed()
    end
    -- a double click on release must not post right after it
    if self.releasedAt and GetTime() - self.releasedAt < 1 then return end
    if self.paused then return end
    ns.Messages:PostAd()
  end)
  b:SetScript("OnEnter", function(self)
    if not self.paused then self:SetBackdropColor(unpack(C.hover)) end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local locked, distance = ns.PortalLock:IsLocked()
    if locked then
      GameTooltip:AddLine("Freigeben", 1, 1, 1)
      local reason = distance
        and ("Portal in der Nähe (" .. distance .. " yd): Werbung und automatische Einladungen gesperrt.")
        or "Portal gewirkt: Werbung und automatische Einladungen gesperrt."
      GameTooltip:AddLine(reason, 0.7, 0.7, 0.72, true)
      GameTooltip:AddLine("Klick: Sperre aufheben.", 0.7, 0.7, 0.72, true)
      GameTooltip:Show()
      return
    end
    GameTooltip:AddLine(self.paused and "Werbung" or "Vorschau", 1, 1, 1)
    local line = ns.Inviter.notMage and NOT_MAGE
      or self.paused and "Pausiert: ein Klick auf den Status schaltet wieder ein."
      or ns.Messages:BuildAd() or "Kein Service aktiv."
    GameTooltip:AddLine(line, 0.7, 0.7, 0.72, true)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function(self)
    self:SetBackdropColor(unpack(C.panel))
    GameTooltip:Hide()
  end)
  StyleAd(b, true)
  return b
end

local function StyleButton(b, disabled, warn)
  b.disabled, b.warn = disabled and true or false, warn and true or false
  Flat(b, (b.warn and not b.disabled) and WARN or C.panel, b.highlight and C.accent or C.border)
  b.text:SetTextColor(unpack(b.disabled and C.muted or b.color or C.text))
end

-- a real Disable() would also swallow the tooltip that explains why
local function Button(parent, label, onClick, tip)
  local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
  b.text = Text(b, 11)
  b.text:SetPoint("CENTER")
  b.text:SetText(label)
  b.title = label
  StyleButton(b, false)
  b:SetScript("OnClick", function(self, button)
    if self.disabled then return end
    onClick(self, button)
  end)
  b.ShowTooltip = function(self)
    if not self.disabled then self:SetBackdropColor(unpack(C.hover)) end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(self.title, 1, 1, 1)
    local line = self.disabled and self.reason or self.tip or tip
    if line then GameTooltip:AddLine(line, 0.7, 0.7, 0.72, true) end
    GameTooltip:Show()
  end
  b:SetScript("OnEnter", b.ShowTooltip)
  b:SetScript("OnLeave", function(self)
    StyleButton(self, self.disabled, self.warn)
    GameTooltip:Hide()
  end)
  return b
end

local function StyleCheck(b, on)
  b.box:SetVertexColor(unpack(on and C.accent or C.border))
  b.text:SetTextColor(unpack(on and C.text or C.muted))
end

local function Check(parent, label, get, set, tip)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize((INNER - 8) / 2, 18)
  b.box = b:CreateTexture(nil, "ARTWORK")
  b.box:SetTexture(WHITE)
  b.box:SetSize(10, 10)
  b.box:SetPoint("LEFT", 0, 0)
  b.text = Text(b, 11, C.text, "LEFT")
  b.text:SetPoint("LEFT", 16, 0)
  b.text:SetText(label)
  b.get = get
  b:SetScript("OnClick", function() set(not get()); Changed() end)
  if tip then Tooltip(b, label, tip) end
  Widgets.checks[#Widgets.checks + 1] = b
  return b
end

Widgets.Flat, Widgets.Text, Widgets.Line = Flat, Text, Line
Widgets.StatusPill, Widgets.StyleStatus = StatusPill, StyleStatus
Widgets.AdButton, Widgets.StyleAd = AdButton, StyleAd
Widgets.Tooltip, Widgets.Field, Widgets.ClearFocus = Tooltip, Field, ClearFocus
Widgets.Button, Widgets.StyleButton = Button, StyleButton
Widgets.Check, Widgets.StyleCheck = Check, StyleCheck
