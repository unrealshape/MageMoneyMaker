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
