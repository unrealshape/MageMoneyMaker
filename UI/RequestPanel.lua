local _, ns = ...

local Widgets = ns.Widgets
local C = Widgets.C
local Text, Button = Widgets.Text, Widgets.Button

local RequestPanel = {}
ns.RequestPanel = RequestPanel

local HEADER_H, ROW_H, GAP = 16, 18, 4
local NAME_W, DEST_W, INVITE_W, DISMISS_W = 64, 54, 52, 18
local EMPTY, PAUSED = "Keine Anfragen", "Pausiert: keine Anfragen"
-- rows move when a request arrives or leaves; a click already on its way must not hit the next player
local SETTLE_SECONDS = 0.5
local DEFAULT_INVITE_TIP = 'Lädt ein. Nach der Stadt wird nur gefragt, wenn "Begrüßung flüstern" an ist.'

RequestPanel.ROWS = 5
RequestPanel.HEIGHT = HEADER_H + GAP + RequestPanel.ROWS * ROW_H

-- chat text may carry links, colours and textures; a cut-off code would garble the row
local function Plain(text)
  text = text:gsub("||", "\1")
    :gsub("|H.-|h(.-)|h", "%1")
    :gsub("|T.-|t", "")
    :gsub("|A.-|a", "")
    :gsub("|K.-|k", "")
    :gsub("|c%x%x%x%x%x%x%x%x", "")
    :gsub("|cn[^:|]*:", "")
    :gsub("|r", "")
    :gsub("|n", " ")
  return (text:gsub("[|\1]", "||"))
end

local function ShowRowTooltip(row)
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  GameTooltip:AddLine(row.entry.name, 1, 1, 1)
  GameTooltip:AddLine(Plain(row.entry.text), 0.7, 0.7, 0.72, true)
  GameTooltip:Show()
end

local function CreateRow(panel, width, index)
  local row = CreateFrame("Frame", nil, panel, "BackdropTemplate")
  row:SetSize(width, ROW_H)
  row:SetPoint("TOPLEFT", 0, -(HEADER_H + GAP + (index - 1) * ROW_H))
  Widgets.Flat(row, index % 2 == 1 and C.panel or C.bg, index % 2 == 1 and C.panel or C.bg)
  row.name = Text(row, 11, C.text, "LEFT")
  row.name:SetPoint("LEFT", 4, 0)
  row.name:SetWordWrap(false)

  local function Act(action)
    return function()
      if row.changedAt and GetTime() - row.changedAt < SETTLE_SECONDS then return end
      -- the list changes while the action runs, so the player is fixed first
      local sender = row.entry.sender
      action(sender)
      if Widgets.onChange then Widgets.onChange() end
      panel:Refresh()
    end
  end

  row.dismiss = Button(row, "x", Act(function(sender) ns.Requests:Dismiss(sender) end), "Anfrage verwerfen")
  row.dismiss:SetSize(DISMISS_W, 16)
  row.dismiss:SetPoint("RIGHT", -1, 0)
  row.dismiss.color = C.red
  Widgets.StyleButton(row.dismiss, false)

  -- called straight from the click: inviting needs the hardware event
  row.invite = Button(row, "Einladen", Act(function(sender) ns.Inviter:InviteRequest(sender) end),
    DEFAULT_INVITE_TIP)
  row.invite:SetSize(INVITE_W, 16)
  row.invite:SetPoint("RIGHT", row.dismiss, "LEFT", -4, 0)

  row.dest = Text(row, 10, C.accent, "LEFT")
  row.dest:SetPoint("LEFT", NAME_W + 8, 0)
  row.dest:SetWidth(DEST_W)
  row.dest:SetWordWrap(false)

  row.text = Text(row, 10, C.muted, "LEFT")
  row.text:SetPoint("LEFT", NAME_W + 8, 0)
  row.text:SetPoint("RIGHT", row.invite, "LEFT", -4, 0)
  row.text:SetWordWrap(false)

  row:EnableMouse(true)
  row:SetScript("OnEnter", function(self)
    if self.entry then ShowRowTooltip(self) end
  end)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return row
end

local function ShowEntry(row, entry, note)
  local before = row.entry
  row.entry = entry
  local hovered = GameTooltip:IsShown() and GameTooltip:IsOwned(row)
  local onButton = GameTooltip:IsShown()
    and (GameTooltip:IsOwned(row.invite) or GameTooltip:IsOwned(row.dismiss))

  row.invite:SetShown(entry ~= nil)
  row.dismiss:SetShown(entry ~= nil)
  row:SetShown(entry ~= nil or note ~= nil)

  if not entry then
    if hovered or onButton then GameTooltip:Hide() end
    -- the note uses the whole row, not just the name column
    row.name:SetWidth(row:GetWidth() - 8)
    row.name:SetText(note or "")
    row.name:SetTextColor(unpack(C.muted))
    row.text:SetText("")
    row.dest:SetText("")
    if before then row.emptiedAt = GetTime() end
    return
  end

  -- a row that was empty for a moment or showed someone else counts as changed, so a click
  -- aimed at the old content cannot hit a new request
  local now = GetTime()
  if (before and before.sender ~= entry.sender)
    or (not before and row.emptiedAt and now - row.emptiedAt < SETTLE_SECONDS)
    or (not before and row.lastSender and row.lastSender ~= entry.sender) then
    row.changedAt = now
  end
  row.lastSender = entry.sender
  row.name:SetWidth(NAME_W)
  row.name:SetText(entry.name)
  row.name:SetTextColor(unpack(C.text))
  row.text:SetText(Plain(entry.text))
  local label = entry.dest and ns.Buyers.DestLabel(entry.dest)
  row.dest:SetText(label or "")
  row.text:SetPoint("LEFT", NAME_W + 8 + (label and DEST_W + 4 or 0), 0)
  row.invite.tip = label and ("Lädt ein und nennt den Preis für " .. label .. ".") or nil
  if hovered then ShowRowTooltip(row) end
end

function RequestPanel.Create(parent, width)
  local panel = CreateFrame("Frame", nil, parent)
  panel:SetSize(width, RequestPanel.HEIGHT)

  local header = Text(panel, 11, C.accent, "LEFT")
  header:SetPoint("TOPLEFT", 0, -2)

  local rows = {}
  for i = 1, RequestPanel.ROWS do rows[i] = CreateRow(panel, width, i) end

  panel.Refresh = function()
    local list = ns.Requests:List()
    header:SetText("Anfragen (" .. #list .. ")")
    local note
    if #list == 0 then note = ns.Settings.db.enabled and EMPTY or PAUSED end
    for i, row in ipairs(rows) do ShowEntry(row, list[i], i == 1 and note or nil) end
  end

  return panel
end
