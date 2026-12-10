local AD = "WTS Portals to Orgrimmar, Undercity - 1g // Water - 20s per stack // Whisper 'inv' for instant invite!"
local AD_BUTTON = "Werbung posten"

local function open(opts)
  local w = Wow.boot(opts)
  w:slash("")
  return w
end

local function paidTrade(w, copper)
  w.state.trade.name = "Alice"
  w:fire("TRADE_SHOW")
  w.state.trade.money = copper
  w:fire("TRADE_MONEY_CHANGED")
  w:fire("UI_INFO_MESSAGE", 1, ERR_TRADE_COMPLETE)
end

local function click(w, text, button)
  w:click(w:byText(text), button)
end

local function netProfit(w)
  return w:textsOf(w:byText("Netto"))[2]
end

local function shownTexts(w)
  local shown = {}
  for _, text in ipairs(w:allText()) do shown[text] = true end
  return shown
end

local function tileState(w, short)
  w:hover(w:byText(short))
  return w:tooltip()[2]
end

local function lineWith(w, needle)
  for _, line in ipairs(w.printed) do
    if line:find(needle, 1, true) then return line end
  end
end

test("window opens and closes with /mmm", function()
  local w = Wow.boot()
  local window = w:frame("MageMoneyMakerFrame")
  eq(window:IsShown(), false)
  w:slash("")
  eq(window:IsShown(), true)
  w:slash("")
  eq(window:IsShown(), false)
  local special = false
  for _, name in ipairs(UISpecialFrames) do
    if name == "MageMoneyMakerFrame" then special = true end
  end
  ok(special, "window is not closable with escape")
end)

test("tiles exist for own faction and water", function()
  local w = open()
  for _, short in ipairs({ "Org", "UC", "TB", "Wasser" }) do
    ok(w:byText(short), "missing tile " .. short)
  end
  for _, fs in ipairs(w.fontStrings) do
    ok(fs._text ~= "SW", "tile of the other faction")
  end
end)

test("tile states", function()
  local w = open()
  eq(tileState(w, "Org"), "An")
  eq(tileState(w, "TB"), "Nicht erlernt")
  click(w, "Org")
  eq(w:db().settings.dest.ORG, false)
  eq(tileState(w, "Org"), "Aus - manuell")
  click(w, "Org", "RightButton")
  eq(w:db().settings.dest.ORG, nil)
  eq(tileState(w, "Org"), "An")
end)

test("tile tooltip names the service and its clicks", function()
  local w = open()
  w:hover(w:byText("Org"))
  eq(w:tooltip(), { "Portal: Orgrimmar", "An", "Automatisch an, weil der Zauber erlernt ist.",
    "Linksklick: an oder aus.", "Rechtsklick: automatisch (aktiv, sobald erlernt)." })
  w:hover(w:byText("Wasser"))
  eq(w:tooltip()[1], "Wasser verkaufen")
end)

test("a click updates the open tooltip", function()
  local w = open()
  w:hover(w:byText("Org"))
  click(w, "Org")
  eq(w:tooltip()[2], "Aus - manuell")
end)

test("status pill toggles the scanner", function()
  local w = open()
  local pill = w:byText("Aktiv", w:frame("MageMoneyMakerFrame"))
  w:click(pill)
  eq(w:db().settings.enabled, false)
  eq(w:textsOf(pill), { "Pausiert" })
end)

test("period switch", function()
  local w = open()
  paidTrade(w, 10000)
  w:slash("reset")
  click(w, "Sitzung")
  eq(netProfit(w), "0g 0s 0c")
  click(w, "Gesamt")
  eq(netProfit(w), "1g 0s 0c")
end)

test("net profit turns negative", function()
  local w = open()
  w.state.merchant.items[1] = { id = 17032, price = 2000, stack = 1 }
  w:buy(1, 5)
  eq(netProfit(w), "-1g 0s 0c")
end)

