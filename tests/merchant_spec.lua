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

test("a payment above the expected cost books nothing", function()
  local w = boot()
  BuyMerchantItem(2, 1)
  w:spend(8000)
  eq(spent(w), 0)
end)

test("legacy client books bought runes", function()
  local w = boot({ api = "legacy" })
  w:buy(1, 5)
  eq(spent(w), 10000)
end)

local function runes(w)
  return w:db().stats.total.runesBought
end

test("a failed purchase counts no runes", function()
  local w = boot()
  w.state.merchant.fail = true
  w:buy(1, 5)
  eq(runes(w), 0)
  w:advance(11)
  w:spend(500)
  eq(spent(w), 0)
  eq(runes(w), 0)
end)

test("a paid purchase counts its runes", function()
  local w = boot()
  w:buy(1, 5)
  eq(runes(w), 5)
  eq(spent(w), 10000)
end)

test("two purchases paid in one money update are both counted", function()
  local w = boot()
  BuyMerchantItem(1, 2)
  BuyMerchantItem(2, 3)
  w:fire("PLAYER_MONEY")
  eq(runes(w), 5)
  eq(spent(w), 7000)
end)

test("only the paid one of two purchases is counted", function()
  local w = boot()
  BuyMerchantItem(1, 2)
  w.state.merchant.fail = true
  BuyMerchantItem(2, 3)
  w:fire("PLAYER_MONEY")
  eq(runes(w), 2)
  eq(spent(w), 4000)
end)

test("an unknown price counts the bought runes once paid", function()
  local w = boot()
  w.state.merchant.items[1].price = 0
  BuyMerchantItem(1, 2)
  eq(runes(w), 0)
  w:spend(3000)
  eq(runes(w), 2)
  eq(spent(w), 3000)
end)

test("a payment matching a later purchase drops the failed ones before it", function()
  local w = boot()
  w.state.merchant.fail = true
  w:buy(1, 20)
  w.state.merchant.fail = false
  w:buy(1, 5)
  eq(runes(w), 5)
  eq(spent(w), 10000)
  w:spend(500)
  eq(runes(w), 5)
  eq(spent(w), 10000)
end)

local function click(w, index, qty)
  local fail = w.state.merchant.fail
  w.state.merchant.fail = true
  BuyMerchantItem(index, qty)
  w.state.merchant.fail = fail
end

test("a failed purchase does not book a smaller payment that follows", function()
  local w = boot()
  w.state.merchant.fail = true
  w:buy(1, 5)
  w:advance(3)
  w:spend(500)
  eq(spent(w), 0)
  eq(runes(w), 0)
end)

test("a cheaper purchase answered first does not use up the rune purchase", function()
  local w = boot()
  click(w, 3, 5)
  click(w, 1, 5)
  w:spend(25)
  w:spend(10000)
  eq(spent(w), 10000)
  eq(runes(w), 5)
end)

test("a smaller payment leaves the purchase pending for the exact one", function()
  local w = boot()
  click(w, 1, 5)
  w:spend(700)
  eq(spent(w), 0)
  w:spend(10000)
  eq(spent(w), 10000)
  eq(runes(w), 5)
end)

test("a repeated purchase after a failed one leaves nothing for a later payment", function()
  local w = boot()
  w.state.merchant.fail = true
  w:buy(1, 5)
  w.state.merchant.fail = false
  w:advance(4)
  w:buy(1, 5)
  w:advance(3)
  w:spend(700)
  eq(spent(w), 10000)
  eq(runes(w), 5)
end)

test("an exact payment for a later purchase skips a failed dearer one", function()
  local w = boot()
  click(w, 1, 20)
  click(w, 2, 3)
  w:spend(3000)
  eq(spent(w), 3000)
  eq(runes(w), 3)
end)

test("an expired purchase is not booked by a late exact payment", function()
  local w = boot()
  click(w, 1, 5)
  w:advance(11)
  w:spend(10000)
  eq(spent(w), 0)
  eq(runes(w), 0)
end)

local function bootBatches(price, stack)
  local w = Wow.boot({ login = false })
  w.state.merchant.items = { [1] = { id = 17032, price = price, stack = stack } }
  w:fire("PLAYER_LOGIN")
  return w
end

test("a purchase without a quantity counts one batch", function()
  local w = bootBatches(10000, 5)
  w:buy(1)
  eq(spent(w), 10000)
  eq(runes(w), 5)
end)

test("a purchase without a quantity counts one rune of a single item", function()
  local w = bootBatches(2000, 1)
  w:buy(1)
  eq(spent(w), 2000)
  eq(runes(w), 1)
end)

test("a purchase with a quantity from a batch item counts single runes", function()
  local w = bootBatches(10000, 5)
  w:buy(1, 15)
  eq(spent(w), 30000)
  eq(runes(w), 15)
end)

test("a rune purchase is traced in debug output", function()
  local w = boot()
  w:db().settings.debug = true
  local before = #w.printed
  w:buy(1, 1)
  assert(#w.printed - before >= 2, "queued and booked lines expected")
end)
