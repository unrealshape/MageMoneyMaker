local AD = "WTS Portals to Orgrimmar, Undercity - 1g // Water - 20s per stack // Whisper 'inv' for instant invite!"

local function bar(w)
  return w:frame("MageMoneyMakerBar")
end

local function window(w)
  return w:frame("MageMoneyMakerFrame")
end

local function barStatus(w, text)
  return w:byText(text, bar(w))
end

local function windowStatus(w, text)
  return w:byText(text, window(w))
end

local function anchor(frame)
  local point, _, relativePoint, x, y = frame:GetPoint()
  return { point, relativePoint, x, y }
end

test("bar is shown at login with its five buttons", function()
  local w = Wow.boot()
  eq(bar(w):IsShown(), true)
  eq(w:db().settings.barShown, true)
  for _, text in ipairs({ "Aktiv", "Werbung", "Gruppe 0", "Anfragen 0", "Fenster" }) do
    ok(w:byText(text, bar(w)), "missing button " .. text)
  end
  eq(window(w):IsShown(), false)
end)

test("bar starts near the top edge, clear of the centred window", function()
  local w = Wow.boot()
  eq(anchor(bar(w)), { "TOP", "TOP", 0, -20 })
end)

test("bar draws above the window", function()
  local w = Wow.boot()
  eq(window(w):GetFrameStrata(), "MEDIUM")
  eq(bar(w):GetFrameStrata(), "HIGH")
end)

test("bar does not close with escape", function()
  local w = Wow.boot()
  ok(bar(w), "no bar")
  for _, name in ipairs(UISpecialFrames) do
    ok(name ~= "MageMoneyMakerBar", "bar is closable with escape")
  end
end)

