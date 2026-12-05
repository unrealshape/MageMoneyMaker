local AD = "WTS Portals to Orgrimmar, Undercity - 1g // Water - 20s per stack // Just whisper me, instant invite!"
local AD_BUTTON = "Werbung im Handel posten"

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
  local texts = w:textsOf(w:frame("MageMoneyMakerFrame"))
  for i, text in ipairs(texts) do
    if text == "NETTOGEWINN" then return texts[i + 1] end
  end
  error("no net profit label")
end

local function shownTexts(w)
  local shown = {}
  for _, text in ipairs(w:allText()) do shown[text] = true end
  return shown
end

local function tileState(w, name)
  return w:textsOf(w:byText(name))[2]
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
  local shown = shownTexts(open())
  for _, name in ipairs({ "Orgrimmar", "Unterstadt", "Donnerfels", "Wasser" }) do
    ok(shown[name], "missing tile " .. name)
  end
  ok(not shown["Sturmwind"], "tile of the other faction")
end)

test("tile states", function()
  local w = open()
  eq(tileState(w, "Orgrimmar"), "An")
  eq(tileState(w, "Donnerfels"), "Nicht erlernt")
  click(w, "Orgrimmar")
  eq(w:db().settings.dest.ORG, false)
  eq(tileState(w, "Orgrimmar"), "Aus · manuell")
  click(w, "Orgrimmar", "RightButton")
  eq(w:db().settings.dest.ORG, nil)
  eq(tileState(w, "Orgrimmar"), "An")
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
  local income = w:byText("Einnahmen")
  eq(w:textsOf(income)[2], "0g 0s 0c")
  paidTrade(w, 10000)
  eq(w:textsOf(income)[2], "1g 0s 0c")
end)

test("legacy client builds the window", function()
  local w = open({ api = "legacy" })
  eq(w:frame("MageMoneyMakerFrame"):IsShown(), true)
  local meta = false
  for _, text in ipairs(w:allText()) do
    if text:find("Runen gekauft", 1, true) then meta = true end
  end
  ok(meta, "missing meta line")
end)
