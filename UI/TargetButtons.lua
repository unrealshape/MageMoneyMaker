local _, ns = ...

-- Secure buttons that target a group member on click. They are parented to UIParent and only
-- anchored over the addon's rows: a secure child would make the window and the bar protected
-- in combat. Every button is detached before combat lockdown begins.
local TargetButtons = { pool = {} }
ns.TargetButtons = TargetButtons

local pool = TargetButtons.pool

local function Busy()
  return InCombatLockdown and InCombatLockdown() and true or false
end

local function Off(button)
  button:Hide()
  button:ClearAllPoints()
end

local function Create()
  local b = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
  -- one click must target once, not on press and release
  b:RegisterForClicks("AnyUp")
  b:SetAttribute("type", "target")
  b:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(self.title or "", 1, 1, 1)
    GameTooltip:AddLine("Klick: anvisieren.", 0.7, 0.7, 0.72, true)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return b
end

-- false in combat: secure frames cannot be changed then
function TargetButtons.Attach(owner, index, anchor, unit, title)
  if Busy() then return false end
  pool[owner] = pool[owner] or {}
  local b = pool[owner][index]
  if not b then
    b = Create()
    pool[owner][index] = b
  end
  if b:GetAttribute("unit") ~= unit then b:SetAttribute("unit", unit) end
  b.title = title
  -- just above the owner, so windows stacked over the addon keep their clicks
  b:SetFrameStrata(owner:GetFrameStrata())
  b:SetFrameLevel(owner:GetFrameLevel() + 5)
  b:ClearAllPoints()
  b:SetPoint("TOPLEFT", anchor, "TOPLEFT", 0, 0)
  b:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", 0, 0)
  b:Show()
  return true
end

function TargetButtons.Detach(owner, index)
  if Busy() then return end
  local b = pool[owner] and pool[owner][index]
  if b then Off(b) end
end

function TargetButtons.Release(owner)
  if Busy() or not pool[owner] then return end
  for _, b in pairs(pool[owner]) do Off(b) end
end

-- runs on PLAYER_REGEN_DISABLED, the last moment secure frames may still be changed
function TargetButtons.ReleaseAll()
  for _, buttons in pairs(pool) do
    for _, b in pairs(buttons) do Off(b) end
  end
end

local events = CreateFrame("Frame")
pcall(events.RegisterEvent, events, "PLAYER_REGEN_DISABLED")
pcall(events.RegisterEvent, events, "PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function(_, event)
  if event == "PLAYER_REGEN_DISABLED" then
    TargetButtons.ReleaseAll()
  elseif ns.Widgets.onChange then
    -- the open views attach their buttons again on refresh
    ns.Widgets.onChange()
  end
end)
