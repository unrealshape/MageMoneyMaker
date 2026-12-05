local _, ns = ...

local Widgets = ns.Widgets
local C, WHITE = Widgets.C, Widgets.WHITE

local Scaling = {}
ns.Scaling = Scaling

-- anchor offsets are measured in the frame's own scale, so they change with it
function Scaling.Apply(frame, percent)
  local old, left, top = frame:GetScale(), frame:GetLeft(), frame:GetTop()
  local new = percent / 100
  frame:SetScale(new)
  if not (left and top) then return nil end
  local x, y = left * old / new, top * old / new
  frame:ClearAllPoints()
  frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
  return { "TOPLEFT", "BOTTOMLEFT", x, y }
end

function Scaling.Grip(frame, baseWidth, onScale, onDone)
  local grip = CreateFrame("Button", nil, frame)
  grip:SetSize(12, 12)
  grip:SetPoint("BOTTOMRIGHT", -1, 1)
  for _, dot in ipairs({ { 8, 2 }, { 5, 2 }, { 8, 5 } }) do
    local t = grip:CreateTexture(nil, "OVERLAY")
    t:SetTexture(WHITE)
    t:SetVertexColor(unpack(C.muted))
    t:SetSize(2, 2)
    t:SetPoint("BOTTOMLEFT", dot[1], dot[2])
  end

  local dragging, changed, last, offset = false, false, nil, 0

  local function Cursor()
    return GetCursorPosition() / UIParent:GetEffectiveScale()
  end
  local function LeftUi()
    return frame:GetLeft() * frame:GetScale()
  end

  grip:SetScript("OnMouseDown", function()
    dragging, changed = true, false
    last = ns.Settings.SnapScale(frame:GetScale() * 100)
    -- the cursor sits somewhere on the grip, not exactly on the right edge
    offset = Cursor() - (LeftUi() + baseWidth * frame:GetScale())
  end)
  grip:SetScript("OnUpdate", function()
    if not dragging then return end
    local percent = ns.Settings.SnapScale((Cursor() - offset - LeftUi()) / baseWidth * 100)
    if percent ~= last then
      last, changed = percent, true
      onScale(percent)
    end
  end)
  grip:SetScript("OnMouseUp", function()
    dragging = false
    if changed then onDone(last) end
    changed = false
  end)
  -- closing the window mid-drag would never deliver OnMouseUp
  grip:SetScript("OnHide", function() dragging = false end)
  grip:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Größe ändern", 1, 1, 1)
    GameTooltip:AddLine("Ziehen: 70 bis 130 %.", 0.7, 0.7, 0.72, true)
    GameTooltip:Show()
  end)
  grip:SetScript("OnLeave", function() GameTooltip:Hide() end)

  frame.grip = grip
  return grip
end
