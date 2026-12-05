local _, ns = ...

local Widgets = ns.Widgets
local C, W, PAD, INNER, WHITE = Widgets.C, Widgets.W, Widgets.PAD, Widgets.INNER, Widgets.WHITE
local Flat, Text, Line, Section = Widgets.Flat, Widgets.Text, Widgets.Line, Widgets.Section
local Tooltip, Chip, Field = Widgets.Tooltip, Widgets.Chip, Widgets.Field
local FlowChips, StyleChip = Widgets.FlowChips, Widgets.StyleChip

local Window = {}
ns.Window = Window

local frame, statusPill, segButtons, netValue, netLabel, metaText
local kpi, tiles = {}, {}
local period = "session"

local function CreateShell()
  local s = ns.Settings.db

  frame = CreateFrame("Frame", "MageMoneyMakerFrame", UIParent, "BackdropTemplate")
  frame:SetWidth(W)
  frame:SetFrameStrata("MEDIUM")
  frame:SetClampedToScreen(true)
  frame:SetMovable(true)
  frame:EnableMouse(true)
  Flat(frame, C.bg)
  if s.pos then
    frame:SetPoint(s.pos[1], UIParent, s.pos[2], s.pos[3], s.pos[4])
  else
    frame:SetPoint("CENTER")
  end
  tinsert(UISpecialFrames, "MageMoneyMakerFrame")
  frame:Hide()
end

local function CreateHeader(y)
  local s = ns.Settings.db

  -- header is the drag handle
  local head = CreateFrame("Frame", nil, frame)
  head:SetPoint("TOPLEFT"); head:SetPoint("TOPRIGHT"); head:SetHeight(44)
  head:EnableMouse(true)
  head:RegisterForDrag("LeftButton")
  head:SetScript("OnDragStart", function() frame:StartMoving() end)
  head:SetScript("OnDragStop", function()
    frame:StopMovingOrSizing()
    local p, _, rp, x, py = frame:GetPoint()
    s.pos = { p, rp, x, py }
  end)

  local logo = head:CreateTexture(nil, "ARTWORK")
  logo:SetSize(24, 24)
  logo:SetPoint("LEFT", PAD, 0)
  logo:SetTexture((C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(11417)) or 135744)
  logo:SetTexCoord(0.08, 0.92, 0.08, 0.92)

  local title = Text(head, 14, C.text)
  title:SetPoint("TOPLEFT", logo, "TOPRIGHT", 10, 1)
  title:SetText("MoneyMaker")
  local sub = Text(head, 10, C.muted)
  sub:SetPoint("BOTTOMLEFT", logo, "BOTTOMRIGHT", 10, -1)
  sub:SetText("Portale und Wasser")

  local close = CreateFrame("Button", nil, head)
  close:SetSize(20, 20)
  close:SetPoint("RIGHT", -10, 0)
  close.t = Text(close, 16, C.muted)
  close.t:SetPoint("CENTER", 0, 1)
  close.t:SetText("×")
  close:SetScript("OnEnter", function(self) self.t:SetTextColor(unpack(C.text)) end)
  close:SetScript("OnLeave", function(self) self.t:SetTextColor(unpack(C.muted)) end)
  close:SetScript("OnClick", function() frame:Hide() end)

  statusPill = CreateFrame("Button", nil, head, "BackdropTemplate")
  statusPill:SetSize(84, 22)
  statusPill:SetPoint("RIGHT", close, "LEFT", -8, 0)
  statusPill.dot = statusPill:CreateTexture(nil, "OVERLAY")
  statusPill.dot:SetTexture(WHITE)
  statusPill.dot:SetSize(6, 6)
  statusPill.dot:SetPoint("LEFT", 10, 0)
  statusPill.text = Text(statusPill, 11)
  statusPill.text:SetPoint("LEFT", statusPill.dot, "RIGHT", 7, 0)
  statusPill:SetScript("OnClick", function() s.enabled = not s.enabled; Window.Refresh() end)
  Tooltip(statusPill, "Scanner", "Klick: Einladungen an- oder ausschalten.")

  Line(frame, y - 44)
  return y - 56
end

