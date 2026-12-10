local _, ns = ...

local Widgets, TargetButtons = ns.Widgets, ns.TargetButtons
local C = Widgets.C
local Text, Button, StyleButton = Widgets.Text, Widgets.Button, Widgets.StyleButton

local GroupPanel = {}
ns.GroupPanel = GroupPanel

local HEADER_H, ROW_H, PAGER_H, BUTTON_H, GAP = 16, 18, 18, 24, 4
local NOBODY = "Niemand in der Gruppe"
-- rows move up when someone leaves; a click already on its way must not hit the next player
local SETTLE_SECONDS = 0.5
local DEST_W = 72
-- fits "Teil 123g45s" at font size 10
local PAY_W = 62
local NO_TARGET = "Im Kampf: Anvisieren per Klick erst nach dem Kampf."
-- a double click would arm and confirm in one go
local CONFIRM_DELAY = 0.5
local armedSince = {}

GroupPanel.ROWS = 5
GroupPanel.PAID_ICON = "|TInterface\\RaidFrame\\ReadyCheck-Ready:0|t"
GroupPanel.UNPAID_ICON = "|TInterface\\RaidFrame\\ReadyCheck-NotReady:0|t"
GroupPanel.MARK_TEXTURE = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_"
GroupPanel.PARTIAL_COLOR = { 0.95, 0.80, 0.25, 1 }
GroupPanel.KICK_UNPAID_TIP = "Entfernt alle, die nicht bezahlt haben. Zur Bestätigung zweimal klicken. "
  .. "Zahler, die nach dem Portal in der Gruppe bleiben, gelten erst nach Ende der Sperre wieder als unbezahlt."

local LIST_Y = HEADER_H + GAP
local PAGER_Y = LIST_Y + GroupPanel.ROWS * ROW_H + 2
local BUTTONS_Y = PAGER_Y + PAGER_H + GAP

GroupPanel.HEIGHT = BUTTONS_Y + 2 * BUTTON_H + GAP

-- shorter than Payments.Short for the narrow column: copper is left out once there is gold
function GroupPanel.Amount(copper)
  copper = math.floor(copper or 0)
  local gold = math.floor(copper / 10000)
  if gold <= 0 then return ns.Payments.Short(copper) end
  local silver = math.floor(copper / 100) % 100
  return gold .. "g" .. (silver > 0 and (silver .. "s") or "")
end

-- payment state of the readable members, read once per refresh:
-- byName[name] = { status, amount, required }, plus the paid and readable counts
local function PaymentState(members, active)
  local state = { byName = {}, paid = 0, total = 0 }
  if not active then return state end
  for _, member in ipairs(members) do
    if member.name then
      local status, amount, required = ns.Payments:Status(member.name)
      state.byName[member.name] = { status = status, amount = amount, required = required }
      state.total = state.total + 1
      if status == "paid" then state.paid = state.paid + 1 end
    end
  end
  return state
end

local function NameWidth(width, payment)
  return width - 20 - 28 - DEST_W - (payment and PAY_W + 4 or 0) - 4
end

local function CreateRow(panel, width, index)
  local row = CreateFrame("Frame", nil, panel, "BackdropTemplate")
  row:SetSize(width, ROW_H)
  row:SetPoint("TOPLEFT", 0, -(LIST_Y + (index - 1) * ROW_H))
  Widgets.Flat(row, index % 2 == 1 and C.panel or C.bg, index % 2 == 1 and C.panel or C.bg)
  row.mark = row:CreateTexture(nil, "OVERLAY")
  row.mark:SetSize(12, 12)
  row.mark:SetPoint("LEFT", 4, 0)
  row.mark:Hide()
  row.name = Text(row, 11, C.text, "LEFT")
  row.name:SetPoint("LEFT", 20, 0)
  row.width = width
  row.name:SetWidth(NameWidth(width, true))
  row.name:SetWordWrap(false)
  -- explains why a click on the name does not target right now and what a partial payment lacks
  row:EnableMouse(true)
  row:SetScript("OnEnter", function(self)
    if not (self.member and (self.targetReason or self.payTip)) then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(self.member.display, 1, 1, 1)
    if self.payTip then GameTooltip:AddLine(self.payTip, 0.7, 0.7, 0.72, true) end
    if self.targetReason then GameTooltip:AddLine(self.targetReason, 0.7, 0.7, 0.72, true) end
    GameTooltip:Show()
  end)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  row.kick = Button(row, "x", function()
    if row.changedAt and GetTime() - row.changedAt < SETTLE_SECONDS then return end
    ns.Group:Kick(row.member.name)
    panel:Refresh()
  end, "Aus der Gruppe entfernen")
  row.kick:SetSize(18, 16)
  row.kick:SetPoint("RIGHT", -1, 0)
  row.kick.color = C.red
  row.paid = Text(row, 10, C.green, "RIGHT")
  row.paid:SetPoint("RIGHT", row.kick, "LEFT", -4, 0)
  row.paid:SetWidth(PAY_W)
  row.paid:SetWordWrap(false)
  row.dest = Text(row, 10, C.muted, "RIGHT")
  row.dest:SetPoint("RIGHT", row.paid, "LEFT", -4, 0)
  row.dest:SetWidth(DEST_W)
  row.dest:SetWordWrap(false)
  return row