test("bar status button toggles the scanner", function()
  local w = Wow.boot()
  local button = barStatus(w, "Aktiv")
  w:click(button)
  eq(w:db().settings.enabled, false)
  eq(w:textsOf(button), { "Pausiert" })
  w:chat("CHAT_MSG_WHISPER", "org", "Buyer")
  eq(#w.invites, 0)
  w:click(button)
  eq(w:db().settings.enabled, true)
  eq(w:textsOf(button), { "Aktiv" })
end)

test("bar starts as paused when the scanner is saved as off", function()
  local w = Wow.boot({ db = { settings = { enabled = false, destAuto = true } } })
  ok(barStatus(w, "Pausiert"))
end)

test("status stays in sync between bar and window", function()
  local w = Wow.boot()
  w:slash("")
  local inBar, inWindow = barStatus(w, "Aktiv"), windowStatus(w, "Aktiv")
  w:click(inBar)
  eq(w:textsOf(inWindow), { "Pausiert" })
  w:click(inWindow)
  eq(w:textsOf(inBar), { "Aktiv" })
end)

test("status stays in sync with the on and off commands", function()
  local w = Wow.boot()
  w:slash("")
  local inBar, inWindow = barStatus(w, "Aktiv"), windowStatus(w, "Aktiv")
  w:slash("off")
  eq(w:textsOf(inBar), { "Pausiert" })
  eq(w:textsOf(inWindow), { "Pausiert" })
  w:slash("on")
  eq(w:textsOf(inBar), { "Aktiv" })
  eq(w:textsOf(inWindow), { "Aktiv" })
end)

test("a window opened later shows the status set on the bar", function()
  local w = Wow.boot()
  w:click(barStatus(w, "Aktiv"))
  w:slash("")
  ok(windowStatus(w, "Pausiert"))
end)

test("bar ad button posts in trade", function()
  local w = Wow.boot()
  w:click(w:byText("Werbung", bar(w)))
  eq(w.sent[1], { AD, "CHANNEL", nil, 2 })
  eq(#w.blocked, 0)
end)

test("bar ad button previews the ad", function()
  local w = Wow.boot()
  local button = w:byText("Werbung", bar(w))
  w:hover(button)
  eq(w:tooltip(), { "Vorschau", AD })
end)

test("bar window button opens and closes the window", function()
  local w = Wow.boot()
  local button = w:byText("Fenster", bar(w))
  w:click(button)
  eq(window(w):IsShown(), true)
  w:click(button)
  eq(window(w):IsShown(), false)
end)

test("bar position is saved and restored", function()
  local w = Wow.boot()
  local frame = bar(w)
  frame._scripts.OnDragStart(frame)
  -- the client moves the anchor while dragging
  frame:SetPoint("TOP", UIParent, "TOPLEFT", 300, -80)
  frame._scripts.OnDragStop(frame)
  eq(w:db().settings.barPos, { "TOP", "TOPLEFT", 300, -80 })
  eq(w:db().settings.pos, nil)

  local again = Wow.boot({ db = w:db() })
  eq(anchor(bar(again)), { "TOP", "TOPLEFT", 300, -80 })
end)

test("a broken saved bar position is dropped", function()
  for _, broken in ipairs({ "bad", {}, { "TOP", "TOP", "1", 2 }, { "TOP", 5, 1, 2 } }) do
    local w = Wow.boot({ db = { settings = { destAuto = true, barPos = broken } } })
    eq(w:db().settings.barPos, nil)
    eq(anchor(bar(w)), { "TOP", "TOP", 0, -20 })
  end
end)

test("a mistyped barShown falls back to shown", function()
  local w = Wow.boot({ db = { settings = { destAuto = true, barShown = "no" } } })
  eq(w:db().settings.barShown, true)
  eq(bar(w):IsShown(), true)
end)

test("a hidden bar stays hidden after login", function()
  local w = Wow.boot({ db = { settings = { destAuto = true, barShown = false } } })
  eq(bar(w):IsShown(), false)
end)

test("window chip hides and shows the bar", function()
  local w = Wow.boot()
  w:slash("")
  local chip = w:byText("Mini-Leiste", window(w))
  w:click(chip)
  eq(w:db().settings.barShown, false)
  eq(bar(w):IsShown(), false)
  w:click(chip)
  eq(w:db().settings.barShown, true)
  eq(bar(w):IsShown(), true)
end)

test("leiste command hides and shows the bar", function()
  local w = Wow.boot()
  w:slash("leiste")
  eq(w:db().settings.barShown, false)
  eq(bar(w):IsShown(), false)
  has(w.printed[#w.printed], "ausgeblendet")
  w:slash("leiste")
  eq(w:db().settings.barShown, true)
  eq(bar(w):IsShown(), true)
  has(w.printed[#w.printed], "eingeblendet")
end)

test("a bar shown again carries the current status", function()
  local w = Wow.boot()
  w:slash("leiste")
  w:slash("off")
  w:slash("leiste")
  ok(barStatus(w, "Pausiert"))
end)

test("help line names the leiste command", function()
  local w = Wow.boot()
  w:slash("bogus")
  has(w.printed[#w.printed], "/mmm leiste")
end)

test("bar group button counts others and opens the list", function()
  local w = Wow.boot()
  local button = w:byText("Gruppe 0", bar(w))
  w:join("Bob")
  eq(w:textsOf(button), { "Gruppe 1" })
  local shown = function(t) for _, x in ipairs(w:allText()) do if x == t then return true end end end
  ok(not shown("Bob"))
  w:click(button)
  ok(shown("Bob")); ok(shown("Verlassen"))
  local leave = w:byText("Verlassen", bar(w))
  w:click(leave)
  w:advance(0.5)
  w:click(leave)
  eq(w.leaves, 1)
  w:click(button)
  ok(not shown("Bob"))
end)

test("bar group list follows the roster while open", function()
  local w = Wow.boot()
  w:click(w:byText("Gruppe 0", bar(w)))
  ok(w:byText("Niemand in der Gruppe", bar(w)))
  w:join("Bob")
  ok(w:byText("Bob", bar(w)))
  w:hover(w:byText("Gruppe 1", bar(w)))
  eq(w:tooltip(), { "Gruppe", "Klick: Gruppenliste öffnen oder schließen." })
end)

test("an armed kick all shows in window and bar", function()
  local w = Wow.boot({ members = { "Bob" } })
  w:slash("")
  w:click(w:byText("Gruppe 1", bar(w)))
  w:click(w:byText("Alle kicken", bar(w)))
  local armed = w:byText("Wirklich alle?", window(w))
  w:advance(0.5)
  w:click(armed)
  eq(w.kicks, { "Bob" })
end)

test("an armed leave shows in window and bar", function()
  local w = Wow.boot({ members = { "Bob" } })
  w:slash("")
  w:click(w:byText("Gruppe 1", bar(w)))
  w:click(w:byText("Verlassen", bar(w)))
  eq(w.leaves, 0)
  w:advance(0.5)
  w:click(w:byText("Wirklich verlassen?", window(w)))
  eq(w.leaves, 1)
end)

local function dropdown(w)
  return w:byText("Niemand in der Gruppe", bar(w))._parent._parent
end

local function dropAnchor(w)
  local point, relativeTo, relativePoint, x, y = dropdown(w):GetPoint()
  ok(relativeTo == bar(w), "dropdown not anchored to the bar")
  return { point, relativePoint, x, y }
end

test("group list opens downward in the upper half", function()
  local w = Wow.boot()
  w:click(w:byText("Gruppe 0", bar(w)))
  eq(dropAnchor(w), { "TOPLEFT", "BOTTOMLEFT", 0, -2 })
end)

test("group list opens upward in the lower half", function()
  local w = Wow.boot()
  bar(w)._top = 100
  local button = w:byText("Gruppe 0", bar(w))
  w:click(button)
  eq(dropAnchor(w), { "BOTTOMLEFT", "TOPLEFT", 0, 2 })
  w:click(button)
  bar(w)._top = 600
  w:click(button)
  eq(dropAnchor(w), { "TOPLEFT", "BOTTOMLEFT", 0, -2 })
end)

test("an open group list flips when the bar is moved", function()
  local w = Wow.boot()
  w:click(w:byText("Gruppe 0", bar(w)))
  bar(w)._top = 100
  bar(w)._scripts.OnDragStop(bar(w))
  eq(dropAnchor(w), { "BOTTOMLEFT", "TOPLEFT", 0, 2 })
end)

test("paused advert buttons are disabled and explain why", function()
  local w = Wow.boot()
  w:slash(""); w:slash("off")
  for _, b in ipairs({ w:byText("Werbung", bar(w)), w:byText("Werbung posten", window(w)) }) do
    eq(b.paused, true)
    eq(b.text._color, MageMoneyMaker.Widgets.C.muted)
    w:hover(b)
    eq(w:tooltip(), { "Werbung", "Pausiert: ein Klick auf den Status schaltet wieder ein." })
    w:click(b)
  end
  eq(#w.sent, 0); eq(#w.blocked, 0)
  w:slash("on")
  eq(w:byText("Werbung", bar(w)).paused, false)
  w:hover(w:byText("Werbung", bar(w)))
  eq(w:tooltip(), { "Vorschau", AD })
end)

test("bar requests dropdown invites", function()
  local w = Wow.boot()
  local button = w:byText("Anfragen 0", bar(w))
  w:chat("CHAT_MSG_CHANNEL", "lf mage", "Ann")
  eq(w:textsOf(button), { "Anfragen 1" })
  w:click(button)
  w:click(w:byText("Ann", bar(w)).invite)
  eq(w.invites, { "Ann" })
  eq(w:textsOf(button), { "Anfragen 0" })
  w:hover(button)
  eq(w:tooltip(), { "Anfragen", "Klick: Anfragen öffnen oder schließen." })
end)

test("only one bar dropdown is open", function()
  local w = Wow.boot()
  local shown = function(t) for _, x in ipairs(w:allText()) do if x == t then return true end end end
  w:click(w:byText("Gruppe 0", bar(w)))
  w:click(w:byText("Anfragen 0", bar(w)))
  ok(shown("Keine Anfragen")); ok(not shown("Niemand in der Gruppe"))
  w:click(w:byText("Gruppe 0", bar(w)))
  ok(shown("Niemand in der Gruppe")); ok(not shown("Keine Anfragen"))
end)

test("request list opens upward in the lower half", function()
  local w = Wow.boot()
  bar(w)._top = 100
  w:click(w:byText("Anfragen 0", bar(w)))
  local point, relativeTo, relativePoint, x, y = w:byText("Keine Anfragen", bar(w))._parent._parent:GetPoint()
  ok(relativeTo == bar(w))
  eq({ point, relativePoint, x, y }, { "BOTTOMLEFT", "TOPLEFT", 0, 2 })
end)

test("an open request list flips when the bar is moved", function()
  local w = Wow.boot()
  w:click(w:byText("Anfragen 0", bar(w)))
  bar(w)._top = 100
  bar(w)._scripts.OnDragStop(bar(w))
  local drop = w:byText("Keine Anfragen", bar(w))._parent._parent
  eq({ (drop:GetPoint()) }, { "BOTTOMLEFT" })
end)

test("bar request list follows new requests while open", function()
  local w = Wow.boot()
  w:click(w:byText("Anfragen 0", bar(w)))
  w:chat("CHAT_MSG_CHANNEL", "lf mage", "Ann")
  ok(w:byText("Ann", bar(w)))
end)

test("confirming kick all in one view disarms the other", function()
  local w = Wow.boot({ members = { "Bob", "Cid" } })
  w:slash("")
  w:click(w:byText("Gruppe 2", bar(w)))
  w:click(w:byText("Alle kicken", window(w)))
  ok(w:byText("Wirklich alle?", bar(w)))
  w:advance(0.5)
  w:click(w:byText("Wirklich alle?", window(w)))
  eq(w.kicks, { "Bob", "Cid" })
  ok(w:byText("Alle kicken", bar(w)))
end)

test("a leave armed in the bar shows in the window and disarms there together", function()
  local w = Wow.boot({ members = { "Bob" } })
  w:slash("")
  w:click(w:byText("Gruppe 1", bar(w)))
  w:click(w:byText("Verlassen", bar(w)))
  ok(w:byText("Wirklich verlassen?", window(w)))
  w:advance(0.5)
  w:click(w:byText("Wirklich verlassen?", bar(w)))
  eq(w.leaves, 1)
  ok(w:byText("Gruppe verlassen", window(w)))
end)

test("an expired confirmation disarms both views", function()
  local w = Wow.boot({ members = { "Bob" } })
  w:slash("")
  w:click(w:byText("Gruppe 1", bar(w)))
  w:click(w:byText("Alle kicken", bar(w)))
  w:advance(3.5)
  MageMoneyMaker.Widgets.onChange()
  ok(w:byText("Alle kicken", bar(w)))
  ok(w:byText("Alle kicken", window(w)))
end)

test("the request button is highlighted while requests wait", function()
  local w = Wow.boot()
  local C = MageMoneyMaker.Widgets.C
  local button = w:byText("Anfragen 0", bar(w))
  eq(button._border, C.border)
  w:chat("CHAT_MSG_CHANNEL", "lf mage", "Ann")
  eq(button._border, C.accent)
  eq(button.text._color, C.accent)
  w:hover(button)
  button._scripts.OnLeave(button)
  eq(button._border, C.accent)
  MageMoneyMaker.Requests:Dismiss("Ann")
  eq(button._border, C.border)
  eq(button.text._color, C.text)
end)

test("hiding the bar stops a drag and releases the keyboard", function()
  local w = Wow.boot()
  w:slash("")
  w:click(w:byText("Texte", window(w)))
  local field = w:byText("Portal")
  w:focus(field)
  local stopped = 0
  bar(w).StopMovingOrSizing = function() stopped = stopped + 1 end
  bar(w):Hide()
  eq(stopped, 1)
  eq(field:HasFocus(), false)
end)

test("the slash command before login does nothing and raises nothing", function()
  local w = Wow.boot({ login = false })
  w:slash("")
  eq(w.named.MageMoneyMakerFrame, nil)
end)

local NOT_MAGE = "Auf diesem Charakter bleibt der Scanner aus."

local function pills(w)
  return { barStatus(w, "Kein Magier"), windowStatus(w, "Kein Magier") }
end

test("on another class both pills say so in the muted style after login", function()
  local w = Wow.boot({ class = "WARRIOR" })
  w:slash("")
  -- the parentheses drop the assert message that frame() returns as a second value
  for _, view in ipairs({ (bar(w)), (window(w)) }) do
    local pill = w:byText("Kein Magier", view)
    ok(pill, "no pill")
    eq(w:textsOf(pill), { "Kein Magier" })
    eq(pill._border, MageMoneyMaker.Widgets.C.border)
    w:hover(pill)
    eq(w:tooltip(), { "Scanner", NOT_MAGE })
  end
end)

test("on another class a click on the pill keeps the saved setting", function()
  for _, enabled in ipairs({ true, false }) do
    local w = Wow.boot({ class = "WARRIOR", db = { settings = { enabled = enabled, destAuto = true } } })
    w:slash("")
    for _, pill in ipairs(pills(w)) do
      w:click(pill)
      eq(w:db().settings.enabled, enabled)
      eq(w:textsOf(pill), { "Kein Magier" })
    end
  end
end)

test("on another class the advert buttons are disabled, explain why and post nothing", function()
  local w = Wow.boot({ class = "WARRIOR" })
  w:slash("")
  w:slash("on")
  for _, b in ipairs({ w:byText("Werbung", bar(w)), w:byText("Werbung posten", window(w)) }) do
    eq(b.paused, true)
    eq(b.text._color, MageMoneyMaker.Widgets.C.muted)
    w:hover(b)
    eq(w:tooltip(), { "Werbung", NOT_MAGE })
    w:click(b)
  end
  eq(#w.sent, 0); eq(#w.blocked, 0)
end)

-- the longer label needs a wider window pill and a tighter dot on both
test("on another class the longer label gets room, a mage keeps the old layout", function()
  local function layout(opts)
    local w = Wow.boot(opts)
    w:slash("")
    local text = opts.class == "WARRIOR" and "Kein Magier" or "Aktiv"
    local inBar, inWindow = barStatus(w, text), windowStatus(w, text)
    return { inBar:GetWidth(), (select(4, inBar.dot:GetPoint())),
      inWindow:GetWidth(), (select(4, inWindow.dot:GetPoint())) }
  end
  eq(layout({ class = "MAGE" }), { 84, 10, 66, 5 })
  eq(layout({ class = "WARRIOR" }), { 84, 5, 84, 5 })
end)

test("the group dropdown fits the taller group list", function()
  local w = Wow.boot()
  w:click(w:byText("Gruppe 0", bar(w)))
  eq(dropdown(w):GetHeight(), MageMoneyMaker.GroupPanel.HEIGHT + 16)
end)

test("the advert button offers release while the portal is near", function()
  local w = Wow.boot()
  w:cast(11417)
  local button = w:byText("Freigeben", bar(w))
  eq(button.locked, true)
  eq(button.text._color, MageMoneyMaker.Widgets.C.red)
  w:click(button)
  eq(MageMoneyMaker.PortalLock:IsLocked(), false)
  eq(w:textsOf(button), { "Werbung" })
  eq(#w.sent, 0)
end)

test("release works while the scanner is paused", function()
  local w = Wow.boot()
  w:slash("off")
  w:cast(11417)
  local button = w:byText("Freigeben", bar(w))
  eq(button.paused, false)
  w:click(button)
  eq(MageMoneyMaker.PortalLock:IsLocked(), false)
  eq(w:textsOf(button), { "Werbung" })
  eq(button.paused, true)
  eq(#w.sent, 0)
end)

test("a double click after release does not post", function()
  local w = Wow.boot()
  w:cast(11417)
  local button = w:byText("Freigeben", bar(w))
  w:click(button)
  w:click(w:byText("Werbung", bar(w)))
  eq(#w.sent, 0)
  w:advance(1)
  w:click(w:byText("Werbung", bar(w)))
  eq(w.sent[1], { AD, "CHANNEL", nil, 2 })
end)

test("the lock tooltip names the distance", function()
  local w = Wow.boot()
  w:cast(11417)
  w:moveTo(12, 0)
  w:hover(w:byText("Freigeben", bar(w)))
  eq(w:tooltip(), {
    "Freigeben",
    "Portal in der Nähe (12 yd): Werbung und automatische Einladungen gesperrt.",
    "Klick: Sperre aufheben.",
  })
end)

test("the lock tooltip without a position", function()
  local w = Wow.boot({ position = "none" })
  w:cast(11417)
  w:hover(w:byText("Freigeben", bar(w)))
  eq(w:tooltip(), {
    "Freigeben",
    "Portal gewirkt: Werbung und automatische Einladungen gesperrt.",
    "Klick: Sperre aufheben.",
  })
end)

test("the button returns after walking away", function()
  local w = Wow.boot()
  w:cast(11417)
  ok(w:byText("Freigeben", bar(w)))
  w:moveTo(50, 0)
  w:advance(5)
  ok(w:byText("Werbung", bar(w)))
  eq(#w.sent, 0)
end)

test("a click on a stale release label posts the advert", function()
  local w = Wow.boot({ position = "none" })
  w:cast(11417)
  local button = w:byText("Freigeben", bar(w))
  -- the lock runs out between two ticker runs, the label still offers release
  w.state.time = w.state.time + 60
  w:click(button)
  eq(w.sent[1], { AD, "CHANNEL", nil, 2 })
  eq(w:textsOf(button), { "Werbung" })
end)

test("a click on a stale release label does not post while paused", function()
  local w = Wow.boot({ position = "none" })
  w:slash("off")
  w:cast(11417)
  local button = w:byText("Freigeben", bar(w))
  w.state.time = w.state.time + 60
  w:click(button)
  eq(#w.sent, 0)
  eq(w:textsOf(button), { "Werbung" })
  eq(button.paused, true)
end)
