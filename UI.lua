local _, ns = ...

local WHITE = "Interface\\Buttons\\WHITE8x8"
local W, PAD = 380, 14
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

local frame, statusPill, segButtons, netValue, netLabel, metaText
local kpi, tiles, chips, fields = {}, {}, {}, {}
local period = "session"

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
  return t
end

local function Section(parent, label, y)
  local t = Text(parent, 10, C.muted)
  t:SetPoint("TOPLEFT", PAD, y)
  t:SetText(label:upper())
  t:SetSpacing(2)
  return y - 18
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
    if self.hoverBg then ns.UI_Refresh() end
  end)
end

local function Chip(parent, label, get, set, tip)
  local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
  b.text = Text(b, 11)
  b.text:SetPoint("CENTER")
  b.text:SetText(label)
  b:SetSize(math.ceil(b.text:GetStringWidth()) + 22, 22)
  b.get, b.set = get, set
  b:SetScript("OnClick", function() set(not get()); ns.UI_Refresh() end)
  if tip then Tooltip(b, label, tip) end
  chips[#chips + 1] = b
  return b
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
  e:SetScript("OnEditFocusGained", function(self) self:SetBackdropBorderColor(unpack(C.accent)) end)
  e:SetScript("OnEditFocusLost", function(self)
    self:SetBackdropBorderColor(unpack(C.border))
    set(self:GetText())
  end)
  e:SetScript("OnTextChanged", function(self, user) if user then set(self:GetText()) end end)
  e:SetScript("OnEnterPressed", e.ClearFocus)
  e:SetScript("OnEscapePressed", e.ClearFocus)
  if tip then
    e:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:AddLine(label, 1, 1, 1)
      GameTooltip:AddLine(tip, 0.7, 0.7, 0.72, true)
      GameTooltip:Show()
    end)
    e:SetScript("OnLeave", GameTooltip_Hide)
  end
  fields[#fields + 1] = e
  return e
end

local function FlowChips(parent, list, y)
  local x = PAD
  for _, b in ipairs(list) do
    local w = b:GetWidth()
    if x + w > W - PAD then x = PAD; y = y - 28 end
    b:SetPoint("TOPLEFT", x, y)
    x = x + w + 6
  end
  return y - 28
end

local function StyleChip(b, on)
  if on then
    Flat(b, C.accentBg, C.accent)
    b.text:SetTextColor(unpack(C.accent))
  else
    Flat(b, C.panel, C.border)
    b.text:SetTextColor(unpack(C.muted))
  end
end

function ns.UI_Create()
  if frame then return end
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

  -- header is the drag handle
  local head = CreateFrame("Frame", nil, frame)
  head:SetPoint("TOPLEFT"); head:SetPoint("TOPRIGHT"); head:SetHeight(44)
  head:EnableMouse(true)
  head:RegisterForDrag("LeftButton")
  head:SetScript("OnDragStart", function() frame:StartMoving() end)
  head:SetScript("OnDragStop", function()
    frame:StopMovingOrSizing()
    local p, _, rp, x, y = frame:GetPoint()
    s.pos = { p, rp, x, y }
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
  statusPill:SetScript("OnClick", function() s.enabled = not s.enabled; ns.UI_Refresh() end)
  Tooltip(statusPill, "Scanner", "Klick: Einladungen an- oder ausschalten.")

  Line(frame, -44)

  local y = -56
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
    b:SetScript("OnClick", function() period = p[1]; ns.UI_Refresh() end)
    segButtons[i] = b
  end

  y = y - 40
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

  y = Section(frame, "Einladen für", y - 24)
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
        ns.UI_Refresh()
      end)
      Tooltip(b, d.service and "Wasser verkaufen" or ("Portal: " .. d.name),
        "Linksklick: an oder aus.", "Rechtsklick: automatisch (aktiv, sobald erlernt).")
      tiles[#tiles + 1] = b
      n = n + 1
    end
  end
  y = y - math.ceil(n / cols) * (64 + gap) - 14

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
  y = y - 28 - 20

  y = Section(frame, "Chat-Quellen", y)
  local srcList = {}
  for _, ch in ipairs({
    { "CHANNEL", "Handel und Kanäle" }, { "SAY", "Sagen" }, { "YELL", "Schreien" }, { "WHISPER", "Flüstern" },
  }) do
    srcList[#srcList + 1] = Chip(frame, ch[2],
      function() return s.channels[ch[1]] end,
      function(v) s.channels[ch[1]] = v end)
  end
  y = FlowChips(frame, srcList, y) - 8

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
  y = FlowChips(frame, optList, y) - 6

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

  frame:SetHeight(-y + 30)
  frame:SetScript("OnShow", ns.UI_Refresh)
  ns.UI_Refresh()
end

function ns.UI_Refresh()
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

  for _, c in ipairs(chips) do StyleChip(c, c.get()) end
  for _, e in ipairs(fields) do
    if not e:HasFocus() then e:SetText(e.get() or "") end
  end
end

function ns.UI_Toggle()
  if not frame then ns.UI_Create() end
  frame:SetShown(not frame:IsShown())
end

ns.Stats.onChange = ns.UI_Refresh
ns.Events.onChange = ns.UI_Refresh
ns.Events.onLogin = ns.UI_Create
ns.Commands.onToggle = ns.UI_Toggle
