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

local function booked(w, income, trades, whispers)
  eq(w:db().stats.total.income, income, "income")
  eq(w:db().stats.total.trades, trades, "trades")
  eq(#w.sent, whispers, "whispers")
end

local function system(w, msg)
  w:fire("CHAT_MSG_SYSTEM", msg)
end

test("a completion reported as system message is booked", function()
  local w = Wow.boot()
  open(w, 10000)
  system(w, ERR_TRADE_COMPLETE)
  booked(w, 10000, 1, 1)
  eq(w.sent[1][4], "Alice")
end)

test("a completion reported on both events is booked once", function()
  local w = Wow.boot()
  open(w, 10000)
  complete(w)
  system(w, ERR_TRADE_COMPLETE)
  booked(w, 10000, 1, 1)
end)

test("a completion before or after the close is booked once", function()
  local w = Wow.boot()
  open(w, 10000)
  complete(w)
  w:fire("TRADE_CLOSED")
  system(w, ERR_TRADE_COMPLETE)
  booked(w, 10000, 1, 1)
  open(w, 20000, "Bob")
  w:fire("TRADE_CLOSED")
  complete(w)
  booked(w, 30000, 2, 2)
end)

test("a close alone books nothing", function()
  local w = Wow.boot()
  open(w, 10000)
  w:fire("TRADE_ACCEPT_UPDATE", 1, 1)
  w:fire("TRADE_CLOSED")
  booked(w, 0, 0, 0)
end)

test("an amount read after the completion does not arm a second booking", function()
  local w = Wow.boot()
  open(w, 10000)
  complete(w)
  w:fire("TRADE_ACCEPT_UPDATE", 0, 0)
  w:fire("TRADE_MONEY_CHANGED")
  system(w, ERR_TRADE_COMPLETE)
  complete(w)
  booked(w, 10000, 1, 1)
end)

test("a cancellation on either event books nothing", function()
  local w = Wow.boot()
  open(w, 10000)
  system(w, ERR_TRADE_CANCELLED)
  complete(w)
  system(w, ERR_TRADE_COMPLETE)
  booked(w, 0, 0, 0)
end)

test("another or secret system message does not end the trade", function()
  local w = Wow.boot()
  open(w, 10000)
  system(w, "Bob has come online.")
  system(w, w:secret(ERR_TRADE_COMPLETE))
  booked(w, 0, 0, 0)
  complete(w)
  booked(w, 10000, 1, 1)
end)

test("a payment without a trade window is not thanked to the previous partner", function()
  local w = Wow.boot()
  open(w, 10000, "Alice")
  complete(w)
  w.state.trade = { name = "Bob", money = 20000 }
  w:fire("TRADE_MONEY_CHANGED")
  complete(w)
  booked(w, 10000, 1, 1)
end)

test("a failing view does not leave the trade armed", function()
  local w = Wow.boot()
  local onChange = MageMoneyMaker.Stats.onChange
  open(w, 10000)
  MageMoneyMaker.Stats.onChange = function() error("view") end
  pcall(complete, w)
  MageMoneyMaker.Stats.onChange = onChange
  complete(w)
  eq(w:db().stats.total.income, 10000)
end)

test("the amount at the moment of the double accept is booked", function()
  local w = Wow.boot()
  open(w, 10000)
  w:fire("TRADE_ACCEPT_UPDATE", 1, 1)
  w.state.trade.money = 0
  w:fire("TRADE_ACCEPT_UPDATE", 0, 0)
  w:fire("TRADE_MONEY_CHANGED")
  complete(w)
  booked(w, 10000, 1, 1)
end)

test("a lowered amount before the double accept is booked as lowered", function()
  local w = Wow.boot()
  open(w, 50000)
  w.state.trade.money = 10000
  w:fire("TRADE_ACCEPT_UPDATE", 0, 1)
  w:fire("TRADE_ACCEPT_UPDATE", 1, 1)
  complete(w)
  booked(w, 10000, 1, 1)
end)

test("an amount changed after an accept is not latched", function()
  local w = Wow.boot()
  open(w, 10000)
  w:fire("TRADE_ACCEPT_UPDATE", 1, 1)
  w.state.trade.money = 30000
  w:fire("TRADE_ACCEPT_UPDATE", 0, 0)
  w:fire("TRADE_MONEY_CHANGED")
  w:fire("TRADE_ACCEPT_UPDATE", 1, 1)
  complete(w)
  booked(w, 30000, 1, 1)
end)

test("the net amount after giving change is booked", function()
  local w = Wow.boot()
  open(w, 10000)
  w.state.trade.given = 3000
  w:fire("TRADE_MONEY_CHANGED")
  complete(w)
  booked(w, 7000, 1, 1)
end)

test("a trade where the mage gives more than received books nothing", function()
  local w = Wow.boot()
  open(w, 1000)
  w.state.trade.given = 5000
  w:fire("TRADE_MONEY_CHANGED")
  complete(w)
  booked(w, 0, 0, 0)
end)

test("no farewell when the partner name is the unknown placeholder or empty", function()
  local w = Wow.boot()
  open(w, 10000, UNKNOWNOBJECT)
  complete(w)
  booked(w, 10000, 1, 0)
  open(w, 10000, "")
  complete(w)
  booked(w, 20000, 2, 0)
end)

test("a trade is traced in debug output", function()
  local w = Wow.boot()
  w:db().settings.debug = true
  open(w, 10000)
  w:fire("TRADE_ACCEPT_UPDATE", 1, 1)
  complete(w)
  open(w, 10000)
  system(w, ERR_TRADE_CANCELLED)
  assert(#w.printed >= 5, "open, latched, completed, open, cancelled expected")
end)

test("a paid trade records the payment once although the end is reported twice", function()
  local w = Wow.boot({ members = { "Alice" } })
  open(w, 10000)
  complete(w)
  system(w, ERR_TRADE_COMPLETE)
  eq(MageMoneyMaker.Payments:Amount("Alice"), 10000)
end)

test("a payment from an unreadable partner is booked and reported", function()
  local w = Wow.boot()
  w.state.trade = { money = 10000 }
  w:fire("TRADE_SHOW")
  w:fire("TRADE_MONEY_CHANGED")
  complete(w)
  eq(w:session().income, 10000)
  local found = false
  for _, line in ipairs(w.printed) do
    if line:find("Zahlung erhalten, Handelspartner unbekannt – bitte prüfen", 1, true) then found = true end
  end
  eq(found, true)
end)
