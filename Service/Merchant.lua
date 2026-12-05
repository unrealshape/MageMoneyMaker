local _, ns = ...

local Merchant = {}
ns.Merchant = Merchant

local GetTime, GetMoney = GetTime, GetMoney

local pending, lastMoney = {}, 0

local function MerchantPrice(index)
  if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
    local info = C_MerchantFrame.GetItemInfo(index)
    if info then return info.price, info.stackCount end
  end
  if GetMerchantItemInfo then
    local _, _, price, stack = GetMerchantItemInfo(index)
    return price, stack
  end
end

function Merchant:Start()
  lastMoney = GetMoney()
  if BuyMerchantItem then
    hooksecurefunc("BuyMerchantItem", function(index, qty) Merchant:OnBuy(index, qty) end)
  end
end

function Merchant:OnBuy(index, qty)
  local id = GetMerchantItemID and GetMerchantItemID(index)
  local runes = ns.Destinations.runes
  if id ~= runes.portal and id ~= runes.teleport then return end
  local price, stack = MerchantPrice(index)
  stack = (stack and stack > 0) and stack or 1
  -- without a quantity the client buys one batch; the listed price is per batch
  qty = qty or stack
  local cost = (price and price > 0) and math.floor(price / stack * qty + 0.5) or math.huge
  pending[#pending + 1] = { cost = cost, qty = qty, at = GetTime() }
  ns.Messages.Debug("Runenkauf erwartet:", qty, "für", cost ~= math.huge and cost or "?")
end

local function Book(buy, paid)
  ns.Messages.Debug("Runenkauf gebucht:", buy.qty, "für", paid)
  ns.Stats:Add("spent", paid)
  ns.Stats:Add("runesBought", buy.qty)
end

function Merchant:OnMoney()
  local m = GetMoney()
  local delta = lastMoney - m
  lastMoney = m
  local now = GetTime()
  while pending[1] and now - pending[1].at >= 10 do
    ns.Messages.Debug("Runenkauf verfallen:", pending[1].qty)
    table.remove(pending, 1)
  end
  if delta <= 0 or not pending[1] then return end
  -- only a payment equal to a purchase's price books it; anything else belongs to something else
  for i = 1, #pending do
    if pending[i].cost == delta then
      -- an exact payment identifies its purchase, so older unpaid ones have failed
      for _ = 1, i - 1 do table.remove(pending, 1) end
      Book(table.remove(pending, 1), delta)
      return
    end
  end
  -- two purchases may be reported as one money change
  local sum = 0
  for i = 1, #pending do sum = sum + pending[i].cost end
  if sum == delta then
    while pending[1] do
      local buy = table.remove(pending, 1)
      Book(buy, buy.cost)
    end
    return
  end
  -- an unknown price is matched by elimination, which is only safe when it is the only candidate
  if #pending == 1 and pending[1].cost == math.huge then Book(table.remove(pending, 1), delta) end
end
