local _, ns = ...

local Trade = {}
ns.Trade = Trade

-- received: net gold seen last; latched: net gold at the double accept (money fields may read 0 later)
-- partner is the full name used for lookups, whisperTo the form the client accepts as target
local received, latched, partner, whisperTo = 0, nil, nil, nil
local open, closed = false, false
-- the money fields at the double accept, and whether the accept was taken back since
local latchedGot, latchedGave, unaccepted = nil, nil, false

local function IsSecret(v)
  return issecretvalue and issecretvalue(v) or false
end

local function Fields()
  local got = GetTargetTradeMoney and GetTargetTradeMoney() or 0
  local gave = GetPlayerTradeMoney and GetPlayerTradeMoney() or 0
  if IsSecret(got) or IsSecret(gave) then return nil end
  return got or 0, gave or 0
end

local function Net()
  local got, gave = Fields()
  if got then return got - gave end
end

-- a field falling to 0 is the client clearing the window, not a new offer
local function Offered(now, before)
  return now ~= 0 and now ~= before
end

local function Reset()
  received, latched, partner, whisperTo = 0, nil, nil, nil
  open, closed = false, false
  latchedGot, latchedGave, unaccepted = nil, nil, false
end

function Trade:Open()
  Reset()
  open = true
  -- the second value is the surname in this client, not a realm
  local first, surname = UnitName("NPC")
  if first and not IsSecret(first) and not IsSecret(surname) and first ~= "" and first ~= UNKNOWNOBJECT then
    partner = ns.Names.Full(first, surname)
    whisperTo = (surname and surname ~= "") and (first .. "-" .. surname) or first
  end
  ns.Messages.Debug("Handel geöffnet:", partner or "?")
end

function Trade:UpdateMoney()
  -- after the close or the double accept the fields are cleared by the client
  if not open or closed then return end
  if latched then
    if not unaccepted then return end
    local got, gave = Fields()
    if not got or not (Offered(got, latchedGot) or Offered(gave, latchedGave)) then return end
    latched = nil
  end
  local net = Net()
  if net then received = net end
end

function Trade:Accept(player, target)
  if not open or closed or IsSecret(player) or IsSecret(target) then return end
  if player == 1 and target == 1 then
    local net = Net()
    latched = net or received
    latchedGot, latchedGave = Fields()
    unaccepted = false
    ns.Messages.Debug("Handelsbetrag festgehalten:", latched)
  else
    -- (0, 0) alone keeps the latch: the client also reports it around the end of a trade
    if player == 0 and target == 0 then unaccepted = true end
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
  local paid, who, target = latched or received, partner, whisperTo
  Reset()
  ns.Messages.Debug("Handel abgeschlossen:", paid)
  -- another character's trades are not the mage's business
  if paid > 0 and not ns.Inviter.notMage then
    ns.Stats:Add("income", paid)
    ns.Stats:Add("trades", 1)
    if who then
      ns.Payments:Record(who, paid)
    else
      ns.Messages.Print("Zahlung erhalten, Handelspartner unbekannt – bitte prüfen")
    end
    ns.Messages:Bye(target, who)
  end
end

function Trade:Cancel()
  if open then ns.Messages.Debug("Handel abgebrochen") end
  Reset()
end
