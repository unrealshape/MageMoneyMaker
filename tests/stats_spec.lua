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
