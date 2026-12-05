local COUNTERS = { "income", "spent", "trades", "portals", "runesBought" }

local function copy(value)
  if type(value) ~= "table" then return value end
  local result = {}
  for k, v in pairs(value) do result[k] = copy(v) end
  return result
end

local function trade(w, money)
  w.state.trade = { name = "Alice", money = money }
  w:fire("TRADE_SHOW")
  w:fire("TRADE_MONEY_CHANGED")
  w:fire("UI_INFO_MESSAGE", 1, ERR_TRADE_COMPLETE)
end

test("fresh data starts at zero", function()
  local w = Wow.boot()
  for _, field in ipairs(COUNTERS) do
    eq(w:db().stats.total[field], 0, field)
  end
  eq(w:db().settings.destAuto, true)
end)

test("data from before the automatic selection drops the old choices", function()
  local w = Wow.boot({ db = { settings = { dest = { ORG = true, TB = true } } } })
  eq(w:db().settings.dest, {})
  eq(w:db().settings.destAuto, true)
end)

test("stored values survive login unchanged", function()
  local saved = {
    settings = {
      enabled = false, destAuto = true, dest = { ORG = false, TB = true },
      channels = { CHANNEL = false, SAY = false, YELL = true, WHISPER = true },
      whisperLoose = false, cooldown = 45, autoRaid = true, joinSound = false,
      portalPrice = "3", waterPrice = "1g", whisperPrice = false, sendBye = false,
      greetText = "Yo {name}", byeText = "Bye", german = true,
      extraJunk = { "cheap" }, extraIntent = { "gimme" }, debug = true,
      pos = { "TOP", "TOP", 10, -20 },
      barShown = false, barPos = { "TOP", "TOP", 5, -90 }, scale = 115,
    },
    stats = {
      total = { income = 5, spent = 4, trades = 3, portals = 2, runesBought = 1 },
      days = { ["2026-12-01"] = { income = 5, spent = 4, trades = 3, portals = 2, runesBought = 1 } },
    },
  }
  local expected = copy(saved)
  local w = Wow.boot({ db = saved })
  eq(w:db(), expected)
end)

test("a new day gets its own entry", function()
  local w = Wow.boot()
  trade(w, 10000)
  w.state.date = "2026-12-06"
  trade(w, 20000)
  local days = w:db().stats.days
  eq(days["2026-12-05"].income, 10000)
  eq(days["2026-12-06"].income, 20000)
  eq(w:db().stats.total.income, 30000)
end)

test("reset clears only the session", function()
  local w = Wow.boot()
  trade(w, 10000)
  w:slash("reset")
  eq(w:session().income, 0)
  eq(w:session().trades, 0)
  eq(w:db().stats.days["2026-12-05"].income, 10000)
  eq(w:db().stats.total.income, 10000)
end)

local function invitesOrg(w)
  w:chat("CHAT_MSG_WHISPER", "org", "Buyer")
  eq(#w.invites, 1)
end

test("mistyped saved fields fall back to the defaults", function()
  local w = Wow.boot({ db = {
    settings = {
      destAuto = true, cooldown = "x", enabled = "ja", dest = { ORG = "yes", UC = false },
      channels = { SAY = 0 }, extraJunk = { {}, "foo" }, pos = "bad", greetText = 5,
    },
    stats = { total = "x", days = 7 },
  } })
  local settings, stats = w:db().settings, w:db().stats
  eq(settings.cooldown, 60)
  eq(settings.enabled, true)
  eq(settings.dest, { UC = false })
  eq(settings.channels.SAY, true)
  eq(settings.extraJunk, { "foo" })
  eq(settings.pos, nil)
  eq(settings.greetText, "Hi {name}! {angebot}. Please open trade once you're in the group.")
  eq(stats.total.income, 0)
  eq(type(stats.days), "table")
  invitesOrg(w)
end)

test("a saved root that is not a table is replaced", function()
  local w = Wow.boot({ db = "kaputt" })
  eq(w:db().settings.cooldown, 60)
  eq(w:db().stats.total.income, 0)
  invitesOrg(w)
end)

test("a broken entry for today does not stop the booking", function()
  local w = Wow.boot({ db = { stats = { days = { ["2026-12-05"] = "x" } } } })
  trade(w, 10000)
  eq(w:db().stats.days["2026-12-05"].income, 10000)
  invitesOrg(w)
end)

test("mistyped counters are reset to zero", function()
  local w = Wow.boot({ db = { stats = {
    total = { income = "x" }, days = { ["2026-12-05"] = { income = {}, trades = "y" } },
  } } })
  trade(w, 10000)
  eq(w:db().stats.total.income, 10000)
  eq(w:db().stats.days["2026-12-05"].income, 10000)
  eq(w:db().stats.days["2026-12-05"].trades, 1)
end)

test("a negative cooldown is replaced", function()
  local w = Wow.boot({ db = { settings = { cooldown = -1 } } })
  eq(w:db().settings.cooldown, 60)
  invitesOrg(w)
end)

test("a cooldown that is not a number value is replaced", function()
  local w = Wow.boot({ db = { settings = { cooldown = 0 / 0 } } })
  eq(w:db().settings.cooldown, 60)
end)