end

local function ShowMark(row, member, active)
  local icon = active and member and member.name and ns.RaidMarks:IconFor(member.name)
  row.markIcon = icon or nil
  if icon then
    row.mark:SetTexture(GroupPanel.MARK_TEXTURE .. icon)
    row.mark:Show()
  else
    row.mark:Hide()
  end
end

local function ShowPayment(row, pay, active)
  row.payTip = nil
  row.paid:SetShown(active)
  row.name:SetWidth(NameWidth(row.width, active))
  if not (active and pay) then
    row.paid:SetText("")
  elseif pay.status == "paid" then
    row.paid:SetText(GroupPanel.PAID_ICON .. " " .. GroupPanel.Amount(pay.amount))
    row.paid:SetTextColor(unpack(C.green))
  elseif pay.status == "partial" then
    row.paid:SetText("Teil " .. GroupPanel.Amount(pay.amount))
    row.paid:SetTextColor(unpack(GroupPanel.PARTIAL_COLOR))
    row.payTip = "Teilzahlung: " .. ns.Payments.Short(pay.amount) .. " von " .. ns.Payments.Short(pay.required)
  else
    row.paid:SetText(GroupPanel.UNPAID_ICON)
    row.paid:SetTextColor(unpack(C.red))
  end
end

local function ShowMember(panel, index, row, member, canKick, why, payments, active)
  local before = row.member
  row.member = member
  local hovered = GameTooltip:IsShown() and GameTooltip:IsOwned(row.kick)
  if not member then
    if hovered then GameTooltip:Hide() end
    TargetButtons.Detach(panel, index)
    row.targetReason = nil
    row.payTip = nil
    ShowMark(row, nil, active)
    row.name:SetText("")
    row.dest:SetText("")
    row.paid:SetText("")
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
  ShowPayment(row, readable and payments.byName[member.name], active)
  ShowMark(row, member, active)
  row.targetReason = nil
  if member.unit then
    if not TargetButtons.Attach(panel, index, row.name, member.unit, member.display) then
      row.targetReason = NO_TARGET
    end
  else
    TargetButtons.Detach(panel, index)
  end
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
  local paidText = Text(panel, 11, C.muted, "RIGHT")
  paidText:SetPoint("TOPRIGHT", 0, -2)

  panel.ReleaseTargets = function(self) TargetButtons.Release(self) end
  -- fires in game when an ancestor hides
  panel:SetScript("OnHide", function(self) self:ReleaseTargets() end)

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

  local kickUnpaid = Button(panel, "Unbezahlte kicken", function()
    if TooSoon("unpaid", ns.Group:IsUnpaidArmed()) then return end
    Confirming("unpaid", ns.Group:RequestKickUnpaid())
  end, GroupPanel.KICK_UNPAID_TIP)
  kickUnpaid:SetSize(width, BUTTON_H)
  kickUnpaid:SetPoint("TOPLEFT", 0, -(BUTTONS_Y + BUTTON_H + GAP))

  panel.Refresh = function(self)
    -- the roster and the payment state are read once and handed to every row
    local members = ns.Group:Members()
    local active = ns.Payments:Active()
    local payments = PaymentState(members, active)
    local canKick, why = ns.Group:CanKick()
    local count = ns.Group:Count()
    header:SetText("Gruppe (" .. count .. ")")
    if active and count > 0 then
      paidText:SetText("Bezahlt " .. payments.paid .. "/" .. payments.total)
      paidText:Show()
    else
      paidText:SetText("")
      paidText:Hide()
    end

    local pages = math.max(1, math.ceil(#members / GroupPanel.ROWS))
    self.page = math.max(1, math.min(pages, self.page))
    local first = (self.page - 1) * GroupPanel.ROWS
    for i, row in ipairs(rows) do ShowMember(self, i, row, members[first + i], canKick, why, payments, active) end
    if #members == 0 then
      rows[1].name:SetText(NOBODY)
      rows[1].dest:SetText("")
      rows[1].paid:SetText("")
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
    local unpaidArmed = ns.Group:IsUnpaidArmed()
    local canKickUnpaid, whyUnpaid = ns.Group:CanKickUnpaid()
    kickUnpaid.text:SetText(unpaidArmed and "Wirklich alle Unbezahlten?" or "Unbezahlte kicken")
    StyleButton(kickUnpaid, not canKickUnpaid, unpaidArmed)
    kickUnpaid.reason = whyUnpaid
  end

  return panel
end
