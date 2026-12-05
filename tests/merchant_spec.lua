local function boot(opts)
  local w = Wow.boot(opts)
  w.state.merchant.items = {
    [1] = { id = 17032, price = 2000, stack = 1 },
    [2] = { id = 17031, price = 1000, stack = 1 },
    [3] = { id = 159, price = 25, stack = 5 },
  }
  return w
end

local function spent(w)
  return w:db().stats.total.spent
end

test("bought runes are booked as spending", function()
  local w = boot()
  w:buy(1, 5)
  eq(spent(w), 10000)
end)

test("other merchant goods are not booked", function()
  local w = boot()
  w:buy(3, 5)
  eq(spent(w), 0)
end)

test("earned money is not booked as spending", function()
  local w = boot()
  w:earn(5000)
  eq(spent(w), 0)
end)

test("an unknown price books the money that left", function()
  local w = boot()
  w.state.merchant.items[1].price = 0
  BuyMerchantItem(1, 2)
  w:spend(3000)
  eq(spent(w), 3000)
end)

test("spending is capped at the expected cost", function()
  local w = boot()
  BuyMerchantItem(2, 1)
  w:spend(8000)
  eq(spent(w), 1000)
end)

test("legacy client books bought runes", function()
  local w = boot({ api = "legacy" })
  w:buy(1, 5)
  eq(spent(w), 10000)
end)
