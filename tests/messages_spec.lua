local TAIL = " | Just whisper me, instant invite!"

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
  eq(preview(w), "WTS Portals to Orgrimmar, Undercity - 1g | Water - 20s per stack" .. TAIL)
end)

test("german advert", function()
  local w = Wow.boot()
  w:db().settings.german = true
  eq(preview(w),
    "VK Portale nach Orgrimmar, Unterstadt - 1g | Wasser - 20s pro Stack | Einfach anschreiben, Einladung kommt sofort!")
end)

test("a plain number is read as gold", function()
  has(adWithPortalPrice("2"), "- 2g |")
  has(adWithPortalPrice("1,5"), "- 1.5g |")
  has(adWithPortalPrice(" 3 "), "- 3g |")
  has(adWithPortalPrice("1g 50s"), "- 1g 50s |")
end)

test("an empty portal price is left out and greets with tips", function()
  local ad, w = adWithPortalPrice("")
  eq(ad, "WTS Portals to Orgrimmar, Undercity | Water - 20s per stack" .. TAIL)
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
  has(adWithPortalPrice("5."), "- 5g |")
  has(adWithPortalPrice("5,"), "- 5g |")
  has(adWithPortalPrice("1,50"), "- 1.50g |")
end)
