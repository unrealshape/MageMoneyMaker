local function request(w, msg, sender)
  w:chat("CHAT_MSG_CHANNEL", msg, sender or "Buyer")
end

local function printedContains(w, needle)
  for _, line in ipairs(w.printed) do
    if line:find(needle, 1, true) then return true end
  end
  return false
end

local function cast(w, unit, spellID)
  w:fire("UNIT_SPELLCAST_SUCCEEDED", unit, "x", spellID)
end

test("services are active automatically only when learned", function()
  local w = Wow.boot()
  request(w, "wtb port tb", "First")
  eq(#w.invites, 0)
  request(w, "wtb port org", "Second")
  eq(w.invites, { "Second" })
end)

test("a newly learned spell switches its service on", function()
  local w = Wow.boot()
  w:learn(11420)
  ok(printedContains(w, "Neu gelernt: Donnerfels"), "learned message")
  request(w, "wtb port tb")
  eq(#w.invites, 1)
end)

test("water is active with rank one only", function()
  local w = Wow.boot({ known = { 5504 } })
  request(w, "wtb water")
  eq(#w.invites, 1)
end)

test("legacy client detects learned spells", function()
  local w = Wow.boot({ api = "legacy" })
  request(w, "wtb port tb", "First")
  eq(#w.invites, 0)
  request(w, "wtb port org", "Second")
  eq(w.invites, { "Second" })
end)

test("a cast portal is counted in every period", function()
  local w = Wow.boot()
  cast(w, "player", 11417)
  eq(w:session().portals, 1)
  eq(w:db().stats.days["2026-12-05"].portals, 1)
  eq(w:db().stats.total.portals, 1)
end)

test("other units and other spells are not counted", function()
  local w = Wow.boot()
  cast(w, "target", 11417)
  cast(w, "player", 133)
  eq(w:session().portals, 0)
  eq(w:db().stats.total.portals, 0)
end)

test("a secret spell id is ignored", function()
  local w = Wow.boot()
  cast(w, "player", w:secret(11417))
  eq(w:db().stats.total.portals, 0)
end)

test("a manually disabled service stays off when its spell is learned", function()
  local w = Wow.boot({ db = { settings = { destAuto = true, dest = { TB = false } } } })
  w:learn(11420)
  request(w, "wtb port tb")
  eq(#w.invites, 0)
  eq(w:db().settings.dest.TB, false)
  ok(printedContains(w, "Neu gelernt: Donnerfels"), "learned message")
  ok(printedContains(w, "bleibt aus"), "stays off hint")
end)

test("a spell scan before login does not turn the login scan into a report", function()
  local w = Wow.boot({ login = false, known = {} })
  -- the client can fire SPELLS_CHANGED while the spellbook is still empty
  w:fire("SPELLS_CHANGED")
  w.state.known[11417], w.state.known[11418], w.state.known[10140] = true, true, true
  w:fire("PLAYER_LOGIN")
  ok(not printedContains(w, "Neu gelernt"), "the login scan announced spells that were known already")
  request(w, "wtb port org")
  eq(w.invites, { "Buyer" })

  w:learn(11420)
  w:fire("SPELLS_CHANGED")
  local learned = {}
  for _, line in ipairs(w.printed) do
    local name = line:match("Neu gelernt: (%a+)")
    if name then learned[#learned + 1] = name end
  end
  eq(learned, { "Donnerfels" })
end)

test("a spell change before login is ignored", function()
  local w = Wow.boot({ login = false })
  local changes = 0
  MageMoneyMaker.Events.onChange = function() changes = changes + 1 end
  w:fire("SPELLS_CHANGED")
  eq(changes, 0)
  eq(MageMoneyMaker.Availability.known.ORG, nil)
  eq(w.printed, {})
  w:fire("PLAYER_LOGIN")
  eq(MageMoneyMaker.Availability.known.ORG, true)
  w:fire("SPELLS_CHANGED")
  eq(changes, 1)
end)

test("the login scan sets the baseline even if an earlier scan saw nothing", function()
  local w = Wow.boot({ login = false, known = {} })
  MageMoneyMaker.Availability:Refresh()
  w.state.known[11417] = true
  w:fire("PLAYER_LOGIN")
  ok(not printedContains(w, "Neu gelernt"), "the login scan announced a spell")
  eq(MageMoneyMaker.Availability.known.ORG, true)
end)

test("a failing login start does not leave later spell changes ignored", function()
  local w = Wow.boot({ login = false })
  MageMoneyMaker.Inviter.Start = function() error("start failed") end
  ok(not pcall(w.fire, w, "PLAYER_LOGIN"), "the login start should have failed")
  w:fire("SPELLS_CHANGED")
  eq(MageMoneyMaker.Availability.known.ORG, true)
end)

test("asking for a spell leaves the scan state alone", function()
  local w = Wow.boot()
  local A = MageMoneyMaker.Availability
  eq(A:KnowsSpell(11420), false)
  w.state.known[11420] = true
  eq(A:KnowsSpell(11420), true)
  eq(A.known.TB, false)
  ok(not printedContains(w, "Neu gelernt"), "asking announced a spell")
end)

-- defines one function under its dotted name, e.g. "C_SpellBook.IsSpellKnown"
local function define(name, fn)
  local library, field = name:match("^(.-)%.(.+)$")
  if library then
    _G[library] = _G[library] or {}
    _G[library][field] = fn
  else
    _G[name] = fn
  end
end

test("every listed spell function alone decides the spell state", function()
  local names = MageMoneyMaker.Availability.SPELL_FUNCTIONS
  eq(#names, 3)
  for _, name in ipairs(names) do
    local w = Wow.boot({ known = {}, without = { "C_SpellBook.IsSpellKnown" } })
    define(name, function(id) return id == 11420 end)
    local A = MageMoneyMaker.Availability
    eq({ A:KnowsSpell(11420), A:KnowsSpell(10059) }, { true, false }, name)
  end
end)
