local _, ns = ...

local Trade = {}
ns.Trade = Trade

local money, partner = 0, nil

local function IsSecret(v)
  return issecretvalue and issecretvalue(v) or false
end

function Trade:Open()
  money = 0
  partner = nil
  local n, r = UnitName("NPC")
  if n and not IsSecret(n) and not IsSecret(r) then partner = (r and r ~= "") and (n .. "-" .. r) or n end
end

function Trade:UpdateMoney()
  local m = GetTargetTradeMoney and GetTargetTradeMoney() or 0
  if not IsSecret(m) then money = m or 0 end
end

function Trade:Complete()
  if money > 0 then
    ns.Stats:Add("income", money)
    ns.Stats:Add("trades", 1)
    ns.Messages:Bye(partner)
  end
  money = 0
end

function Trade:Cancel()
  money = 0
end
