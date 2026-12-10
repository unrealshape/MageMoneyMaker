local _, ns = ...

local Widgets = ns.Widgets
local C, W, PAD, INNER, WHITE = Widgets.C, Widgets.W, Widgets.PAD, Widgets.INNER, Widgets.WHITE
local Flat, Text, Line = Widgets.Flat, Widgets.Text, Widgets.Line
local Field, Check, StyleCheck = Widgets.Field, Widgets.Check, Widgets.StyleCheck

local Window = {}
ns.Window = Window

local HEAD_H, TABS_H, FOOT = 22, 20, 14
local ICON_H, ICON_GAP, ROW_H = 32, 4, 16

local TABS = {
  { "overview", "Übersicht" }, { "texts", "Texte" }, { "options", "Optionen" }, { "requests", "Anfragen" },
}
local PERIODS = { { "session", "Sitzung" }, { "today", "Heute" }, { "total", "Gesamt" } }
local SHORT = { SW = "SW", IF = "IF", DARN = "Darn", ORG = "Org", UC = "UC", TB = "TB", WATER = "Wasser" }

local frame, statusPill, groupPanel, requestPanel, postButton, slider, inventoryText
local pages, tabs, periodButtons, icons, rows = {}, {}, {}, {}, {}
local page, period = "overview", "session"
-- the size the slider is being dragged to, not applied before the mouse is released;
-- syncing is set while our own code moves the thumb
local dragged, syncing

local function CreateShell()
  local s = ns.Settings.db

  frame = CreateFrame("Frame", "MageMoneyMakerFrame", UIParent, "BackdropTemplate")
  frame:SetWidth(W)
  frame:SetFrameStrata("MEDIUM")
  frame:SetClampedToScreen(true)
  frame:SetMovable(true)
  frame:EnableMouse(true)
  Flat(frame, C.bg)
  -- saved offsets are measured in the scaled frame, so the scale comes first
  frame:SetScale(s.scale / 100)
  if s.pos then
    frame:SetPoint(s.pos[1], UIParent, s.pos[2], s.pos[3], s.pos[4])
  else
    frame:SetPoint("CENTER")
  end
  tinsert(UISpecialFrames, "MageMoneyMakerFrame")
  frame:Hide()
end

-- a flat button that is only text
local function Link(parent, label, size, onClick)
  local b = CreateFrame("Button", nil, parent)
  b.text = Text(b, size, C.muted)
  b.text:SetPoint("CENTER")
  b.text:SetText(label)
  b:SetScript("OnClick", onClick)
  return b
end

local function CreateHeader()
  local s = ns.Settings.db

  -- header is the drag handle
  local head = CreateFrame("Frame", nil, frame)
  head:SetPoint("TOPLEFT"); head:SetPoint("TOPRIGHT"); head:SetHeight(HEAD_H)
  head:EnableMouse(true)
  head:RegisterForDrag("LeftButton")
  head:SetScript("OnDragStart", function() frame:StartMoving() end)
  head:SetScript("OnDragStop", function()
    frame:StopMovingOrSizing()
    local p, _, rp, x, y = frame:GetPoint()
    s.pos = { p, rp, x, y }
  end)

  local title = Text(head, 12, C.text)
  title:SetPoint("LEFT", PAD, 0)
  title:SetText("MoneyMaker")

  local close = Link(head, "x", 15, function() frame:Hide() end)
  close:SetSize(18, 18)
  close:SetPoint("RIGHT", -3, 0)
  close:SetScript("OnEnter", function(self) self.text:SetTextColor(unpack(C.text)) end)
  close:SetScript("OnLeave", function(self) self.text:SetTextColor(unpack(C.muted)) end)

  statusPill = Widgets.StatusPill(head)
  statusPill:SetSize(ns.Inviter.notMage and 84 or 66, 18)
  statusPill:SetPoint("RIGHT", close, "LEFT", -4, 0)
  -- tighter than on the bar, "Pausiert" has to fit
  statusPill.dot:SetPoint("LEFT", 5, 0)

  Line(frame, -HEAD_H)
end

local function ShowPage(key)
  -- a hidden edit box must not keep the keyboard
  Widgets.ClearFocus()
  page = key
  Window.Refresh()
end

