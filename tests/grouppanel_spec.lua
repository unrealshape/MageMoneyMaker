local function panel(w, label)
  local p = MageMoneyMaker.GroupPanel.Create(UIParent, 254, label or "Gruppe verlassen")
  p:Refresh()
  return p
end

-- the booted window and bar carry panels of their own, so lookups stay inside p
local function within(widget, container)
  while widget do
    if widget == container then return true end
    widget = widget._parent
  end
  return false
end

local function visible(w, p)
  local shown = {}
  for _, fs in ipairs(w.fontStrings) do
    local node, on = fs, true
    while node do
      if not node._shown then on = false end
      node = node._parent
    end
    if on and within(fs, p) and fs._text then shown[fs._text] = (shown[fs._text] or 0) + 1 end
  end
  return shown
end

local function names(count)
  local list = {}
  for i = 1, count do list[i] = string.format("P%02d", i) end
  return list
end

test("lists members and kicks one", function()
  local w = Wow.boot({ members = { "Bob", "Cid" } })
  local p = panel(w)
  ok(w:byText("Gruppe (2)", p))
  local row = w:byText("Bob", p)
  eq(row.kick.disabled, false)
  w:hover(row.kick)
  eq(w:tooltip(), { "Bob", "Aus der Gruppe entfernen" })
  w:click(row.kick)
  eq(w.kicks, { "Bob" })
end)

test("kick buttons carry a plain ASCII cross", function()
  local w = Wow.boot({ members = { "Bob", "Cid" } })
  local p = panel(w)
  eq(visible(w, p)["x"], 2)
end)

test("empty state", function()
  local w = Wow.boot()
  local p = panel(w)
  ok(w:byText("Niemand in der Gruppe", p))
  eq(visible(w, p)["x"], nil)
  eq(w:byText("Alle kicken", p).disabled, true)
  eq(w:byText("Alle kicken", p).reason, "Niemand in der Gruppe")
  eq(w:byText("Gruppe verlassen", p).disabled, true)
  eq(w:byText("Gruppe verlassen", p).reason, "Niemand in der Gruppe")
end)

