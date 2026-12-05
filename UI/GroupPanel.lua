local _, ns = ...

local Widgets = ns.Widgets
local C = Widgets.C
local Text, Button, StyleButton = Widgets.Text, Widgets.Button, Widgets.StyleButton

local GroupPanel = {}
ns.GroupPanel = GroupPanel

local HEADER_H, ROW_H, PAGER_H, BUTTON_H, GAP = 16, 18, 18, 24, 4
local NOBODY = "Niemand in der Gruppe"
-- rows move up when someone leaves; a click already on its way must not hit the next player
local SETTLE_SECONDS = 0.5
local DEST_W = 72
-- a double click would arm and confirm in one go
local CONFIRM_DELAY = 0.5
local armedSince = {}

GroupPanel.ROWS = 5

local LIST_Y = HEADER_H + GAP
local PAGER_Y = LIST_Y + GroupPanel.ROWS * ROW_H + 2
local BUTTONS_Y = PAGER_Y + PAGER_H + GAP

GroupPanel.HEIGHT = BUTTONS_Y + BUTTON_H

local function CreateRow(panel, width, index)
  local row = CreateFrame("Frame", nil, panel, "BackdropTemplate")
  row:SetSize(width, ROW_H)
  row:SetPoint("TOPLEFT", 0, -(LIST_Y + (index - 1) * ROW_H))
  Widgets.Flat(row, index % 2 == 1 and C.panel or C.bg, index % 2 == 1 and C.panel or C.bg)
  row.name = Text(row, 11, C.text, "LEFT")
  row.name:SetPoint("LEFT", 4, 0)
  row.name:SetWidth(width - 28 - DEST_W - 4)
  row.name:SetWordWrap(false)
  row.kick = Button(row, "x", function()
    if row.changedAt and GetTime() - row.changedAt < SETTLE_SECONDS then return end
    ns.Group:Kick(row.member.name)
    panel:Refresh()
  end, "Aus der Gruppe entfernen")
  row.kick:SetSize(18, 16)
  row.kick:SetPoint("RIGHT", -1, 0)
  row.kick.color = C.red
  row.dest = Text(row, 10, C.muted, "RIGHT")
  row.dest:SetPoint("RIGHT", row.kick, "LEFT", -4, 0)
  row.dest:SetWidth(DEST_W)
  row.dest:SetWordWrap(false)
  return row
end

local function ShowMember(row, member, canKick, why)
  local before = row.member
  row.member = member
  local hovered = GameTooltip:IsShown() and GameTooltip:IsOwned(row.kick)
  if not member then
    if hovered then GameTooltip:Hide() end
    row.name:SetText("")
    row.dest:SetText("")
    row.kick:Hide()
    row:Hide()
    return
  end
  -- unreadable members carry no name, so secret values are never compared
  if before and before.name ~= member.name then row.changedAt = GetTime() end
  row.name:SetText(member.display)
  row.name:SetTextColor(unpack(C.text))
  local label = member.name and ns.Buyers:Label(member.name)
  row.dest:SetText(label or "")
  row.dest:SetTextColor(unpack(label == "?" and C.muted or C.accent))
  local readable = not member.secret and member.name ~= nil
  row.kick.title = member.name or member.display
  row.kick.reason = not canKick and why or "Name nicht lesbar."
  StyleButton(row.kick, not (canKick and readable))
  row.kick:Show()
  row:Show()
  if hovered then row.kick:ShowTooltip() end
end

function GroupPanel.Create(parent, width, leaveLabel)
  local panel = CreateFrame("Frame", nil, parent)
  panel:SetSize(width, GroupPanel.HEIGHT)
  panel.page = 1

  local header = Text(panel, 11, C.accent, "LEFT")
  header:SetPoint("TOPLEFT", 0, -2)

  local rows = {}
  for i = 1, GroupPanel.ROWS do rows[i] = CreateRow(panel, width, i) end

  local pager = CreateFrame("Frame", nil, panel)
  pager:SetSize(width, PAGER_H)
  pager:SetPoint("TOPLEFT", 0, -PAGER_Y)
  local function Turn(step)
    return function()
      panel.page = panel.page + step
      panel:Refresh()
    end
  end
  local prev = Button(pager, "<", Turn(-1))
  prev:SetSize(22, PAGER_H)
  prev:SetPoint("LEFT", 0, 0)
  -- a tooltip that only repeats the glyph tells nothing
  prev.title = "Vorherige Seite"
  local nextPage = Button(pager, ">", Turn(1))
  nextPage:SetSize(22, PAGER_H)
  nextPage:SetPoint("RIGHT", 0, 0)
  nextPage.title = "Nächste Seite"
  local pageText = Text(pager, 10, C.muted)
  pageText:SetPoint("CENTER")

  local function Changed()
    if Widgets.onChange then Widgets.onChange() end
  end
  local function Confirming(kind, result)
    if result == "armed" then
      armedSince[kind] = GetTime()
      C_Timer.After(ns.Group.CONFIRM_SECONDS + 0.1, Changed)
    end
    -- window and bar both draw the confirmation from the service, armed or done
    Changed()
    panel:Refresh()
  end
  local function TooSoon(kind, armed)
    return armed and armedSince[kind] and GetTime() - armedSince[kind] < CONFIRM_DELAY
  end

  local half = (width - GAP) / 2
  local kickAll = Button(panel, "Alle kicken", function()
    if TooSoon("kick", ns.Group:IsArmed()) then return end
    Confirming("kick", ns.Group:RequestKickAll())
  end, "Entfernt alle anderen. Zur Bestätigung zweimal klicken.")
  kickAll:SetSize(half, BUTTON_H)
  kickAll:SetPoint("TOPLEFT", 0, -BUTTONS_Y)

  local leave = Button(panel, leaveLabel, function()
    if TooSoon("leave", ns.Group:IsLeaveArmed()) then return end
    Confirming("leave", ns.Group:RequestLeave())
  end, "Verlässt die Gruppe. Zur Bestätigung zweimal klicken.")
  leave:SetSize(half, BUTTON_H)
  leave:SetPoint("TOPLEFT", half + GAP, -BUTTONS_Y)

  panel.Refresh = function(self)
    local members = ns.Group:Members()
    local canKick, why = ns.Group:CanKick()
    header:SetText("Gruppe (" .. ns.Group:Count() .. ")")

    local pages = math.max(1, math.ceil(#members / GroupPanel.ROWS))
    self.page = math.max(1, math.min(pages, self.page))
    local first = (self.page - 1) * GroupPanel.ROWS
    for i, row in ipairs(rows) do ShowMember(row, members[first + i], canKick, why) end
    if #members == 0 then
      rows[1].name:SetText(NOBODY)
      rows[1].dest:SetText("")
      rows[1].name:SetTextColor(unpack(C.muted))
      rows[1]:Show()
    end

    pager:SetShown(#members > GroupPanel.ROWS)
    pageText:SetText(self.page .. "/" .. pages)
    StyleButton(prev, self.page == 1)
    StyleButton(nextPage, self.page == pages)

    local armed = ns.Group:IsArmed()
    kickAll.text:SetText(armed and "Wirklich alle?" or "Alle kicken")
    StyleButton(kickAll, not canKick, armed)
    kickAll.reason = why
    local leaving = ns.Group:IsLeaveArmed()
    leave.text:SetText(leaving and "Wirklich verlassen?" or leaveLabel)
    local canLeave, whyLeave = ns.Group:CanLeave()
    StyleButton(leave, not canLeave, leaving)
    leave.reason = whyLeave
  end

  return panel
end
