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
  eq(w:tooltip(), { "×", "Aus der Gruppe entfernen" })
  w:click(row.kick)
  eq(w.kicks, { "Bob" })
end)

test("empty state", function()
  local w = Wow.boot()
  local p = panel(w)
  ok(w:byText("Niemand in der Gruppe", p))
  eq(visible(w, p)["×"], nil)
  eq(w:byText("Alle kicken", p).disabled, true)
  eq(w:byText("Alle kicken", p).reason, "Niemand in der Gruppe")
  eq(w:byText("Gruppe verlassen", p).disabled, true)
  eq(w:byText("Gruppe verlassen", p).reason, "Du bist in keiner Gruppe.")
end)

test("disabled kick explains why", function()
  local w = Wow.boot({ members = { "Bob" } })
  w.state.group.leader = false
  local p = panel(w)
  local kick = w:byText("Bob", p).kick
  eq(kick.disabled, true)
  w:hover(kick)
  eq(w:tooltip(), { "×", "Nur der Gruppenleiter kann Spieler entfernen." })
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

test("kick all needs a second click", function()
  local w = Wow.boot({ members = { "Bob", "Cid" } })
  local p = panel(w)
  local button = w:byText("Alle kicken", p)
  w:click(button)
  eq(w:textsOf(button), { "Wirklich alle?" })
  eq(button.warn, true)
  eq(#w.kicks, 0)
  eq(w.timers, 1)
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
  w:click(w:byText("Verlassen", p))
  eq(w.leaves, 1)
end)
