local TAIL = " // Whisper 'inv' for instant invite!"

local function preview(w)
  w:slash("werbung")
  return (w.printed[#w.printed]:match("Vorschau: (.*)$"))
end

local function whisper(w, msg, sender)
  w:chat("CHAT_MSG_WHISPER", msg, sender or "Buyer")
end

local function adWithPortalPrice(price)
  local w = Wow.boot()
  w:db().settings.portalPrice = price
  return preview(w), w
end

test("default advert", function()
  local w = Wow.boot()
  eq(preview(w), "WTS Portals to Orgrimmar, Undercity - 1g // Water - 20s per stack" .. TAIL)
end)

test("german advert", function()
  local w = Wow.boot()
  w:db().settings.german = true
  eq(preview(w),
    "VK Portale nach Orgrimmar, Unterstadt - 1g // Wasser - 20s pro Stack // Flüstere 'inv' für sofortige Einladung!")
end)

test("a plain number is read as gold", function()
  has(adWithPortalPrice("2"), "- 2g //")
  has(adWithPortalPrice("1,5"), "- 1.5g //")
  has(adWithPortalPrice(" 3 "), "- 3g //")
  has(adWithPortalPrice("1g 50s"), "- 1g 50s //")
end)

test("an empty portal price is left out and greets with tips", function()
  local ad, w = adWithPortalPrice("")
  eq(ad, "WTS Portals to Orgrimmar, Undercity // Water - 20s per stack" .. TAIL)
  whisper(w, "org")
  has(w.sent[1][1], "Portal to Orgrimmar: tips")
end)

test("nothing is advertised without an active service", function()
  local w = Wow.boot({ known = {} })
  eq(preview(w), "–")
  eq(#w.sent, 0)
  eq(#w.blocked, 0)
end)

test("greeting placeholders are filled", function()
  local w = Wow.boot()
  w:db().settings.greetText = "{name};{ziel};{preis};{angebot};{x}"
  whisper(w, "org")
  eq(w.sent[1][1], "Buyer;Orgrimmar;1g;Portal to Orgrimmar: 1g;{x}")
end)

test("german target of a water request", function()
  local w = Wow.boot()
  w:db().settings.german = true
  w:db().settings.greetText = "{ziel}"
  whisper(w, "water")
  eq(w.sent[1][1], "Wasser")
end)

test("an empty greeting sends nothing but still invites", function()
  local w = Wow.boot()
  w:db().settings.greetText = ""
  whisper(w, "org")
  eq(#w.invites, 1)
  eq(#w.sent, 0)
end)

test("a trailing decimal separator is dropped", function()
  has(adWithPortalPrice("5."), "- 5g //")
  has(adWithPortalPrice("5,"), "- 5g //")
  has(adWithPortalPrice("1,50"), "- 1.50g //")
end)

test("a long greeting is clipped to 255 bytes", function()
  local w = Wow.boot()
  w:db().settings.greetText = string.rep("x", 252) .. "{name}"
  whisper(w, "org")
  eq(#w.sent, 1)
  eq(#w.sent[1][1], 255)
end)

test("clipping does not split a multibyte character", function()
  local w = Wow.boot()
  w:db().settings.greetText = string.rep("\195\164", 130)
  whisper(w, "org")
  eq(#w.sent, 1)
  eq(w.sent[1][1], string.rep("\195\164", 127))
end)

test("a long farewell is clipped to 255 bytes", function()
  local w = Wow.boot()
  w:db().settings.byeText = string.rep("x", 300)
  w.state.trade = { name = "Alice", money = 10000 }
  w:fire("TRADE_SHOW")
  w:fire("TRADE_MONEY_CHANGED")
  w:fire("UI_INFO_MESSAGE", 1, ERR_TRADE_COMPLETE)
  eq(#w.sent, 1)
  eq(#w.sent[1][1], 255)
end)

test("a long advert is clipped to 255 bytes", function()
  local w = Wow.boot()
  w:db().settings.portalPrice = string.rep("9", 240) .. "x"
  w:click(w:byText("Werbung posten"))
  eq(#w.sent, 1)
  ok(#w.sent[1][1] <= 255, "advert too long")
end)

test("a failed whisper is reported in debug mode", function()
  local w = Wow.boot()
  w:slash("debug")
  w.state.whisperError = "blocked"
  whisper(w, "org")
  eq(#w.invites, 1)
  has(w.printed[#w.printed], "Flüstern fehlgeschlagen")
end)

local function postNotice(opts, paused)
  local w = Wow.boot(opts)
  if paused then w:slash("off") end
  w.state.hardware = true
  MageMoneyMaker.Messages:PostAd()
  w.state.hardware = false
  return w.printed[#w.printed]
end

test("advert notices use plain punctuation", function()
  eq(postNotice({ known = {} }), "|cff66ccffMoneyMaker|r: Kein Service aktiv: nichts zu posten.")
  eq(postNotice({ channels = {} }), "|cff66ccffMoneyMaker|r: Kein Handelschannel gefunden: stattdessen geschrien.")
  eq(postNotice(nil, true), "|cff66ccffMoneyMaker|r: Pausiert: Werbung wird nicht gepostet.")
end)

local function postAd(channels)
  local w = Wow.boot({ channels = channels })
  w:click(w:byText("Werbung posten"))
  return w
end

test("the advert prefers the city trade channel", function()
  eq(postAd({ Trade = 2, ["Trade - City"] = 5 }).sent[1][4], 5)
  eq(postAd({ Handel = 3, ["Handel - Stadt"] = 4 }).sent[1][4], 4)
  eq(postAd({ Handel = 3 }).sent[1][4], 3)
end)

test("a trade channel id without a name is not used", function()
  local w = postAd({ ["Trade - City"] = { id = 5 }, Trade = { id = 2 } })
  eq(w.sent[1][2], "YELL")
  has(w.printed[#w.printed], "Kein Handelschannel gefunden")
  w = postAd({ ["Trade - City"] = { id = 5 }, Handel = 3 })
  eq({ w.sent[1][2], w.sent[1][4] }, { "CHANNEL", 3 })
end)

test("debug output escapes foreign chat codes", function()
  local w = Wow.boot()
  w:slash("debug")
  w:chat("CHAT_MSG_CHANNEL", "wts |cffff0000red|r port |Hitem:1|h[x]|h", "Seller")
  eq(w.printed[#w.printed], "|cff66ccffMoneyMaker|r: |cffaaaaaa[debug]|r ignoriert (Junk ' wts '): "
    .. "wts ||cffff0000red||r port ||Hitem:1||h[x]||h")
  MageMoneyMaker.Messages.Debug("a|b", 5, nil, "c")
  eq(w.printed[#w.printed], "|cff66ccffMoneyMaker|r: |cffaaaaaa[debug]|r a||b 5 nil c")
end)

test("the advert contains no pipe the chat api would reject", function()
  for _, german in ipairs({ false, true }) do
    local w = Wow.boot()
    w:db().settings.german = german
    local ad = preview(w)
    has(ad, " // ")
    ok(not ad:find("|", 1, true), "pipe in advert: " .. ad)
  end
end)
