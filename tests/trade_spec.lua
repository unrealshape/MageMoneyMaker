local function open(w, money, name, realm)
  w.state.trade = { name = name or "Alice", realm = realm, money = money }
  w:fire("TRADE_SHOW")
  w:fire("TRADE_MONEY_CHANGED")
end

local function complete(w)
  w:fire("UI_INFO_MESSAGE", 1, ERR_TRADE_COMPLETE)
end

local function nothingBooked(w)
  eq(w:db().stats.total.income, 0)
  eq(w:db().stats.total.trades, 0)
  eq(#w.sent, 0)
end

test("a paid trade is booked in every period and thanked", function()
  local w = Wow.boot()
  open(w, 10000)
  complete(w)
  local session, today, total = w:session(), w:db().stats.days["2026-12-05"], w:db().stats.total
  eq(session.income, 10000)
  eq(session.trades, 1)
  eq(today.income, 10000)
  eq(today.trades, 1)
  eq(total.income, 10000)
  eq(total.trades, 1)
  eq(w.sent[#w.sent], { "Thanks Alice, have a safe trip!", "WHISPER", nil, "Alice" })
end)

test("a partner from another realm is whispered with the realm", function()
  local w = Wow.boot()
  open(w, 10000, "Alice", "Other")
  complete(w)
  eq(w.sent[#w.sent][4], "Alice-Other")
end)

test("a trade without money is not booked", function()
  local w = Wow.boot()
  open(w, 0)
  complete(w)
  nothingBooked(w)
end)

test("a cancelled trade is not booked", function()
  local w = Wow.boot()
  open(w, 10000)
  w:fire("UI_INFO_MESSAGE", 1, ERR_TRADE_CANCELLED)
  complete(w)
  nothingBooked(w)
end)

test("the farewell can be switched off", function()
  local w = Wow.boot()
  w:db().settings.sendBye = false
  open(w, 10000)
  complete(w)
  eq(w:db().stats.total.income, 10000)
  eq(#w.sent, 0)
end)

test("a secret money amount is not booked", function()
  local w = Wow.boot()
  open(w, w:secret(10000))
  complete(w)
  nothingBooked(w)
end)

test("a secret info message is ignored", function()
  local w = Wow.boot()
  open(w, 10000)
  w:fire("UI_INFO_MESSAGE", 1, w:secret(ERR_TRADE_COMPLETE))
  nothingBooked(w)
end)

test("completion without a trade window books nothing", function()
  local w = Wow.boot()
  w.state.trade.money = 10000
  complete(w)
  nothingBooked(w)
end)

test("a second trade window resets the amount", function()
  local w = Wow.boot()
  open(w, 10000)
  w.state.trade = { name = "Bob", money = 0 }
  w:fire("TRADE_SHOW")
  complete(w)
  nothingBooked(w)
end)

local function tradeWithUnreadablePartner(secret)
  local w = Wow.boot()
  open(w, 10000)
  complete(w)
  eq(#w.sent, 1)
  w.state.trade = { name = secret and w:secret("Bob") or nil, money = 10000 }
  w:fire("TRADE_SHOW")
  w:fire("TRADE_MONEY_CHANGED")
  complete(w)
  eq(w:db().stats.total.income, 20000)
  eq(w:db().stats.total.trades, 2)
  eq(#w.sent, 1)
end

test("no farewell when the next partner has no name", function()
  tradeWithUnreadablePartner(false)
end)

test("no farewell when the next partner name is secret", function()
  tradeWithUnreadablePartner(true)
end)

test("a secret partner realm books the income without a farewell", function()
  local w = Wow.boot()
  open(w, 10000, "Alice", w:secret("Other"))
  complete(w)
  eq(w:db().stats.total.income, 10000)
  eq(w:db().stats.total.trades, 1)
  eq(#w.sent, 0)
end)