-- a label has no width of its own and does not clip, so equal quarters let a longer
-- one run into its neighbour; every tab gets its label plus the same padding instead
local function LayoutTabs()
  local labels = 0
  for _, b in ipairs(tabs) do labels = labels + b.text:GetStringWidth() end
  local pad = math.max(0, (INNER - labels) / #tabs)
  local x = PAD
  for _, b in ipairs(tabs) do
    local width = b.text:GetStringWidth() + pad
    b:SetSize(width, TABS_H)
    b:SetPoint("TOPLEFT", x, -HEAD_H)
    x = x + width
  end
end

local function CreateTabs()
  for i, t in ipairs(TABS) do
    local b = Link(frame, t[2], 11, function() ShowPage(t[1]) end)
    b.line = b:CreateTexture(nil, "OVERLAY")
    b.line:SetTexture(WHITE)
    b.line:SetVertexColor(unpack(C.accent))
    b.line:SetHeight(2)
    b.line:SetPoint("BOTTOMLEFT", 8, 0)
    b.line:SetPoint("BOTTOMRIGHT", -8, 0)
    b.key = t[1]
    tabs[i] = b
  end
  LayoutTabs()
  Line(frame, -(HEAD_H + TABS_H))
end

-- only switched on by hand can a service be active without its spell; buyers are invited
-- all the same, but the mage cannot cast it
local function OnWithoutSpell(d)
  return ns.Availability:IsActive(d) and not ns.Availability.known[d.key]
end

local function ShowIconTooltip(b)
  local d = b.dest
  local active = ns.Availability:IsActive(d)
  local warn = OnWithoutSpell(d)
  local known = ns.Availability.known[d.key]
  local manual = ns.Settings.db.dest[d.key] ~= nil
  local state, why
  if manual then
    state = active and "An - manuell" or "Aus - manuell"
    if warn then
      why = "Von Hand an, aber Zauber nicht erlernt: es wird eingeladen, du kannst aber nicht liefern."
    elseif active then
      why = "Von Hand an."
    else
      why = "Von Hand aus. Rechtsklick: zurück auf automatisch."
    end
  elseif known then
    state = active and "An" or "Aus"
    why = active and "Automatisch an, weil der Zauber erlernt ist." or "Automatisch aus."
  else
    state = "Nicht erlernt"
    why = "Automatisch aus, weil der Zauber nicht erlernt ist."
  end
  GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
  GameTooltip:AddLine(d.service and "Wasser verkaufen" or ("Portal: " .. d.name), 1, 1, 1)
  GameTooltip:AddLine(state, 0.96, 0.76, 0.32)
  if warn then
    GameTooltip:AddLine(why, C.red[1], C.red[2], C.red[3], true)
  else
    GameTooltip:AddLine(why, 0.7, 0.7, 0.72, true)
  end
  GameTooltip:AddLine("Linksklick: an oder aus.", 0.7, 0.7, 0.72, true)
  GameTooltip:AddLine("Rechtsklick: automatisch (aktiv, sobald erlernt).", 0.7, 0.7, 0.72, true)
  GameTooltip:Show()
end

local function CreateIcon(parent, d, width)
  local s = ns.Settings.db
  local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
  b:SetSize(width, ICON_H)
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b.dest = d

  local spellTexture = (C_Spell and C_Spell.GetSpellTexture) or GetSpellTexture
  local texture = spellTexture and spellTexture(d.portal or d.spells[#d.spells])
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetSize(ICON_H - 6, ICON_H - 6)
  b.icon:SetPoint("CENTER")
  b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  b.short = Text(b, 11, C.text, "CENTER")
  b.short:SetPoint("CENTER")
  b.short:SetText(SHORT[d.key])
  if texture then
    b.icon:SetTexture(texture)
    b.short:Hide()
  end

  b:SetScript("OnClick", function(self, button)
    if button == "RightButton" then
      s.dest[d.key] = nil
    else
      s.dest[d.key] = not ns.Availability:IsActive(d)
    end
    Window.Refresh()
    -- the state is only readable in the tooltip, which is still open
    ShowIconTooltip(self)
  end)
  b:SetScript("OnEnter", ShowIconTooltip)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return b
end

local function CreateIconRow(parent)
  local available = {}
  for _, d in ipairs(ns.Destinations.list) do
    if ns.Availability.available[d.key] then available[#available + 1] = d end
  end
  local n = #available
  local width = (INNER - (n - 1) * ICON_GAP) / n
  for i, d in ipairs(available) do
    local b = CreateIcon(parent, d, width)
    b:SetPoint("TOPLEFT", (i - 1) * (width + ICON_GAP), 0)
    icons[i] = b
  end
end

local function CreatePeriodSwitch(parent, y)
  for i, p in ipairs(PERIODS) do
    local b = Link(parent, p[2], 11, function() period = p[1]; Window.Refresh() end)
    b:SetSize(52, ROW_H)
    b:SetPoint("TOPLEFT", (i - 1) * 56, y)
    b.key = p[1]
    periodButtons[i] = b
  end
end

local function CreateStatRow(parent, y, striped)
  local row = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  row:SetSize(INNER, ROW_H)
  row:SetPoint("TOPLEFT", 0, y)
  if striped then Flat(row, C.panel, C.panel) end
  row.label = Text(row, 11, C.text, "LEFT")
  row.label:SetPoint("LEFT", 4, 0)
  row.value = Text(row, 11, C.text, "RIGHT")
  row.value:SetPoint("RIGHT", -4, 0)
  return row
end

local function CreateOverview(parent)
  CreateIconRow(parent)
  local y = -(ICON_H + 6)
  CreatePeriodSwitch(parent, y)
  y = y - ROW_H - 4

  for i, key in ipairs({ "income", "spent", "portals", "net" }) do
    rows[key] = CreateStatRow(parent, y, i % 2 == 1)
    y = y - ROW_H
  end
  Line(rows.net, 0)
  rows.portals.label:SetText("Portale gewirkt")
  rows.net.label:SetText("Netto")

  y = y - 4
  inventoryText = Text(parent, 10, C.muted, "LEFT")
  inventoryText:SetPoint("TOPLEFT", 4, y)
  y = y - 20

  groupPanel = ns.GroupPanel.Create(parent, INNER, "Gruppe verlassen")
  groupPanel:SetPoint("TOPLEFT", 0, y)
  y = y - ns.GroupPanel.HEIGHT - 6

  postButton = Widgets.AdButton(parent, "Werbung posten")
  postButton:SetSize(INNER, 22)
  postButton:SetPoint("TOPLEFT", 0, y)
  return -y + 22
end

local function CreateTexts(parent)
  local s = ns.Settings.db
  local placeholders = "Platzhalter: {name} = Käufer, {angebot} = z. B. \"Portal to Orgrimmar: 1g\", {ziel}, {preis}."
  local fields = {
    { "Portal", "portalPrice",
      "Preis pro Portal. Eine reine Zahl wird als Gold gelesen, z. B. 1 = 1g. Auch 1g 50s ist möglich." },
    { "Wasser / Stack", "waterPrice", "Preis pro Stack Wasser. Eine reine Zahl wird als Gold gelesen." },
    { "Begrüßung", "greetText", "Wird beim Einladen an den Käufer geflüstert. " .. placeholders },
    { "Abschied", "byeText", "Wird nach einem bezahlten Handel geflüstert. Platzhalter: {name}." },
  }
  local y = 0
  for _, f in ipairs(fields) do
    local key = f[2]
    Field(parent, INNER, f[1], function() return s[key] end, function(v) s[key] = v end, f[3])
      :SetPoint("TOPLEFT", 0, y)
    y = y - 30
  end
  local hint = Text(parent, 10, C.muted, "LEFT")
  hint:SetPoint("TOPLEFT", 0, y - 2)
  hint:SetWidth(INNER)
  hint:SetText("Platzhalter: {name} {angebot} {ziel} {preis}")
  return -y + 16
end

local function Heading(parent, label, y)
  local t = Text(parent, 10, C.muted)
  t:SetPoint("TOPLEFT", 0, y)
  t:SetText(label)
  return y - 14
end

-- two columns, filled row by row
local function PlaceChecks(parent, y, list)
  for i, c in ipairs(list) do
    local label, get, set, tip = c[1], c[2], c[3], c[4]
    local check = Check(parent, label, get, set, tip)
    check:SetPoint("TOPLEFT", ((i - 1) % 2) * (check:GetWidth() + 8), y - math.floor((i - 1) / 2) * 20)
  end
  return y - math.ceil(#list / 2) * 20
end

local function Option(label, key, tip)
  local s = ns.Settings.db
  return { label, function() return s[key] end, function(v) s[key] = v end, tip }
end

local function Source(label, channel, tip)
  local s = ns.Settings.db
  return { label, function() return s.channels[channel] end, function(v) s.channels[channel] = v end, tip }
end

local function CreateSlider(parent, y)
  local settings = ns.Settings
  slider = CreateFrame("Slider", nil, parent, "BackdropTemplate")
  slider:SetSize(INNER - 84, 12)
  slider:SetPoint("TOPLEFT", 40, y)
  -- created without a template, the slider would not react to the mouse
  slider:EnableMouse(true)
  -- the bar is only 12 high; the taller hit area makes it easy to grab
  if slider.SetHitRectInsets then slider:SetHitRectInsets(0, 0, -8, -8) end
  Flat(slider, C.panel)
  slider:SetOrientation("HORIZONTAL")
  slider:SetMinMaxValues(settings.SCALE_MIN, settings.SCALE_MAX)
  slider:SetValueStep(settings.SCALE_STEP)
  slider:SetObeyStepOnDrag(true)
  local thumb = slider:CreateTexture(nil, "OVERLAY")
  thumb:SetTexture(WHITE)
  thumb:SetVertexColor(unpack(C.accent))
  thumb:SetSize(8, 12)
  slider:SetThumbTexture(thumb)
  slider.label = Text(slider, 11, C.muted)
  slider.label:SetPoint("RIGHT", slider, "LEFT", -8, 0)
  slider.label:SetText("Größe")
  slider.value = Text(slider, 11, C.muted)
  slider.value:SetPoint("LEFT", slider, "RIGHT", 8, 0)
  -- the slider sits inside the window it scales, so rescaling mid-drag would make the thumb
  -- run away from the cursor: the label follows the drag, the scale follows the release.
  -- The userInput argument is not used, it is not reliable on every client.
  slider:SetScript("OnValueChanged", function(_, value)
    if syncing then return end
    dragged = settings.SnapScale(value)
    slider.value:SetText(dragged .. " %")
  end)
  slider:SetScript("OnMouseUp", function()
    local percent = dragged
    dragged = nil
    if percent then Window.SetScale(percent) end
  end)
  -- a hidden window never delivers the release
  slider:SetScript("OnHide", function() dragged = nil end)
end

local function CreateOptions(parent)
  local y = Heading(parent, "Chat lesen", 0)
  y = PlaceChecks(parent, y, {
    Source("Handel und Kanäle", "CHANNEL", "Liest den Handelschannel und alle anderen Chat-Kanäle."),
    Source("Sagen", "SAY"), Source("Schreien", "YELL"), Source("Flüstern", "WHISPER"),
  })

  y = Heading(parent, "Verhalten", y - 8)
  y = PlaceChecks(parent, y, {
    Option("Begrüßung flüstern", "whisperPrice", "Flüstert beim Einladen die Begrüßung mit Preis."),
    Option("Abschied flüstern", "sendBye", "Flüstert nach einem bezahlten Handel den Abschiedstext."),
    Option("Flüstern: Stadt ok", "whisperLoose",
      "Bei Flüsternachrichten genügt der Stadtname, ein Kaufwort wie WTB ist nicht nötig."),
    Option("Deutsch", "german",
      "Werbung und {angebot} auf Deutsch statt Englisch. Deine eigenen Texte bleiben, wie du sie schreibst."),
    Option("Beitrittston", "joinSound"),
    Option("Auto-Raid", "autoRaid", "Wandelt die Gruppe in einen Schlachtzug um, sobald sie voll ist."),
    Option("Mini-Leiste", "barShown",
      "Kleine, verschiebbare Leiste mit Status, Werbung und Fenster. Auch per /mmm leiste."),
  })

  y = y - 10
  CreateSlider(parent, y)
  y = y - 24

  local reset = Link(parent, "Sitzung zurücksetzen", 10, function() ns.Commands:Run("reset") end)
  reset:SetSize(110, 18)
  reset:SetPoint("TOPLEFT", 0, y)
  reset:SetScript("OnEnter", function(self) self.text:SetTextColor(unpack(C.text)) end)
  reset:SetScript("OnLeave", function(self) self.text:SetTextColor(unpack(C.muted)) end)

  local version = Text(parent, 10, C.muted, "RIGHT")
  version:SetPoint("TOPRIGHT", 0, y - 4)
  local getMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
  version:SetText("v" .. (getMeta and getMeta("MageMoneyMaker", "Version") or ""))
  return -y + 18
end

local function CreateRequests(parent)
  requestPanel = ns.RequestPanel.Create(parent, INNER)
  requestPanel:SetPoint("TOPLEFT", 0, 0)
  return ns.RequestPanel.HEIGHT
end

local function SyncSlider(percent)
  dragged = nil
  syncing = true
  slider:SetValue(percent)
  syncing = false
  slider.value:SetText(percent .. " %")
end

function Window.Create()
  if frame then return end
  CreateShell()
  CreateHeader()
  CreateTabs()

  local top = HEAD_H + TABS_H + PAD
  local tallest = 0
  local builders = {
    overview = CreateOverview, texts = CreateTexts, options = CreateOptions, requests = CreateRequests,
  }
  for _, t in ipairs(TABS) do
    local p = CreateFrame("Frame", nil, frame)
    p:SetPoint("TOPLEFT", PAD, -top)
    local height = builders[t[1]](p)
    p:SetSize(INNER, height)
    tallest = math.max(tallest, height)
    pages[t[1]] = p
  end
  frame:SetHeight(top + tallest + FOOT)

  ns.Scaling.Grip(frame, W, Window.SetScale, Window.SetScale)
  frame:SetScript("OnShow", Window.Refresh)
  -- a drag or an edit in progress would otherwise survive the hide
  frame:SetScript("OnHide", function()
    frame:StopMovingOrSizing()
    Widgets.ClearFocus()
    groupPanel:ReleaseTargets()
  end)
  SyncSlider(ns.Settings.db.scale)
  Window.Refresh()
end

function Window.SetScale(percent)
  local s = ns.Settings.db
  s.scale = percent
  local pos = ns.Scaling.Apply(frame, percent)
  if pos then s.pos = pos end
  SyncSlider(percent)
end

local function RefreshOverview()
  local Money = ns.Messages.Money

  for _, b in ipairs(icons) do
    local active = ns.Availability:IsActive(b.dest)
    if active then
      Flat(b, C.accentBg, OnWithoutSpell(b.dest) and C.red or C.accent)
    else
      Flat(b, C.panel, C.border)
    end
    b.icon:SetDesaturated(not active)
    b.icon:SetAlpha(active and 1 or 0.45)
    b.short:SetTextColor(unpack(active and C.text or C.muted))
  end

  for _, b in ipairs(periodButtons) do
    b.text:SetTextColor(unpack(b.key == period and C.accent or C.muted))
  end

  local bucket = ns.Stats:Bucket(period)
  local income, spent = bucket.income or 0, bucket.spent or 0
  local net = income - spent
  rows.income.label:SetText(string.format("Einnahmen (%d Trades)", bucket.trades or 0))
  rows.income.value:SetText(Money(income))
  rows.income.value:SetTextColor(unpack(C.accent))
  rows.spent.label:SetText(string.format("Runen (%d gekauft)", bucket.runesBought or 0))
  rows.spent.value:SetText(Money(spent))
  rows.portals.value:SetText(tostring(bucket.portals or 0))
  rows.net.value:SetText(Money(net))
  rows.net.value:SetTextColor(unpack(net < 0 and C.red or C.accent))

  local count = (C_Item and C_Item.GetItemCount) or GetItemCount
  local runes = ns.Destinations.runes
  -- a missing function, a nil or a secret result must not break the whole window
  local function Runes(id)
    local n = count and count(id)
    if (issecretvalue and issecretvalue(n)) or type(n) ~= "number" then return "?" end
    return tostring(n)
  end
  inventoryText:SetText(string.format("Runen im Gepäck: %s Portal, %s Teleport",
    Runes(runes.portal), Runes(runes.teleport)))

  groupPanel:Refresh()
  -- another tab hides the list; its target buttons must not cover that page
  if page ~= "overview" then groupPanel:ReleaseTargets() end
end

function Window.Refresh()
  if not frame or not frame:IsShown() then return end
  local s = ns.Settings.db

  Widgets.StyleStatus(statusPill, s.enabled)
  Widgets.StyleAd(postButton, s.enabled)
  for _, b in ipairs(tabs) do
    local selected = b.key == page
    local waiting = b.key == "requests" and ns.Requests:Count() > 0
    b.text:SetTextColor(unpack(waiting and C.accent or selected and C.text or C.muted))
    b.line:SetShown(selected)
    pages[b.key]:SetShown(selected)
    if b.key == "requests" then
      local n = ns.Requests:Count()
      local label = n > 0 and "Anfragen " .. n or "Anfragen"
      -- the label sets the tab width, so every tab moves with it
      if b.text:GetText() ~= label then
        b.text:SetText(label)
        LayoutTabs()
      end
    end
  end

  RefreshOverview()
  requestPanel:Refresh()
  for _, c in ipairs(Widgets.checks) do StyleCheck(c, c.get()) end
  for _, e in ipairs(Widgets.fields) do
    if not e:HasFocus() then e:SetText(e.get() or "") end
  end
  -- the thumb belongs to the mouse while it is held
  if not dragged then SyncSlider(s.scale) end
end

function Window.Toggle()
  -- the window is built at login; before that its data does not exist yet
  if not frame then
    ns.Messages.Print("Das Fenster ist erst nach dem Login verfügbar.")
    return
  end
  frame:SetShown(not frame:IsShown())
end

ns.Stats.onChange = Window.Refresh
ns.Commands.onToggle = Window.Toggle
