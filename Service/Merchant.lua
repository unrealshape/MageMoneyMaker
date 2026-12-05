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
  qty = qty or 1
  local cost
  if price and price > 0 then
    stack = (stack and stack > 0) and stack or 1
    cost = math.floor(price / stack * qty + 0.5)
  else
    cost = math.huge
  end
  pending[#pending + 1] = { cost = cost, qty = qty, at = GetTime() }
end

function Merchant:OnMoney()
  local m = GetMoney()
  local delta = lastMoney - m
  lastMoney = m
  local now = GetTime()
  while pending[1] and now - pending[1].at >= 10 do table.remove(pending, 1) end
  -- an exact payment identifies its purchase, so older unpaid ones have failed
  if delta > 0 then
    for i = 1, #pending do
      if pending[i].cost == delta then
        for _ = 1, i - 1 do table.remove(pending, 1) end
        break
      end
    end
  end
  -- a purchase counts only once money has left; failed ones expire unpaid
  while delta > 0 and pending[1] do
    local buy = table.remove(pending, 1)
    local paid = delta
    if buy.cost ~= math.huge and delta >= buy.cost then paid = buy.cost end
    delta = delta - paid
    ns.Stats:Add("spent", paid)
    ns.Stats:Add("runesBought", buy.qty)
  end
end