test("disabled kick explains why", function()
  local w = Wow.boot({ members = { "Bob" } })
  w.state.group.leader = false
  local p = panel(w)
  local kick = w:byText("Bob", p).kick
  eq(kick.disabled, true)
  w:hover(kick)
  eq(w:tooltip(), { "Bob", "Nur der Gruppenleiter kann Spieler entfernen." })
  w:click(kick)
  w:click(w:byText("Alle kicken", p))
  eq(#w.kicks, 0)
  eq(w:byText("Gruppe verlassen", p).disabled, false)
end)

test("secret member row", function()
  local w = Wow.boot({ members = { "Bob" } })
  w.state.group.members[2] = w:secret("Zed")
  local p = panel(w)
  local row = w:byText("Unbekannt", p)
  eq(row.kick.disabled, true)
  w:hover(row.kick)
  eq(w:tooltip()[2], "Name nicht lesbar.")
  w:click(row.kick)
  eq(#w.kicks, 0)
end)

test("member without unit data cannot be kicked", function()
  local w = Wow.boot({ members = { "Bob" } })
  local unitName = UnitName
  UnitName = function(unit) if unit ~= "party1" then return unitName(unit) end end
  local p = panel(w)
  local row = w:byText("Unbekannt", p)
  eq(row.kick.disabled, true)
  eq(row.kick.reason, "Name nicht lesbar.")
end)

test("raid of 39 pages by five", function()
  local w = Wow.boot({ members = names(39) })
  w.state.group.raid = true
  local p = panel(w)
  local function rows()
    local count = 0
    for text, n in pairs(visible(w, p)) do
      if text:match("^P%d%d$") then count = count + n end
    end
    return count
  end
  local height = p:GetHeight()
  eq(height, MageMoneyMaker.GroupPanel.HEIGHT)
  eq(rows(), 5)
  ok(w:byText("1/8", p))
  eq(w:byText("<", p).disabled, true)
  w:click(w:byText(">", p))
  ok(w:byText("2/8", p))
  ok(visible(w, p)["P06"])
  w:click(w:byText("<", p))
  ok(w:byText("1/8", p))
  for _ = 1, 7 do w:click(w:byText(">", p)) end
  eq(rows(), 4)
  eq(w:byText(">", p).disabled, true)
  w.state.group.members = names(3)
  p:Refresh()
  eq(p.page, 1)
  eq(rows(), 3)
  eq(visible(w, p)[">"], nil)
  eq(p:GetHeight(), height)
end)

test("page buttons say what they do instead of repeating their glyph", function()
  local w = Wow.boot({ members = names(12) })
  w.state.group.raid = true
  local p = panel(w)
  w:hover(w:byText(">", p))
  eq(w:tooltip(), { "Nächste Seite" })
  w:click(w:byText(">", p))
  w:hover(w:byText("<", p))
  eq(w:tooltip(), { "Vorherige Seite" })
  -- a button that cannot be used right now keeps its name
  w:click(w:byText("<", p))
  eq(w:byText("<", p).disabled, true)
  w:hover(w:byText("<", p))
  eq(w:tooltip(), { "Vorherige Seite" })
end)

test("kick all needs a second click", function()
  local w = Wow.boot({ members = { "Bob", "Cid" } })
  local p = panel(w)
  local button = w:byText("Alle kicken", p)
  w:click(button)
  eq(w:textsOf(button), { "Wirklich alle?" })
  eq(button.warn, true)
  eq(#w.kicks, 0)
  eq(w.timers, 1)
  w:advance(0.5)
  w:click(button)
  eq(w.kicks, { "Bob", "Cid" })
  eq(w:textsOf(button), { "Alle kicken" })
end)

test("arming kick all refreshes the other views", function()
  local w = Wow.boot({ members = { "Bob" } })
  local p = panel(w)
  local refreshed = 0
  MageMoneyMaker.Widgets.onChange = function() refreshed = refreshed + 1 end
  w:click(w:byText("Alle kicken", p))
  eq(refreshed, 1)
end)

test("leave button", function()
  local w = Wow.boot({ members = { "Bob" } })
  local p = panel(w, "Verlassen")
  local button = w:byText("Verlassen", p)
  w:click(button)
  eq(w:textsOf(button), { "Wirklich verlassen?" })
  eq(button.warn, true)
  eq(w.leaves, 0)
  eq(w.timers, 1)
  w:advance(0.5)
  w:click(button)
  eq(w.leaves, 1)
  eq(w:textsOf(button), { "Verlassen" })
end)

test("an expired leave confirmation resets the button", function()
  local w = Wow.boot({ members = { "Bob" } })
  local p = panel(w)
  local button = w:byText("Gruppe verlassen", p)
  w:click(button)
  w:advance(3.5)
  p:Refresh()
  eq(w:textsOf(button), { "Gruppe verlassen" })
  eq(button.warn, false)
  w:click(button)
  eq(w.leaves, 0)
end)

test("a row that changed its player ignores the kick for a moment", function()
  local w = Wow.boot({ members = { "Bob", "Cid" } })
  local p = panel(w)
  local kick = w:byText("Bob", p).kick
  w:leave("Bob")
  p:Refresh()
  w:click(kick)
  eq(#w.kicks, 0)
  w:advance(0.3)
  p:Refresh()
  w:click(kick)
  eq(#w.kicks, 0)
  w:advance(0.3)
  w:click(kick)
  eq(w.kicks, { "Cid" })
end)

test("an open kick tooltip follows the row", function()
  local w = Wow.boot({ members = { "Bob", "Cid-Other" } })
  local p = panel(w)
  w:hover(w:byText("Bob", p).kick)
  w:leave("Bob")
  p:Refresh()
  eq(w:tooltip(), { "Cid Other", "Aus der Gruppe entfernen" })
  w:leave("Cid-Other")
  p:Refresh()
  eq(GameTooltip:IsShown(), false)
end)

test("the kick cross stays red after hover", function()
  local w = Wow.boot({ members = { "Bob" } })
  local p = panel(w)
  local kick = w:byText("Bob", p).kick
  local red = MageMoneyMaker.Widgets.C.red
  eq(kick.text._color, red)
  w:hover(kick)
  kick._scripts.OnLeave(kick)
  eq(kick.text._color, red)
end)

test("rows show the remembered destination", function()
  local w = Wow.boot()
  w:chat("CHAT_MSG_WHISPER", "inv", "Bob")
  w:chat("CHAT_MSG_WHISPER", "org", "Cid")
  w:join("Bob"); w:join("Cid"); w:join("Dan")
  local p = panel(w)
  local C = MageMoneyMaker.Widgets.C
  eq(w:byText("Bob", p).dest:GetText(), "?")
  eq(w:byText("Bob", p).dest._color, C.muted)
  eq(w:byText("Cid", p).dest:GetText(), "Orgrimmar")
  eq(w:byText("Cid", p).dest._color, C.accent)
  eq(w:byText("Dan", p).dest:GetText(), "")
end)

test("the destination leaves with its row", function()
  local w = Wow.boot()
  w:chat("CHAT_MSG_WHISPER", "org", "Bob")
  w:join("Bob")
  local p = panel(w)
  local row = w:byText("Bob", p)
  w:leave("Bob")
  p:Refresh()
  eq(row.dest:GetText(), "")
end)

test("a double click on kick all only arms it", function()
  local w = Wow.boot({ members = { "Bob", "Cid" } })
  local p = panel(w)
  local button = w:byText("Alle kicken", p)
  w:click(button)
  w:click(button)
  eq(#w.kicks, 0)
  eq(w:textsOf(button), { "Wirklich alle?" })
  w:advance(0.4)
  w:click(button)
  eq(#w.kicks, 0)
  w:advance(0.1)
  w:click(button)
  eq(w.kicks, { "Bob", "Cid" })
end)

test("a double click on leave only arms it", function()
  local w = Wow.boot({ members = { "Bob" } })
  local p = panel(w)
  local button = w:byText("Gruppe verlassen", p)
  w:click(button)
  w:click(button)
  eq(w.leaves, 0)
  w:advance(0.5)
  w:click(button)
  eq(w.leaves, 1)
end)

test("an armed kick all that expired can be armed and confirmed again", function()
  local w = Wow.boot({ members = { "Bob" } })
  local p = panel(w)
  local button = w:byText("Alle kicken", p)
  w:click(button)
  w:advance(3.5)
  w:click(button)
  w:click(button)
  eq(#w.kicks, 0)
  w:advance(0.5)
  w:click(button)
  eq(w.kicks, { "Bob" })
end)

test("the leave button asks the service whether leaving works", function()
  local w = Wow.boot({ members = { "Bob" }, without = { "C_PartyInfo.LeaveParty" } })
  local p = panel(w)
  local button = w:byText("Gruppe verlassen", p)
  eq(button.disabled, true)
  w:hover(button)
  eq(w:tooltip(), { "Gruppe verlassen", "Verlassen ist in diesem Client nicht verfügbar." })
end)
