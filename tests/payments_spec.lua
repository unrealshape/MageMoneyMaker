local function P() return MageMoneyMaker.Payments end

local function open(w, money, name, realm)
  w.state.trade = { name = name or "Alice", realm = realm, money = money }
  w:fire("TRADE_SHOW")
  w:fire("TRADE_MONEY_CHANGED")
end

local function complete(w)
  w:fire("UI_INFO_MESSAGE", 1, ERR_TRADE_COMPLETE)
end

local function printedAny(w, needle)
  for _, line in ipairs(w.printed) do
    if line:find(needle, 1, true) then return true end
  end
  return false
end

test("a paid trade marks the member as paid and prints the count", function()
  local w = Wow.boot({ members = { "Alice", "Bob" } })
  open(w, 10000, "Alice"); complete(w)
  eq(P():Amount("Alice"), 10000)
  eq({ P():Summary() }, { 1, 2 })
  has(w.printed[#w.printed], "Gold von Alice erhalten (")
  has(w.printed[#w.printed], ") – bezahlt 1/2")
end)

test("several payments add up", function()
  local w = Wow.boot({ members = { "Alice" } })
  open(w, 10000, "Alice"); complete(w)
  open(w, 5000, "Alice"); complete(w)
  eq(P():Amount("Alice"), 15000)
  eq({ P():Summary() }, { 1, 1 })
end)

test("a trade without gold records nothing", function()
  local w = Wow.boot({ members = { "Alice" } })
  open(w, 0, "Alice"); complete(w)
  eq(P():Amount("Alice"), nil)
  eq(printedAny(w, "Gold von"), false)
end)

test("a non-mage records nothing", function()
  local w = Wow.boot({ class = "WARRIOR", members = { "Alice" } })
  open(w, 10000, "Alice"); complete(w)
  eq(P():Amount("Alice"), nil)
end)

test("a payment before joining shows once the player joins", function()
  local w = Wow.boot({ members = { "Bob" } })
  open(w, 10000, "Alice"); complete(w)
  eq({ P():Summary() }, { 0, 1 })
  w:join("Alice")
  eq({ P():Summary() }, { 1, 2 })
end)

test("a payment before joining is dropped after five minutes", function()
  local w = Wow.boot({ members = { "Bob" } })
  open(w, 10000, "Alice"); complete(w)
  w:advance(301)
  w:join("Alice")
  eq(P():Amount("Alice"), nil)
  eq({ P():Summary() }, { 0, 2 })
end)

test("leaving the group drops the record", function()
  local w = Wow.boot({ members = { "Alice", "Bob" } })
  open(w, 10000, "Alice"); complete(w)
  w:leave("Alice")
  w:join("Alice")
  eq(P():Amount("Alice"), nil)
end)

test("reset clears every record", function()
  local w = Wow.boot({ members = { "Alice", "Bob" } })
  open(w, 10000, "Alice"); complete(w)
  open(w, 10000, "Bob"); complete(w)
  eq({ P():Summary() }, { 2, 2 })
  P():Reset()
  eq({ P():Summary() }, { 0, 2 })
  eq(P():Amount("Alice"), nil)
end)

test("a partner with surname matches the roster name", function()
  local w = Wow.boot({ members = { "Alice Smith" } })
  open(w, 10000, "Alice", "Smith"); complete(w)
  eq(P():Amount("Alice Smith"), 10000)
  eq(P():Amount("Alice"), 10000)
end)

test("unreadable members are neither counted nor listed as unpaid", function()
  local w = Wow.boot({ members = { "Bob" } })
  w.state.group.members[2] = w:secret("Eve"); w:fire("GROUP_ROSTER_UPDATE")
  eq({ P():Summary() }, { 0, 1 })
  eq(#P():Unpaid(), 1)
  eq(P():Unpaid()[1], { name = "Bob", unit = "party1" })
end)

test("short amounts", function()
  eq(P().Short(10000), "1g"); eq(P().Short(15000), "1g50s"); eq(P().Short(2000), "20s")
  eq(P().Short(2550), "25s50c"); eq(P().Short(5), "5c"); eq(P().Short(0), "0c")
end)

test("the record is dropped when the member leaves", function()
  local w = Wow.boot({ members = { "Alice", "Bob" } })
  open(w, 10000, "Alice"); complete(w)
  eq(P():Amount("Alice"), 10000)
  w:leave("Alice")
  eq(P():Amount("Alice"), nil)
  eq({ P():Summary() }, { 0, 1 })
end)

test("purge drops unjoined payments", function()
  local w = Wow.boot({ members = { "Bob" } })
  open(w, 10000, "Alice"); complete(w)
  w:advance(300)
  w:join("Alice")
  eq(P():Amount("Alice"), nil)
  eq({ P():Summary() }, { 0, 2 })
end)

test("reset keeps payments of players who have not joined", function()
  local w = Wow.boot({ members = { "Bob" } })
  P():Record("Bob", 10000)
  P():Record("Alice", 10000)
  P():Reset()
  eq(P():Amount("Bob"), nil)
  w:join("Alice")
  eq(P():Amount("Alice"), 10000)
end)

test("prices are read in copper", function()
  local parse = P().ParsePrice
  eq(parse("1"), 10000); eq(parse(" 2 "), 20000); eq(parse("1.5"), 15000); eq(parse("1,5"), 15000)
  eq(parse("1g"), 10000); eq(parse("1g 50s"), 15000); eq(parse("20s"), 2000); eq(parse("1g2s3c"), 10203)
  eq(parse("5 G"), 50000)
  eq(parse(""), nil); eq(parse("tips"), nil); eq(parse("1g tips"), nil); eq(parse(nil), nil)
end)

test("less than the portal price is a partial payment", function()
  local w = Wow.boot({ members = { "Alice", "Bob" } })
  open(w, 5000, "Alice"); complete(w)
  eq({ P():Status("Alice") }, { "partial", 5000, 10000 })
  eq(P():Amount("Alice"), 5000)
  eq({ P():Summary() }, { 0, 2 })
  eq(#P():Unpaid(), 2)
  has(w.printed[#w.printed], ") – bezahlt 0/2 – Teilzahlung (")
  open(w, 5000, "Alice"); complete(w)
  eq(P():Status("Alice"), "paid")
  eq(printedAny(w, "bezahlt 1/2 – Teilzahlung"), false)
end)

test("nothing paid is unpaid", function()
  Wow.boot({ members = { "Alice" } })
  eq({ P():Status("Alice") }, { "unpaid", nil, nil })
end)

test("the price follows the destination the buyer asked for", function()
  local w = Wow.boot({ members = { "Alice" } })
  local water
  for _, d in ipairs(MageMoneyMaker.Destinations.list) do
    if d.service then water = d end
  end
  MageMoneyMaker.Buyers:Remember("Alice", water)
  open(w, 2000, "Alice"); complete(w)
  eq(P():Status("Alice"), "paid")
  eq(P():Required("Alice"), 2000)
end)

test("an unreadable price lets any amount count as paid", function()
  local w = Wow.boot({ members = { "Alice" }, db = { settings = { portalPrice = "Trinkgeld" } } })
  open(w, 1, "Alice"); complete(w)
  eq({ P():Status("Alice") }, { "paid", 1, nil })
  eq(printedAny(w, "Teilzahlung"), false)
end)

test("active only for a mage with the scanner on", function()
  eq(Wow.boot() and P():Active(), true)
  eq(Wow.boot({ class = "WARRIOR" }) and P():Active(), false)
  eq(Wow.boot({ db = { settings = { enabled = false } } }) and P():Active(), false)
end)
