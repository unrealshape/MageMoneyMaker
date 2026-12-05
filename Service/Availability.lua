local _, ns = ...

local Availability = { available = {}, known = {} }
ns.Availability = Availability

local portalSpells = {}

-- the functions SpellKnown consults in its order; the self check reports which of them exist
Availability.SPELL_FUNCTIONS = { "IsPlayerSpell", "C_SpellBook.IsSpellKnown", "IsSpellKnown" }

local function SpellKnown(id)
  if IsPlayerSpell then
    local ok, r = pcall(IsPlayerSpell, id)
    if ok and r then return true end
  end
  if C_SpellBook and C_SpellBook.IsSpellKnown then
    local ok, r = pcall(C_SpellBook.IsSpellKnown, id)
    if ok and r ~= nil then return r end
  end
  if IsSpellKnown then
    local ok, r = pcall(IsSpellKnown, id)
    if ok then return r end
  end
  return false
end

-- asks the client without touching the scan state, so a caller cannot trigger an announcement
function Availability:KnowsSpell(id)
  return SpellKnown(id) and true or false
end

function Availability:Refresh()
  local faction = UnitFactionGroup("player")
  local learned
  for _, d in ipairs(ns.Destinations.list) do
    local wasKnown = self.known[d.key]
    local available, known
    if d.service then
      available = true
      known = false
      for _, id in ipairs(d.spells) do
        if SpellKnown(id) then known = true break end
      end
    else
      available = (d.faction == faction)
      known = SpellKnown(d.portal)
      portalSpells[d.portal] = d
    end
    self.available[d.key], self.known[d.key] = available, known
    if wasKnown == false and known and available then
      learned = learned or {}
      learned[#learned + 1] = d
    end
  end
  return learned
end

function Availability:IsActive(d)
  local v = ns.Settings.db.dest[d.key]
  if v == nil then return self.known[d.key] and true or false end
  return v
end

function Availability:PortalBySpell(spellID)
  return portalSpells[spellID]
end
