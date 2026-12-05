local _, ns = ...

local Trade = {}
ns.Trade = Trade

-- received: net gold seen last; latched: net gold at the double accept (money fields may read 0 later)
local received, latched, partner = 0, nil, nil
local open, closed = false, false

local function IsSecret(v)
  return issecretvalue and issecretvalue(v) or false
end

local function Net()
  local got = GetTargetTradeMoney and GetTargetTradeMoney() or 0
  local gave = GetPlayerTradeMoney and GetPlayerTradeMoney() or 0
  if IsSecret(got) or IsSecret(gave) then return nil end
  return (got or 0) - (gave or 0)
end

local function Reset()
  received, latched, partner = 0, nil, nil
  open, closed = false, false
end

function Trade:Open()
  Reset()
  open = true
  local n, r = UnitName("NPC")
  if n and not IsSecret(n) and not IsSecret(r) and n ~= "" and n ~= UNKNOWNOBJECT then
    partner = (r and r ~= "") and (n .. "-" .. r) or n
  end
  ns.Messages.Debug("Handel geöffnet:", partner or "?")
end

function Trade:UpdateMoney()
  -- after the close or the double accept the fields are cleared by the client
  if not open or closed or latched then return end
  local net = Net()
  if net then received = net end
end

function Trade:Accept(player, target)
  if not open or closed or IsSecret(player) or IsSecret(target) then return end
  if player == 1 and target == 1 then
    local net = Net()
    latched = net or received
    ns.Messages.Debug("Handelsbetrag festgehalten:", latched)
  else
    -- the latch stays: the client clears the fields and reports (0, 0) around the end of a trade
    self:UpdateMoney()
  end
end

-- the window closing says nothing about the outcome; only the messages decide
function Trade:Closed()
  if open then closed = true end
end

-- the end may be reported more than once; only the first report books
function Trade:Complete()
  if not open then return end
  local paid, who = latched or received, partner
  Reset()
  ns.Messages.Debug("Handel abgeschlossen:", paid)
  if paid > 0 then
    ns.Stats:Add("income", paid)
    ns.Stats:Add("trades", 1)
    ns.Messages:Bye(who)
  end
end

function Trade:Cancel()
  if open then ns.Messages.Debug("Handel abgebrochen") end
  Reset()
end