local function CreatePeriodSwitch(y)
  local seg = CreateFrame("Frame", nil, frame, "BackdropTemplate")
  seg:SetSize(INNER, 24)
  seg:SetPoint("TOPLEFT", PAD, y)
  Flat(seg, C.panel)
  segButtons = {}
  local periods = { { "session", "Sitzung" }, { "today", "Heute" }, { "total", "Gesamt" } }
  local segW = (INNER - 2) / #periods
  for i, p in ipairs(periods) do
    local b = CreateFrame("Button", nil, seg, "BackdropTemplate")
    b:SetSize(segW - 2, 20)
    b:SetPoint("TOPLEFT", 2 + (i - 1) * segW, -2)
    b.text = Text(b, 11)
    b.text:SetPoint("CENTER")
    b.text:SetText(p[2])
    b.key = p[1]
    b:SetScript("OnClick", function() period = p[1]; Window.Refresh() end)
    segButtons[i] = b
  end
  return y - 40
end

local function CreateMetrics(y)
  netLabel = Text(frame, 10, C.muted)
  netLabel:SetPoint("TOPLEFT", PAD, y)
  netLabel:SetText("NETTOGEWINN")
  netValue = Text(frame, 22, C.text)
  netValue:SetPoint("TOPLEFT", PAD, y - 14)

  y = y - 52
  local kW = (INNER - 12) / 3
  local kpis = {
    { "income", "Einnahmen" },
    { "spent",  "Runenkosten" },
    { "portals", "Portale gewirkt" },
  }
  for i, k in ipairs(kpis) do
    local t = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    t:SetSize(kW, 46)
    t:SetPoint("TOPLEFT", PAD + (i - 1) * (kW + 6), y)
    Flat(t, C.panel)
    local l = Text(t, 10, C.muted)
    l:SetPoint("TOPLEFT", 10, -8)
    l:SetText(k[2])
    t.value = Text(t, 13, C.text)
    t.value:SetPoint("BOTTOMLEFT", 10, 8)
    t.key = k[1]
    kpi[i] = t
  end

  y = y - 56
  metaText = Text(frame, 10, C.muted)
  metaText:SetPoint("TOPLEFT", PAD, y)
  metaText:SetWidth(INNER)
  metaText:SetJustifyH("LEFT")
  return y - 24
end

