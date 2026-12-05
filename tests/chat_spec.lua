local GREETING = "Hi Buyer! Portal to Orgrimmar: 1g. Please open trade once you're in the group."

local function whisper(w, msg, sender)
  w:chat("CHAT_MSG_WHISPER", msg, sender or "Buyer")
end

local function channel(w, msg, sender)
  w:chat("CHAT_MSG_CHANNEL", msg, sender or "Buyer")
end

local function alliance()
  return Wow.boot({ faction = "Alliance", known = { 10059, 11416 } })
end

local function others(count)
  local members = {}
  for i = 1, count do members[i] = "Member" .. i end
  return members
end

local function noInvite(msg, opts)
  local w = Wow.boot(opts)
  channel(w, msg)
  eq(#w.invites, 0)
end

test("whisper with a city invites and greets", function()
  local w = Wow.boot()
  whisper(w, "org")
  eq(w.invites, { "Buyer" })
  eq(w.sent[1], { GREETING, "WHISPER", nil, "Buyer" })
end)

test("channel needs a buy word", function()
  local w = Wow.boot()
  channel(w, "org")
  eq(#w.invites, 0)
  channel(w, "wtb port to org")
  eq(#w.invites, 1)
end)

test("strict whisper needs a buy word", function()
  local w = Wow.boot()
  w:db().settings.whisperLoose = false
  whisper(w, "org")
  eq(#w.invites, 0)
end)

test("seller ads and group searches are ignored", function()
  local w = Wow.boot()
  channel(w, "wts port org", "Seller")
  channel(w, "lfm tank ubrs org", "Leader")
  eq(#w.invites, 0)
end)

test("weak keyword counts alone", function()
  local w = alliance()
  channel(w, "wtb port if")
  eq(#w.invites, 1)
  has(w.sent[1][1], "Ironforge")
end)

test("strong keyword beats weak", function()
  local w = alliance()
  channel(w, "need port sw if possible")
  eq(#w.invites, 1)
  has(w.sent[1][1], "Stormwind")
end)

test("unlearned portal is not served", function()
  noInvite("wtb port tb")
end)

test("manual on overrides unlearned", function()
  local w = Wow.boot()
  w:db().settings.dest.TB = true
  channel(w, "wtb port tb")
  eq(#w.invites, 1)
end)

test("manual off blocks", function()
  local w = Wow.boot()
  w:db().settings.dest.ORG = false
  channel(w, "wtb port org")
  eq(#w.invites, 0)
end)

test("other faction city is unknown", function()
  noInvite("wtb port sw")
end)

test("water request", function()
  local w = Wow.boot()
  channel(w, "wtb water")
  eq(#w.invites, 1)
  eq(w.sent[1][1], "Hi Buyer! Water: 20s per stack. Please open trade once you're in the group.")
end)

test("cooldown per player", function()
  local w = Wow.boot()
  whisper(w, "org")
  w:advance(30)
  whisper(w, "org")
  eq(#w.invites, 1)
  w:advance(31)
  whisper(w, "org")
  eq(#w.invites, 2)
end)

test("own messages are ignored", function()
  local w = Wow.boot()
  whisper(w, "org", "Mage")
  eq(#w.invites, 0)
end)

test("member already in group", function()
  local w = Wow.boot()
  w:join("Buyer")
  whisper(w, "org")
  eq(#w.invites, 0)
end)

test("full party without auto raid", function()
  local w = Wow.boot({ members = others(4) })
  whisper(w, "org")
  eq(#w.invites, 0)
  eq(w.raidConversions, 0)
end)

test("full party with auto raid", function()
  local w = Wow.boot({ members = others(4) })
  w:db().settings.autoRaid = true
  whisper(w, "org")
  eq(w.raidConversions, 1)
  eq(#w.invites, 0)
  eq(MageMoneyMaker.Requests:Count(), 1)
  w:advance(1)
  whisper(w, "org")
  eq(#w.invites, 1)
end)

test("not leader", function()
  local w = Wow.boot({ members = others(1) })
  w.state.group.leader = false
  whisper(w, "org")
  eq(#w.invites, 0)
end)

test("full raid", function()
  local w = Wow.boot({ members = others(39) })
  w.state.group.raid = true
  whisper(w, "org")
  eq(#w.invites, 0)
end)

test("scanner off", function()
  local w = Wow.boot()
  w:slash("off")
  whisper(w, "org")
  eq(#w.invites, 0)
end)

test("source switched off", function()
  local w = Wow.boot()
  w:db().settings.channels.SAY = false
  w:chat("CHAT_MSG_SAY", "wtb port org", "Buyer")
  eq(#w.invites, 0)
end)

test("secret message or sender", function()
  local w = Wow.boot()
  whisper(w, w:secret("org"))
  whisper(w, "org", w:secret("Buyer"))
  eq(#w.invites, 0)
end)

test("missing message or sender", function()
  local w = Wow.boot()
  whisper(w, nil)
  whisper(w, "org", "")
  eq(#w.invites, 0)
end)

test("link payload is not matched", function()
  local w = Wow.boot({ faction = "Alliance", known = { 10059 } })
  channel(w, "lf mage |Hsw:1|h[thing]|h")
  channel(w, "lf mage |Hitem:sw|h[thing]|h")
  eq(#w.invites, 0)
end)

test("other realm keeps the full name", function()
  local w = Wow.boot()
  whisper(w, "org", "Buyer-Other")
  eq(w.invites[1], "Buyer-Other")
  has(w.sent[1][1], "Hi Buyer-Other!")

  w = Wow.boot()
  whisper(w, "org", "Buyer-Home")
  eq(w.invites[1], "Buyer-Home")
  has(w.sent[1][1], "Hi Buyer!")
end)

test("greeting can be switched off", function()
  local w = Wow.boot()
  w:db().settings.whisperPrice = false
  whisper(w, "org")
  eq(#w.invites, 1)
  eq(#w.sent, 0)
end)

test("chat creates no timers", function()
  local w = Wow.boot()
  local before = w.timers
  whisper(w, "org")
  eq(#w.invites, 1)
  eq(w.timers, before)
end)

test("legacy client", function()
  local w = Wow.boot({ api = "legacy" })
  whisper(w, "org")
  eq(w.invites, { "Buyer" })
  eq(w.sent[1], { GREETING, "WHISPER", nil, "Buyer" })
end)

test("debug explains ignored messages", function()
  local w = Wow.boot()
  w:slash("debug")
  whisper(w, "wts port org")
  has(w.printed[#w.printed], "ignoriert (Junk")
end)

test("the first buyer joining plays the join sound", function()
  local w = Wow.boot()
  w:join("Buyer")
  eq(w.sounds, { 8960 })
end)

test("the join sound can be switched off", function()
  local w = Wow.boot()
  w:db().settings.joinSound = false
  w:join("Buyer")
  eq(w.sounds, {})
end)

test("leaving plays no sound", function()
  local w = Wow.boot({ members = others(2) })
  w:leave("Member1")
  eq(w.sounds, {})
end)

test("a roster update before login plays no sound", function()
  local w = Wow.boot({ login = false, members = { "A", "B" } })
  w:fire("GROUP_ROSTER_UPDATE")
  w:fire("PLAYER_LOGIN")
  w:fire("GROUP_ROSTER_UPDATE")
  eq(w.sounds, {})
end)

test("water is served when the requested portal is not", function()
  local w = Wow.boot()
  channel(w, "wtb water and port tb")
  eq(w.invites, { "Buyer" })
  has(w.sent[1][1], "Water: 20s per stack")
end)

test("without active water the unserved portal is explained", function()
  local w = Wow.boot()
  w:db().settings.dest.WATER = false
  w:slash("debug")
  channel(w, "wtb water and port tb")
  eq(#w.invites, 0)
  has(w.printed[#w.printed], "Ziel Donnerfels aus (nicht erlernt)")
end)

local function link(kind, name)
  return "|cffffffff|H" .. kind .. "|h[" .. name .. "]|h|r"
end

test("item and quest link names are not matched", function()
  noInvite("WTB " .. link("item:7080::::", "Essence of Water"))
  noInvite("LF " .. link("item:5996::::", "Elixir of Water Breathing"))
  noInvite("need help " .. link("quest:123:10", "Report to Orgrimmar"))
end)

test("a spell link name is matched", function()
  local w = Wow.boot()
  channel(w, "WTB |Hspell:11417|h[Portal: Orgrimmar]|h")
  eq(w.invites, { "Buyer" })
end)

test("words between two item links still count", function()
  local w = Wow.boot()
  channel(w, "wtb " .. link("item:1::::", "Thing") .. " port org " .. link("item:2::::", "Other"))
  eq(w.invites, { "Buyer" })
end)
