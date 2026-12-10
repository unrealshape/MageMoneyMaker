local _, ns = ...

local Widgets, Window = ns.Widgets, ns.Window
local C, WHITE = Widgets.C, Widgets.WHITE
local Flat, Text, Tooltip = Widgets.Flat, Widgets.Text, Widgets.Tooltip

local Bar = {}
ns.Bar = Bar

local PAD, GAP, GRIP, BUTTON_H = 8, 6, 14, 24
local STATUS_W, AD_W, GROUP_W, REQUEST_W, WINDOW_W = 84, 78, 66, 84, 70

local frame, statusButton, adButton, groupButton, requestButton, windowButton
local groupDrop, groupPanel, requestDrop, requestPanel

local function Place(button, width, x)
  button:SetSize(width, BUTTON_H)
  button:SetPoint("LEFT", x, 0)
  return x + width + GAP
end

-- the list opens away from the nearer screen edge
local function AnchorDropdown(drop)
  local top = frame:GetTop()
  local lower = top
    and (top - frame:GetHeight() / 2) * frame:GetEffectiveScale()
      < UIParent:GetHeight() * UIParent:GetEffectiveScale() / 2
  drop:ClearAllPoints()
  if lower then
    drop:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", 0, 2)
  else
    drop:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 0, -2)
  end
end

-- both lists share the same spot, so only one is open
local function Toggle(drop, panel, other)
  other:Hide()
  drop:SetShown(not drop:IsShown())
  if drop:IsShown() then
    AnchorDropdown(drop)
    panel:Refresh()
  end
  if not groupDrop:IsShown() then groupPanel:ReleaseTargets() end
end

local function ToggleGroup()
  Toggle(groupDrop, groupPanel, requestDrop)
end

local function ToggleRequests()
  Toggle(requestDrop, requestPanel, groupDrop)
end

-- child of the bar, so hiding the bar hides the list with it
local function CreateDropdown(width, height)
  local drop = CreateFrame("Frame", nil, frame, "BackdropTemplate")
  drop:SetSize(width, height + 2 * PAD)
  drop:EnableMouse(true)
  Flat(drop, C.bg)
  drop:Hide()
  return drop
end

local function CreateDropdowns(width)
  groupDrop = CreateDropdown(width, ns.GroupPanel.HEIGHT)
  groupPanel = ns.GroupPanel.Create(groupDrop, width - 2 * PAD, "Verlassen")
  groupPanel:SetPoint("TOPLEFT", PAD, -PAD)

  requestDrop = CreateDropdown(width, ns.RequestPanel.HEIGHT)
  requestPanel = ns.RequestPanel.Create(requestDrop, width - 2 * PAD)
  requestPanel:SetPoint("TOPLEFT", PAD, -PAD)
end

-- the buttons swallow the mouse, so the grip and a wide margin are what can be dragged
local function CreateGrip()
  for column = 0, 1 do
    for row = -1, 1 do
      local dot = frame:CreateTexture(nil, "ARTWORK")
      dot:SetTexture(WHITE)
      dot:SetVertexColor(unpack(C.muted))
      dot:SetSize(2, 2)
      dot:SetPoint("LEFT", PAD + column * 4, row * 5)
    end
  end
end

function Bar.Create()
  if frame then return end
  local s = ns.Settings.db

  -- not in UISpecialFrames: the bar has to survive Escape
  frame = CreateFrame("Frame", "MageMoneyMakerBar", UIParent, "BackdropTemplate")
  frame:SetFrameStrata("HIGH")
  frame:SetClampedToScreen(true)
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", function() frame:StartMoving() end)
  frame:SetScript("OnDragStop", function()
    frame:StopMovingOrSizing()
    local p, _, rp, x, y = frame:GetPoint()
    s.barPos = { p, rp, x, y }
    AnchorDropdown(groupDrop)
    AnchorDropdown(requestDrop)
  end)
  -- a drag or an edit in progress would otherwise survive the hide
  frame:SetScript("OnHide", function()
    frame:StopMovingOrSizing()
    Widgets.ClearFocus()
    groupPanel:ReleaseTargets()
  end)
  Flat(frame, C.bg)
  if s.barPos then
    frame:SetPoint(s.barPos[1], UIParent, s.barPos[2], s.barPos[3], s.barPos[4])
  else
    frame:SetPoint("TOP", UIParent, "TOP", 0, -20)
  end
  CreateGrip()

  local x = PAD + GRIP
  statusButton = Widgets.StatusPill(frame)
  x = Place(statusButton, STATUS_W, x)
  adButton = Widgets.AdButton(frame, "Werbung")
  x = Place(adButton, AD_W, x)
  groupButton = Widgets.Button(frame, "Gruppe 0", ToggleGroup, "Klick: Gruppenliste öffnen oder schließen.")
  -- the label carries a count, the tooltip title must not freeze it
  groupButton.title = "Gruppe"
  x = Place(groupButton, GROUP_W, x)
  requestButton = Widgets.Button(frame, "Anfragen 0", ToggleRequests, "Klick: Anfragen öffnen oder schließen.")
  requestButton.title = "Anfragen"
  x = Place(requestButton, REQUEST_W, x)

  windowButton = CreateFrame("Button", nil, frame, "BackdropTemplate")
  windowButton.text = Text(windowButton, 11)
  windowButton.text:SetPoint("CENTER")
  windowButton.text:SetText("Fenster")
  windowButton.hoverBg = true
  windowButton:SetScript("OnClick", function() Window.Toggle() end)
  Tooltip(windowButton, "Fenster", "Klick: Fenster öffnen oder schließen.")
  x = Place(windowButton, WINDOW_W, x)

  local width = x - GAP + PAD
  frame:SetSize(width, BUTTON_H + 2 * PAD)
  CreateDropdowns(width)
  Bar.Refresh()
end

function Bar.Refresh()
  if not frame then return end
  local s = ns.Settings.db
  frame:SetShown(s.barShown)
  Widgets.StyleStatus(statusButton, s.enabled)
  Widgets.StyleAd(adButton, s.enabled)
  Flat(windowButton, C.panel, C.border)
  groupButton.text:SetText("Gruppe " .. ns.Group:Count())
  Widgets.StyleButton(groupButton, false)
  local waiting = ns.Requests:Count()
  requestButton.text:SetText("Anfragen " .. waiting)
  requestButton.highlight = waiting > 0
  requestButton.color = waiting > 0 and C.accent or nil
  Widgets.StyleButton(requestButton, false)
  if groupDrop:IsShown() then groupPanel:Refresh() end
  -- a hidden bar keeps its list flagged as shown; the buttons must not stay over it
  if not (frame:IsShown() and groupDrop:IsShown()) then groupPanel:ReleaseTargets() end
  if requestDrop:IsShown() then requestPanel:Refresh() end
end

local function RefreshViews()
  Window.Refresh()
  Bar.Refresh()
end

Widgets.onChange = RefreshViews
ns.Events.onChange = RefreshViews
ns.Events.onLogin = function()
  Window.Create()
  Bar.Create()
end
