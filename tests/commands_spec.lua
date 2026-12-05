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

local function whisperOrg(w)
  w:chat("CHAT_MSG_WHISPER", "org", "Buyer")
end

test("cd rejects anything but a whole number from zero", function()
  local w = Wow.boot()
  for _, input in ipairs({ "cd -5", "cd abc", "cd 1.5", "cd" }) do
    w:slash(input)
    eq(w:db().settings.cooldown, 60, input)
    has(last(w), "/mmm cd 60", input)
  end
end)

test("cd zero allows an invite for every message", function()
  local w = Wow.boot()
  w:slash("cd 0")
  eq(w:db().settings.cooldown, 0)
  whisperOrg(w)
  whisperOrg(w)
  eq(#w.invites, 2)
end)

test("a cooldown longer than the cleanup age is honoured", function()
  local w = Wow.boot()
  w:slash("cd 2000")
  whisperOrg(w)
  w:advance(1000)
  whisperOrg(w)
  eq(#w.invites, 1)
  w:advance(1001)
  whisperOrg(w)
  eq(#w.invites, 2)
end)
