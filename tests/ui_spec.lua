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
  eq(tileState(w, "Org"), "Aus · manuell")
  click(w, "Org", "RightButton")
  eq(w:db().settings.dest.ORG, nil)
  eq(tileState(w, "Org"), "An")
end)

test("tile tooltip names the service and its clicks", function()
  local w = open()
  w:hover(w:byText("Org"))
  eq(w:tooltip(), { "Portal: Orgrimmar", "An", "Linksklick: an oder aus.",
    "Rechtsklick: automatisch (aktiv, sobald erlernt)." })
  w:hover(w:byText("Wasser"))
  eq(w:tooltip()[1], "Wasser verkaufen")
end)

test("a click updates the open tooltip", function()
  local w = open()
  w:hover(w:byText("Org"))
  click(w, "Org")
  eq(w:tooltip()[2], "Aus · manuell")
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

test("slider scales and saves", function()
  local w = open()
  local slider = w:byText("Größe")
  slider._scripts.OnValueChanged(slider, 87, true)
  eq(w:db().settings.scale, 85)
  eq(w:frame("MageMoneyMakerFrame"):GetScale(), 0.85)
  ok(w:byText("85 %"))
  eq(slider:GetValue(), 85)
  eq(w:db().settings.pos[1], "TOPLEFT")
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
  eq(w:tooltip(), { "×", "Anfrage verwerfen" })
  eq(row.dismiss.text._color, MageMoneyMaker.Widgets.C.red)
end)

test("paused request page says so", function()
  local w = open()
  local f = w:frame("MageMoneyMakerFrame")
  w:chat("CHAT_MSG_CHANNEL", "lf mage", "Ann")
  w:slash("off")
  ok(w:byText("Pausiert – keine Anfragen", f))
  ok(w:byText("Anfragen", f))
end)
