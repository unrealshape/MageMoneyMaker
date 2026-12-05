local function request(w, msg)
  w:chat("CHAT_MSG_CHANNEL", msg, "Buyer")
end

local function last(w)
  return w.printed[#w.printed]
end

test("login prints the status line and registers both slash commands", function()
  local w = Wow.boot()
  has(w.printed[#w.printed], "/mmm")
  w:slash("on")
  eq(w:db().settings.enabled, true)
end)

test("on and off switch the scanner", function()
  local w = Wow.boot()
  w:slash("off")
  eq(w:db().settings.enabled, false)
  has(last(w), "Scanner")
  w:slash("on")
  eq(w:db().settings.enabled, true)
  has(last(w), "Scanner")
end)

test("debug toggles", function()
  local w = Wow.boot()
  w:slash("debug")
  eq(w:db().settings.debug, true)
  w:slash("debug")
  eq(w:db().settings.debug, false)
end)

test("junk adds an ignore word", function()
  local w = Wow.boot()
  w:slash("junk cheap")
  request(w, "wtb cheap port org")
  eq(#w.invites, 0)
  eq(w:db().settings.extraJunk, { "cheap" })
end)

test("kauf adds a buy word", function()
  local w = Wow.boot()
  w:slash("kauf gimme")
  request(w, "gimme org")
  eq(#w.invites, 1)
end)

test("cd sets the cooldown", function()
  local w = Wow.boot()
  w:slash("cd 30")
  eq(w:db().settings.cooldown, 30)
end)

test("an unknown command prints the help line", function()
  local w = Wow.boot()
  w:slash("bogus")
  has(last(w), "/mmm cd <sek>")
end)
