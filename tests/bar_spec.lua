local AD = "WTS Portals to Orgrimmar, Undercity - 1g // Water - 20s per stack // Just whisper me, instant invite!"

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

test("bar is shown at login with its three buttons", function()
  local w = Wow.boot()
  eq(bar(w):IsShown(), true)
  eq(w:db().settings.barShown, true)
  for _, text in ipairs({ "Aktiv", "Werbung", "Fenster" }) do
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