test("price field writes settings", function()
  local w = open()
  w:type(w:byText("Portal"), "2")
  eq(w:db().settings.portalPrice, "2")
  w:type(w:byText("Wasser / Stack"), "30s")
  eq(w:db().settings.waterPrice, "30s")
end)

test("text fields write settings", function()
  local w = open()
  local greet, bye = w:byText("Begrüßung"), w:byText("Abschied")
  w:type(greet, "Hello {name}")
  w:blur(greet)
  w:type(bye, "Bye {name}")
  w:blur(bye)
  eq(w:db().settings.greetText, "Hello {name}")
  eq(w:db().settings.byeText, "Bye {name}")
end)

test("ad button posts in trade", function()
  local w = open()
  click(w, AD_BUTTON)
  eq(w.sent[1], { AD, "CHANNEL", nil, 2 })
  eq(#w.blocked, 0)
end)

test("ad button without trade channel yells", function()
  local w = open({ channels = {} })
  click(w, AD_BUTTON)
  eq(w.sent[1], { AD, "YELL" })
  ok(lineWith(w, "Kein Handelschannel"), "missing fallback notice")
end)

test("ad button with nothing active", function()
  local w = open({ known = {} })
  click(w, AD_BUTTON)
  eq(#w.sent, 0)
  eq(#w.blocked, 0)
  ok(lineWith(w, "Kein Service aktiv"), "missing notice")
end)

test("ad preview tooltip", function()
  local w = open()
  w:hover(w:byText(AD_BUTTON))
  eq(w:tooltip(), { "Vorschau", AD })
end)

test("chips write settings", function()
  local w = open()
  click(w, "Deutsch")
  eq(w:db().settings.german, true)
  click(w, "Sagen")
  eq(w:db().settings.channels.SAY, false)
end)

test("reset link", function()
  local w = open()
  paidTrade(w, 10000)
  click(w, "Sitzung zurücksetzen")
  eq(w:session().income, 0)
  eq(w:db().stats.total.income, 10000)
end)

test("footer shows version", function()
  local w = open({ version = "9.8.7" })
  click(w, "Optionen")
  ok(shownTexts(w)["v9.8.7"], "missing version")
end)

test("window position is saved and restored", function()
  local w = open()
  local head = w:byText("MoneyMaker")
  head._scripts.OnDragStart(head)
  -- the client moves the anchor while dragging
  w:frame("MageMoneyMakerFrame"):SetPoint("CENTER", UIParent, "TOPLEFT", 120, -45)
  head._scripts.OnDragStop(head)
  eq(w:db().settings.pos, { "CENTER", "TOPLEFT", 120, -45 })

  local again = Wow.boot({ db = w:db() })
  local point, relativeTo, relativePoint, x, y = again:frame("MageMoneyMakerFrame"):GetPoint()
  eq({ point, relativePoint, x, y }, { "CENTER", "TOPLEFT", 120, -45 })
  ok(relativeTo == UIParent, "not anchored to UIParent")
end)

test("stats refresh while open", function()
  local w = open()
  local income = w:byText("Einnahmen (0 Trades)")
  eq(w:textsOf(income)[2], "0g 0s 0c")
  paidTrade(w, 10000)
  eq(w:textsOf(income), { "Einnahmen (1 Trades)", "1g 0s 0c" })
end)

test("legacy client builds the window", function()
  local w = open({ api = "legacy" })
  eq(w:frame("MageMoneyMakerFrame"):IsShown(), true)
  local meta = false
  for _, text in ipairs(w:allText()) do
    if text:find("Runen im Gepäck", 1, true) then meta = true end
  end
  ok(meta, "missing meta line")
end)

test("window is compact", function()
  local w = open()
  local f = w:frame("MageMoneyMakerFrame")
  eq(f:GetWidth(), 270)
  ok(f:GetHeight() > 0 and f:GetHeight() <= 480, "height " .. f:GetHeight())
end)

test("tabs switch pages", function()
  local w = open()
  local shown = function(t) return shownTexts(w)[t] end
  ok(shown("Werbung posten")); ok(not shown("Größe"))
  click(w, "Optionen"); ok(shown("Größe")); ok(not shown("Werbung posten"))
  click(w, "Texte"); ok(shown("Platzhalter: {name} {angebot} {ziel} {preis}"))
  ok(not shown("Größe"))
  click(w, "Übersicht"); ok(shown("Werbung posten"))
end)

test("switching tabs saves a focused text field", function()
  local w = open()
  click(w, "Texte")
  local greet = w:byText("Begrüßung")
  greet._focus = true
  greet:SetText("Hi there")
  greet.ClearFocus = function(self) w:blur(self) end
  click(w, "Optionen")
  eq(greet:HasFocus(), false)
  eq(w:db().settings.greetText, "Hi there")
end)

test("icon fallback text without spell texture", function()
  local w = open({ api = "legacy" })
  ok(shownTexts(w)["Org"], "fallback label not shown")
  local m = open()
  ok(not shownTexts(m)["Org"], "fallback shown despite texture")
end)

-- The stub reports userInput = false for every SetValue, like a client that does not tell,
-- so a dragged thumb is simulated with plain SetValue calls.
local function dragSlider(slider, ...)
  for _, value in ipairs({ ... }) do slider:SetValue(value) end
end

local function releaseSlider(slider)
  local release = assert(slider._scripts.OnMouseUp, "the slider does not watch the mouse release")
  release(slider, "LeftButton")
end

test("slider scales and saves when the mouse is released", function()
  local w = open()
  local slider = w:byText("Größe")
  dragSlider(slider, 87)
  releaseSlider(slider)
  eq(w:db().settings.scale, 85)
  eq(w:frame("MageMoneyMakerFrame"):GetScale(), 0.85)
  ok(w:byText("85 %"))
  eq(slider:GetValue(), 85)
  eq(w:db().settings.pos[1], "TOPLEFT")
end)

test("the size slider hears the mouse", function()
  local w = open()
  ok(w:byText("Größe")._mouse, "a slider without a template does not take mouse input by itself")
end)

test("dragging the size slider moves only its label", function()
  local w = open()
  local slider = w:byText("Größe")
  dragSlider(slider, 87, 115)
  ok(w:byText("115 %"))
  eq(w:frame("MageMoneyMakerFrame"):GetScale(), 1)
  eq(w:db().settings.scale, 100)
  eq(w:db().settings.pos, nil)
end)

test("a refresh while the slider is held leaves the thumb alone", function()
  local w = open()
  local slider = w:byText("Größe")
  dragSlider(slider, 115)
  MageMoneyMaker.Window.Refresh()
  eq(slider:GetValue(), 115)
  ok(w:byText("115 %"))
  releaseSlider(slider)
  eq(w:db().settings.scale, 115)
end)

test("a refresh moves the thumb without saving or rescaling", function()
  local w = open()
  local f = w:frame("MageMoneyMakerFrame")
  local slider = w:byText("Größe")
  -- a client that flags every change as user input must not fool the window
  slider.SetValue = function(self, value)
    local changed = self._value ~= value
    self._value = value
    if changed then self._scripts.OnValueChanged(self, value, true) end
  end
  local applied, setScale = 0, f.SetScale
  f.SetScale = function(self, scale)
    applied = applied + 1
    setScale(self, scale)
  end
  w:db().settings.scale = 90
  MageMoneyMaker.Window.Refresh()
  eq(slider:GetValue(), 90)
  ok(w:byText("90 %"))
  eq(applied, 0)
  eq(w:db().settings.scale, 90)
  eq(w:db().settings.pos, nil)
end)

test("closing the window mid-drag drops the unfinished size", function()
  local w = open()
  local slider = w:byText("Größe")
  dragSlider(slider, 115)
  assert(slider._scripts.OnHide, "the slider does not notice being hidden")(slider)
  MageMoneyMaker.Window.Refresh()
  eq(slider:GetValue(), 100)
  ok(w:byText("100 %"))
  releaseSlider(slider)
  eq(w:db().settings.scale, 100)
  eq(w:db().settings.pos, nil)
end)

test("a click on the slider that changes nothing saves nothing", function()
  local w = open()
  releaseSlider(w:byText("Größe"))
  eq(w:db().settings.pos, nil)
  eq(w:frame("MageMoneyMakerFrame"):GetScale(), 1)
end)

test("saved scale applies on load", function()
  local w = Wow.boot({ db = { settings = { destAuto = true, scale = 115 } } })
  eq(w:frame("MageMoneyMakerFrame"):GetScale(), 1.15)
  eq(w:byText("Größe"):GetValue(), 115)
  eq(w:db().settings.pos, nil)
end)

test("corner grip scales the window", function()
  local w = open()
  local f = w:frame("MageMoneyMakerFrame")
  f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", 100, 600)
  w:drag(f.grip, 100 + 270, 100 + 270 * 1.1)
  eq(w:db().settings.scale, 110)
end)

test("the grip and the slider stay in sync", function()
  local w = open()
  local f = w:frame("MageMoneyMakerFrame")
  local slider = w:byText("Größe")
  f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", 100, 600)
  w:drag(f.grip, 100 + 270, 100 + 270 * 1.1)
  eq(slider:GetValue(), 110)
  ok(w:byText("110 %"))

  dragSlider(slider, 75)
  releaseSlider(slider)
  eq(f:GetScale(), 0.75)
  eq(w:db().settings.scale, 75)

  -- the grip carries on from the size the slider left behind
  w:drag(f.grip, 100 + 270 * 0.75, 100 + 270)
  eq(w:db().settings.scale, 100)
  eq(slider:GetValue(), 100)
  ok(w:byText("100 %"))
end)

test("group section in the window", function()
  local w = open({ members = { "Bob" } })
  local f = w:frame("MageMoneyMakerFrame")
  ok(w:byText("Gruppe (1)", f))
  w:join("Cid")
  ok(w:byText("Gruppe (2)", f))
end)

test("chat source and whisper options say what they do", function()
  local w = open()
  click(w, "Optionen")
  w:hover(w:byText("Handel und Kanäle"))
  eq(w:tooltip(), { "Handel und Kanäle", "Liest den Handelschannel und alle anderen Chat-Kanäle." })
  w:hover(w:byText("Flüstern: Stadt ok"))
  eq(w:tooltip(), { "Flüstern: Stadt ok",
    "Bei Flüsternachrichten genügt der Stadtname, ein Kaufwort wie WTB ist nicht nötig." })
  click(w, "Handel und Kanäle")
  eq(w:db().settings.channels.CHANNEL, false)
  click(w, "Flüstern: Stadt ok")
  eq(w:db().settings.whisperLoose, false)
end)

local function requestsPage(w)
  local f = w:frame("MageMoneyMakerFrame")
  w:click(w:byText("Anfragen", f))
  return f
end

test("requests tab lists, invites and dismisses", function()
  local w = open()
  local f = w:frame("MageMoneyMakerFrame")
  ok(w:byText("Anfragen", f))
  w:chat("CHAT_MSG_CHANNEL", "lf mage", "Ann")
  w:chat("CHAT_MSG_CHANNEL", "wtb portal", "Bob")
  w:click(w:byText("Anfragen 2", f))
  ok(w:byText("Anfragen (2)", f))
  w:advance(1)
  w:click(w:byText("Ann", f).invite)
  eq(w.invites, { "Ann" })
  eq(w.sent[1][1], "Which city do you need?")
  ok(w:byText("Anfragen 1", f))
  w:click(w:byText("Bob", f).dismiss)
  ok(w:byText("Keine Anfragen", f))
  ok(w:byText("Anfragen", f))
end)

test("a request row that just changed ignores clicks", function()
  local w = open()
  local f = w:frame("MageMoneyMakerFrame")
  w:chat("CHAT_MSG_CHANNEL", "lf mage", "Ann")
  w:chat("CHAT_MSG_CHANNEL", "lf mage", "Bob")
  local bob = w:byText("Bob", f)
  w:click(bob.invite)
  w:click(bob.dismiss)
  eq(#w.invites, 0)
  eq(MageMoneyMaker.Requests:Count(), 2)
  w:advance(1)
  w:click(bob.invite)
  eq(w.invites, { "Bob" })
end)

test("request row tooltip shows the message", function()
  local w = open()
  local f = w:frame("MageMoneyMakerFrame")
  w:chat("CHAT_MSG_CHANNEL", "lf mage pls", "Ann")
  w:hover(w:byText("Ann", f))
  eq(w:tooltip(), { "Ann", "lf mage pls" })
end)

test("request text is shown without link and colour codes", function()
  local w = open()
  local f = requestsPage(w)
  w:chat("CHAT_MSG_CHANNEL",
    "lf mage |cff71d5ff|Hspell:11417|h[Portal]|h|r |TInterface/Icons/x:0|t a || b | c", "Ann")
  local row = w:byText("Ann", f)
  eq(row.text:GetText(), "lf mage [Portal]  a || b || c")
  w:hover(row)
  eq(w:tooltip(), { "Ann", "lf mage [Portal]  a || b || c" })
end)

test("an open request tooltip follows the row", function()
  local w = open()
  local f = requestsPage(w)
  w:chat("CHAT_MSG_CHANNEL", "lf mage one", "Ann")
  w:chat("CHAT_MSG_CHANNEL", "lf mage two", "Bob")
  local row = w:byText("Bob", f)
  w:hover(row)
  MageMoneyMaker.Requests:Dismiss("Bob")
  eq(w:tooltip(), { "Ann", "lf mage one" })
  MageMoneyMaker.Requests:Dismiss("Ann")
  eq(GameTooltip:IsShown(), false)
end)

test("request buttons explain themselves", function()
  local w = open()
  local f = requestsPage(w)
  w:chat("CHAT_MSG_CHANNEL", "lf mage", "Ann")
  local row = w:byText("Ann", f)
  w:hover(row.invite)
  eq(w:tooltip(), { "Einladen", 'Lädt ein. Nach der Stadt wird nur gefragt, wenn "Begrüßung flüstern" an ist.' })
  w:hover(row.dismiss)
  eq(w:tooltip(), { "x", "Anfrage verwerfen" })
  eq(row.dismiss.text._color, MageMoneyMaker.Widgets.C.red)
end)

test("paused request page says so", function()
  local w = open()
  local f = w:frame("MageMoneyMakerFrame")
  w:chat("CHAT_MSG_CHANNEL", "lf mage", "Ann")
  w:slash("off")
  ok(w:byText("Pausiert: keine Anfragen", f))
  ok(w:byText("Anfragen", f))
end)

-- the default font may lack these, and a button whose only label is one would be invisible
local MISSING_GLYPHS = {
  ["\195\151"] = "a multiplication sign", ["\226\128\147"] = "an en dash", ["\194\183"] = "a middle dot",
}

test("UI strings keep to glyphs every font has", function()
  local found = {}
  for _, path in ipairs(Wow.tocFiles(ROOT)) do
    if path:match("^UI/") then
      local file = assert(io.open(ROOT .. "/" .. path, "rb"))
      local source = file:read("*a")
      file:close()
      for glyph, name in pairs(MISSING_GLYPHS) do
        if source:find(glyph, 1, true) then found[#found + 1] = path .. " has " .. name end
      end
    end
  end
  table.sort(found)
  eq(found, {})
end)

local function near(a, b, label)
  ok(math.abs(a - b) < 1e-6, label .. ": " .. a .. " is not " .. b)
end

-- the tab buttons from left to right, the last one with the label it reads right now
local function tabRow(w, requestsLabel)
  local f = w:frame("MageMoneyMakerFrame")
  local row = {}
  for _, label in ipairs({ "Übersicht", "Texte", "Optionen", requestsLabel }) do
    local tab = w:byText(label, f)
    local _, _, _, x = tab:GetPoint()
    row[#row + 1] = { label = label, x = x, width = tab:GetWidth(), text = tab.text:GetStringWidth() }
  end
  return row
end

-- every label has the same room around it, the tabs follow each other without a gap or an
-- overlap, and the last one ends exactly at the right edge of the content
local function expectTabsFit(w, requestsLabel)
  local Widgets = MageMoneyMaker.Widgets
  local row = tabRow(w, requestsLabel)
  local pad = row[1].width - row[1].text
  ok(pad > 0, "no room around the first label")
  local edge = Widgets.PAD
  for _, tab in ipairs(row) do
    near(tab.x, edge, tab.label .. " starts where the previous tab ends")
    near(tab.width - tab.text, pad, tab.label .. " has its own padding")
    edge = tab.x + tab.width
  end
  near(edge, Widgets.PAD + Widgets.INNER, "the tabs end at the right edge")
  return row
end

test("tabs share the inner width whatever the requests label says", function()
  local w = open()
  local none = expectTabsFit(w, "Anfragen")
  local senders = { "Ann", "Bob", "Cid", "Dan", "Eve" }
  for _, name in ipairs(senders) do w:chat("CHAT_MSG_CHANNEL", "lf mage", name) end
  eq(MageMoneyMaker.Requests:Count(), 5)
  local five = expectTabsFit(w, "Anfragen 5")
  ok(five[4].width > none[4].width, "the requests tab did not grow with its label")
  ok(five[1].width < none[1].width, "the other tabs did not give way")
  for _, name in ipairs(senders) do MageMoneyMaker.Requests:Dismiss(name) end
  expectTabsFit(w, "Anfragen")
end)

local UNLEARNED = "Von Hand an, aber Zauber nicht erlernt: es wird eingeladen, du kannst aber nicht liefern."

test("a service on by hand without its spell is flagged in red", function()
  local w = open()
  local C = MageMoneyMaker.Widgets.C
  local tile = w:byText("TB")
  eq(tile._border, C.border)
  eq(tileState(w, "TB"), "Nicht erlernt")
  click(w, "TB")
  eq(w:db().settings.dest.TB, true)
  eq(tile._border, C.red)
  -- the click refreshes the open tooltip
  eq(w:tooltip(), { "Portal: Donnerfels", "An - manuell", UNLEARNED,
    "Linksklick: an oder aus.", "Rechtsklick: automatisch (aktiv, sobald erlernt)." })
  click(w, "TB", "RightButton")
  eq(tile._border, C.border)
  eq(w:tooltip()[2], "Nicht erlernt")
  eq(#w:tooltip(), 5)
end)

test("switching an unlearned service off again takes the flag away", function()
  local w = open()
  local C = MageMoneyMaker.Widgets.C
  local tile = w:byText("TB")
  click(w, "TB")
  click(w, "TB")
  eq(w:db().settings.dest.TB, false)
  eq(tile._border, C.border)
  eq(w:tooltip()[2], "Aus - manuell")
end)

test("learning the spell takes the flag away", function()
  local w = open()
  local C = MageMoneyMaker.Widgets.C
  local tile = w:byText("TB")
  click(w, "TB")
  eq(tile._border, C.red)
  w:learn(11420)
  eq(tile._border, C.accent)
  eq(tileState(w, "TB"), "An - manuell")
  eq(#w:tooltip(), 5)
end)

test("learned services never show the flag", function()
  local w = open()
  local C = MageMoneyMaker.Widgets.C
  local org = w:byText("Org")
  eq(org._border, C.accent)
  eq(tileState(w, "Org"), "An")
  eq(#w:tooltip(), 5)
  click(w, "Org")
  eq(org._border, C.border)
  click(w, "Org")
  eq(org._border, C.accent)
  eq(tileState(w, "Org"), "An - manuell")
  eq(#w:tooltip(), 5)
end)

test("the water tile is flagged like a portal", function()
  local w = open({ known = {} })
  local C = MageMoneyMaker.Widgets.C
  local tile = w:byText("Wasser")
  eq(tile._border, C.border)
  click(w, "Wasser")
  eq(tile._border, C.red)
  eq(w:tooltip()[1], "Wasser verkaufen")
  eq(w:tooltip()[3], UNLEARNED)
end)

test("every service state has its own explanation", function()
  local w = open()
  local function explain(short) w:hover(w:byText(short)); return w:tooltip()[3] end
  eq(explain("Org"), "Automatisch an, weil der Zauber erlernt ist.")
  eq(explain("TB"), "Automatisch aus, weil der Zauber nicht erlernt ist.")
  click(w, "Org")
  eq(explain("Org"), "Von Hand aus. Rechtsklick: zurück auf automatisch.")
  click(w, "Org")
  eq(explain("Org"), "Von Hand an.")
  click(w, "TB")
  eq(explain("TB"), UNLEARNED)
  click(w, "TB")
  eq(explain("TB"), "Von Hand aus. Rechtsklick: zurück auf automatisch.")
end)

test("a request that waited long is not locked, one after an emptied row is", function()
  local w = open()
  local f = w:frame("MageMoneyMakerFrame")
  w:chat("CHAT_MSG_CHANNEL", "lf mage", "Ann")
  w:advance(1)
  local row = w:byText("Ann", f)
  MageMoneyMaker.Requests:Dismiss("Ann")
  w:advance(0.2)
  w:chat("CHAT_MSG_CHANNEL", "lf mage", "Bob")
  ok(w:byText("Bob", f) == row)
  w:click(row.invite)
  eq(#w.invites, 0)
  w:advance(0.5)
  w:click(row.invite)
  eq(w.invites, { "Bob" })
end)

test("a different sender in a long empty row is also locked for a moment", function()
  local w = open()
  local f = w:frame("MageMoneyMakerFrame")
  w:chat("CHAT_MSG_CHANNEL", "lf mage", "Ann")
  MageMoneyMaker.Requests:Dismiss("Ann")
  w:advance(60)
  w:chat("CHAT_MSG_CHANNEL", "lf mage", "Bob")
  w:click(w:byText("Bob", f).invite)
  eq(#w.invites, 0)
end)

test("the same sender back in a long empty row is not locked", function()
  local w = open()
  local f = w:frame("MageMoneyMakerFrame")
  w:chat("CHAT_MSG_CHANNEL", "lf mage", "Ann")
  MageMoneyMaker.Requests:Dismiss("Ann")
  w:advance(60)
  w:chat("CHAT_MSG_CHANNEL", "lf mage", "Ann")
  w:click(w:byText("Ann", f).invite)
  eq(w.invites, { "Ann" })
end)

test("a request row names the destination between name and text", function()
  local w = open()
  local f = w:frame("MageMoneyMakerFrame")
  local C = MageMoneyMaker.Widgets.C
  local ns = MageMoneyMaker
  ns.Requests:Add("Ann", "wtb portal org", ns.Destinations.list[4])
  ns.Requests:Add("Bob", "lf mage")
  local ann, bob = w:byText("Ann", f), w:byText("Bob", f)
  eq(ann.dest:GetText(), ns.Buyers.DestLabel(ns.Destinations.list[4]))
  eq(ann.dest._color, C.accent)
  eq(bob.dest:GetText(), "")
  w:hover(ann.invite)
  eq(w:tooltip(), { "Einladen", "Lädt ein und nennt den Preis für " .. ann.dest:GetText() .. "." })
  w:hover(bob.invite)
  eq(w:tooltip(), { "Einladen", 'Lädt ein. Nach der Stadt wird nur gefragt, wenn "Begrüßung flüstern" an ist.' })
end)

test("the destination leaves with its request", function()
  local w = open()
  local f = w:frame("MageMoneyMakerFrame")
  local ns = MageMoneyMaker
  ns.Requests:Add("Ann", "wtb portal org", ns.Destinations.list[4])
  local row = w:byText("Ann", f)
  ns.Requests:Dismiss("Ann")
  ns.Requests:Add("Bob", "lf mage")
  eq(row.dest:GetText(), "")
end)

test("the requests tab is highlighted while requests wait", function()
  local w = open()
  local f = w:frame("MageMoneyMakerFrame")
  local C = MageMoneyMaker.Widgets.C
  eq(w:byText("Anfragen", f).text._color, C.muted)
  w:chat("CHAT_MSG_CHANNEL", "lf mage", "Ann")
  eq(w:byText("Anfragen 1", f).text._color, C.accent)
  MageMoneyMaker.Requests:Dismiss("Ann")
  eq(w:byText("Anfragen", f).text._color, C.muted)
end)

local function runesLine(w)
  for _, text in ipairs(w:allText()) do
    if text:find("Runen im Gepäck", 1, true) then return text end
  end
end

test("the rune count follows bag changes", function()
  local w = open()
  eq(runesLine(w), "Runen im Gepäck: 0 Portal, 0 Teleport")
  w.state.items[17032], w.state.items[17031] = 3, 1
  w:fire("BAG_UPDATE_DELAYED")
  eq(runesLine(w), "Runen im Gepäck: 3 Portal, 1 Teleport")
end)

test("an unreadable rune count shows a question mark", function()
  local w = open()
  C_Item.GetItemCount = function(id) if id == 17032 then return nil end return w:secret(2) end
  w:fire("BAG_UPDATE_DELAYED")
  eq(runesLine(w), "Runen im Gepäck: ? Portal, ? Teleport")
end)

test("escape restores a field and clears its focus", function()
  local w = open()
  click(w, "Texte")
  local price = w:byText("Portal")
  w:type(price, "3")
  w:blur(price)
  w:focus(price)
  w:type(price, "99")
  eq(w:db().settings.portalPrice, "99")
  price._scripts.OnEscapePressed(price)
  eq(price:GetText(), "3")
  eq(w:db().settings.portalPrice, "3")
  eq(price:HasFocus(), false)
end)

test("enter keeps the typed value", function()
  local w = open()
  click(w, "Texte")
  local price = w:byText("Portal")
  w:focus(price)
  w:type(price, "5")
  price._scripts.OnEnterPressed(price)
  eq(price:HasFocus(), false)
  eq(w:db().settings.portalPrice, "5")
end)

test("hiding the window stops a drag and releases the keyboard", function()
  local w = open()
  click(w, "Texte")
  local window = w:frame("MageMoneyMakerFrame")
  local field = w:byText("Portal")
  w:focus(field)
  local stopped = 0
  window.StopMovingOrSizing = function() stopped = stopped + 1 end
  window:Hide()
  eq(stopped, 1)
  eq(field:HasFocus(), false)
end)

test("the size slider has a taller hit area than its bar", function()
  local w = open()
  local hit = w:byText("Größe")._hit
  ok(hit, "no hit rect set")
  ok(hit[3] < 0 and hit[4] < 0, "insets are not negative on top and bottom")
end)

test("the slider survives a client without hit rect insets", function()
  local w = Wow.boot({ login = false })
  local meta = getmetatable(UIParent)
  local index = meta.__index
  meta.__index = function(self, key)
    if key == "SetHitRectInsets" then return nil end
    return index(self, key)
  end
  local success = pcall(function() w:fire("PLAYER_LOGIN") end)
  meta.__index = index
  ok(success, "login failed without SetHitRectInsets")
end)

test("the window advert button offers release after a portal", function()
  local w = open()
  local f = w:frame("MageMoneyMakerFrame")
  local button = w:byText(AD_BUTTON, f)
  w:cast(11417)
  eq(w:textsOf(button), { "Freigeben" })
  w:click(button)
  eq(MageMoneyMaker.PortalLock:IsLocked(), false)
  eq(w:textsOf(button), { AD_BUTTON })
  eq(#w.sent, 0)
end)

test("the window stays compact with the payment row", function()
  local w = open({ members = { "Bob" } })
  local f = w:frame("MageMoneyMakerFrame")
  ok(w:byText("Unbezahlte kicken", f))
  ok(f:GetHeight() <= 480, "height " .. f:GetHeight())
end)