local function CreateServices(y)
  local s = ns.Settings.db
  y = Section(frame, "Einladen für", y)
  local cols, gap = 4, 6
  local tW = (INNER - (cols - 1) * gap) / cols
  local n = 0
  for _, d in ipairs(ns.Destinations.list) do
    if ns.Availability.available[d.key] then
      local b = CreateFrame("Button", nil, frame, "BackdropTemplate")
      b:SetSize(tW, 64)
      b:SetPoint("TOPLEFT", PAD + (n % cols) * (tW + gap), y - math.floor(n / cols) * (64 + gap))
      b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
      b.icon = b:CreateTexture(nil, "ARTWORK")
      b.icon:SetSize(28, 28)
      b.icon:SetPoint("TOP", 0, -9)
      b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
      local spell = d.portal or d.spells[#d.spells]
      b.icon:SetTexture((C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(spell)) or 134400)
      b.name = Text(b, 10, C.text, "CENTER")
      b.name:SetPoint("TOP", b.icon, "BOTTOM", 0, -5)
      b.name:SetWidth(tW - 6)
      b.name:SetText(d.service and "Wasser" or d.name)
      b.state = Text(b, 9, C.muted, "CENTER")
      b.state:SetPoint("TOP", b.name, "BOTTOM", 0, -1)
      b.dest = d
      b.hoverBg = true
      b:SetScript("OnClick", function(_, button)
        if button == "RightButton" then
          s.dest[d.key] = nil
        else
          s.dest[d.key] = not ns.Availability:IsActive(d)
        end
        Window.Refresh()
      end)
      Tooltip(b, d.service and "Wasser verkaufen" or ("Portal: " .. d.name),
        "Linksklick: an oder aus.", "Rechtsklick: automatisch (aktiv, sobald erlernt).")
      tiles[#tiles + 1] = b
      n = n + 1
    end
  end
  return y - math.ceil(n / cols) * (64 + gap) - 14
end

local function CreatePricesAndTexts(y)
  local s = ns.Settings.db
  y = Section(frame, "Preise und Texte", y)
  local half = (INNER - 6) / 2
  Field(frame, half, "Portal", function() return s.portalPrice end, function(v) s.portalPrice = v end,
    "Preis pro Portal. Eine reine Zahl wird als Gold gelesen, z. B. 1 = 1g. Auch 1g 50s ist möglich.")
    :SetPoint("TOPLEFT", PAD, y)
  Field(frame, half, "Wasser / Stack", function() return s.waterPrice end, function(v) s.waterPrice = v end,
    "Preis pro Stack Wasser. Eine reine Zahl wird als Gold gelesen.")
    :SetPoint("TOPLEFT", PAD + half + 6, y)
  y = y - 32
  local placeholders = "Platzhalter: {name} = Käufer, {angebot} = z. B. \"Portal to Orgrimmar: 1g\", {ziel}, {preis}."
  Field(frame, INNER, "Begrüßung", function() return s.greetText end, function(v) s.greetText = v end,
    "Wird beim Einladen an den Käufer geflüstert. " .. placeholders):SetPoint("TOPLEFT", PAD, y)
  y = y - 32
  Field(frame, INNER, "Abschied", function() return s.byeText end, function(v) s.byeText = v end,
    "Wird nach einem bezahlten Handel geflüstert. Platzhalter: {name}."):SetPoint("TOPLEFT", PAD, y)
  y = y - 34

  local post = CreateFrame("Button", nil, frame, "BackdropTemplate")
  post:SetSize(INNER, 28)
  post:SetPoint("TOPLEFT", PAD, y)
  Flat(post, C.accent, C.accent)
  post.t = Text(post, 12, { 0.12, 0.09, 0.03, 1 })
  post.t:SetPoint("CENTER")
  post.t:SetText("Werbung im Handel posten")
  post:SetScript("OnClick", function() ns.Messages:PostAd() end)
  post:SetScript("OnEnter", function(self)
    self:SetBackdropColor(1, 0.84, 0.45, 1)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Vorschau", 1, 1, 1)
    GameTooltip:AddLine(ns.Messages:BuildAd() or "Kein Service aktiv.", 0.7, 0.7, 0.72, true)
    GameTooltip:Show()
  end)
  post:SetScript("OnLeave", function(self)
    self:SetBackdropColor(unpack(C.accent))
    GameTooltip:Hide()
  end)
  return y - 28 - 20
end

local function CreateSources(y)
  local s = ns.Settings.db
  y = Section(frame, "Chat-Quellen", y)
  local srcList = {}
  for _, ch in ipairs({
    { "CHANNEL", "Handel und Kanäle" }, { "SAY", "Sagen" }, { "YELL", "Schreien" }, { "WHISPER", "Flüstern" },
  }) do
    srcList[#srcList + 1] = Chip(frame, ch[2],
      function() return s.channels[ch[1]] end,
      function(v) s.channels[ch[1]] = v end)
  end
  return FlowChips(frame, srcList, y) - 8
end

local function CreateOptions(y)
  local s = ns.Settings.db
  y = Section(frame, "Optionen", y)
  local optList = {
    Chip(frame, "Flüstern: Stadtname reicht", function() return s.whisperLoose end, function(v) s.whisperLoose = v end,
      "Bei Flüsternachrichten genügt der Stadtname, ein Kaufwort wie WTB ist nicht nötig."),
    Chip(frame, "Begrüßung flüstern", function() return s.whisperPrice end, function(v) s.whisperPrice = v end,
      "Flüstert beim Einladen die Begrüßung mit Preis."),
    Chip(frame, "Abschied flüstern", function() return s.sendBye end, function(v) s.sendBye = v end,
      "Flüstert nach einem bezahlten Handel den Abschiedstext."),
    Chip(frame, "Deutsch", function() return s.german end, function(v) s.german = v end,
      "Werbung und {angebot} auf Deutsch statt Englisch. Deine eigenen Texte bleiben, wie du sie schreibst."),
    Chip(frame, "Ton bei Beitritt", function() return s.joinSound end, function(v) s.joinSound = v end),
    Chip(frame, "Auto-Schlachtzug", function() return s.autoRaid end, function(v) s.autoRaid = v end,
      "Wandelt die Gruppe in einen Schlachtzug um, sobald sie voll ist."),
  }
  return FlowChips(frame, optList, y) - 6
end

local function CreateFooter(y)
  Line(frame, y)
  local reset = CreateFrame("Button", nil, frame)
  reset:SetSize(120, 26)
  reset:SetPoint("TOPLEFT", PAD - 2, y - 4)
  reset.t = Text(reset, 10, C.muted, "LEFT")
  reset.t:SetPoint("LEFT", 2, 0)
  reset.t:SetText("Sitzung zurücksetzen")
  reset:SetScript("OnEnter", function(self) self.t:SetTextColor(unpack(C.text)) end)
  reset:SetScript("OnLeave", function(self) self.t:SetTextColor(unpack(C.muted)) end)
  reset:SetScript("OnClick", function() ns.Commands:Run("reset") end)

  local ver = Text(frame, 10, C.muted, "RIGHT")
  ver:SetPoint("TOPRIGHT", -PAD, y - 12)
  local getMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
  ver:SetText("v" .. (getMeta and getMeta("MageMoneyMaker", "Version") or ""))
  return y
end

function Window.Create()
  if frame then return end
  CreateShell()

  local y = CreateHeader(0)
  y = CreatePeriodSwitch(y)
  y = CreateMetrics(y)
  y = CreateServices(y)
  y = CreatePricesAndTexts(y)
  y = CreateSources(y)
  y = CreateOptions(y)
  y = CreateFooter(y)

  frame:SetHeight(-y + 30)
  frame:SetScript("OnShow", Window.Refresh)
  Window.Refresh()
end

function Window.Refresh()
  if not frame or not frame:IsShown() then return end
  local s = ns.Settings.db

  if s.enabled then
    Flat(statusPill, { 0.36, 0.80, 0.50, 0.12 }, { 0.36, 0.80, 0.50, 0.6 })
    statusPill.dot:SetVertexColor(unpack(C.green))
    statusPill.text:SetText("Aktiv")
    statusPill.text:SetTextColor(unpack(C.green))
  else
    Flat(statusPill, C.panel, C.border)
    statusPill.dot:SetVertexColor(unpack(C.muted))
    statusPill.text:SetText("Pausiert")
    statusPill.text:SetTextColor(unpack(C.muted))
  end

  for _, b in ipairs(segButtons) do
    if b.key == period then
      Flat(b, C.hover, C.border)
      b.text:SetTextColor(unpack(C.text))
    else
      Flat(b, C.panel, C.panel)
      b.text:SetTextColor(unpack(C.muted))
    end
  end

  local bk = ns.Stats:Bucket(period)
  local net = (bk.income or 0) - (bk.spent or 0)
  netValue:SetText(ns.Messages.Money(net))
  netValue:SetTextColor(unpack(net < 0 and C.red or C.text))

  for _, t in ipairs(kpi) do
    local v = bk[t.key] or 0
    t.value:SetText(t.key == "portals" and tostring(v) or ns.Messages.Money(v))
  end

  local count = (C_Item and C_Item.GetItemCount) or GetItemCount
  metaText:SetText(string.format("%d bezahlte Trades  ·  %d Runen gekauft  ·  Im Inventar: %d Portal-, %d Teleport-Runen",
    bk.trades or 0, bk.runesBought or 0, count(ns.Destinations.runes.portal) or 0, count(ns.Destinations.runes.teleport) or 0))

  for _, b in ipairs(tiles) do
    local d = b.dest
    local active = ns.Availability:IsActive(d)
    local manual = s.dest[d.key] ~= nil
    if active then
      Flat(b, C.accentBg, C.accent)
      b.icon:SetDesaturated(false)
      b.icon:SetAlpha(1)
      b.name:SetTextColor(unpack(C.text))
    else
      Flat(b, C.panel, C.border)
      b.icon:SetDesaturated(true)
      b.icon:SetAlpha(0.45)
      b.name:SetTextColor(unpack(C.muted))
    end
    local state
    if not ns.Availability.known[d.key] then
      state = "Nicht erlernt"
    elseif manual then
      state = active and "An · manuell" or "Aus · manuell"
    else
      state = active and "An" or "Aus"
    end
    b.state:SetText(state)
  end

  for _, c in ipairs(Widgets.chips) do StyleChip(c, c.get()) end
  for _, e in ipairs(Widgets.fields) do
    if not e:HasFocus() then e:SetText(e.get() or "") end
  end
end

function Window.Toggle()
  if not frame then Window.Create() end
  frame:SetShown(not frame:IsShown())
end

Widgets.onChange = Window.Refresh
ns.Stats.onChange = Window.Refresh
ns.Events.onChange = Window.Refresh
ns.Events.onLogin = Window.Create
ns.Commands.onToggle = Window.Toggle
