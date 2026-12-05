local _, ns = ...

local Widgets, Window = ns.Widgets, ns.Window
local C, WHITE = Widgets.C, Widgets.WHITE
local Flat, Text, Tooltip = Widgets.Flat, Widgets.Text, Widgets.Tooltip

local Bar = {}
ns.Bar = Bar

local PAD, GAP, GRIP, BUTTON_H = 8, 6, 14, 24
local STATUS_W, AD_W, WINDOW_W = 84, 78, 70

local frame, statusButton, windowButton

local function Place(button, width, x)
  button:SetSize(width, BUTTON_H)
  button:SetPoint("LEFT", x, 0)
  return x + width + GAP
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
  frame:SetFrameStrata("MEDIUM")
  frame:SetClampedToScreen(true)
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", function() frame:StartMoving() end)
  frame:SetScript("OnDragStop", function()
    frame:StopMovingOrSizing()
    local p, _, rp, x, y = frame:GetPoint()
    s.barPos = { p, rp, x, y }
  end)
  Flat(frame, C.bg)
  if s.barPos then
    frame:SetPoint(s.barPos[1], UIParent, s.barPos[2], s.barPos[3], s.barPos[4])
  else
    frame:SetPoint("TOP", UIParent, "TOP", 0, -120)
  end
  CreateGrip()

  local x = PAD + GRIP
  statusButton = Widgets.StatusPill(frame)
  x = Place(statusButton, STATUS_W, x)
  x = Place(Widgets.AdButton(frame, "Werbung"), AD_W, x)

  windowButton = CreateFrame("Button", nil, frame, "BackdropTemplate")
  windowButton.text = Text(windowButton, 11)
  windowButton.text:SetPoint("CENTER")
  windowButton.text:SetText("Fenster")
  windowButton.hoverBg = true
  windowButton:SetScript("OnClick", function() Window.Toggle() end)
  Tooltip(windowButton, "Fenster", "Klick: Fenster öffnen oder schließen.")
  x = Place(windowButton, WINDOW_W, x)

  frame:SetSize(x - GAP + PAD, BUTTON_H + 2 * PAD)
  Bar.Refresh()
end

function Bar.Refresh()
  if not frame then return end
  local s = ns.Settings.db
  frame:SetShown(s.barShown)
  Widgets.StyleStatus(statusButton, s.enabled)
  Flat(windowButton, C.panel, C.border)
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
