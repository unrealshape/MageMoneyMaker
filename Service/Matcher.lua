local _, ns = ...

local Matcher = {}
ns.Matcher = Matcher

local find, lower, gsub = string.find, string.lower, string.gsub
local destinations, keywords = ns.Destinations.list, ns.Keywords

-- longer sentences that only mention a mage are chat about something else
local MAX_MAGE_WORDS = 4

-- prebuilt so the chat handler allocates nothing
local intentList, junkList, strong, weak = {}, {}, {}, {}
local inviteList, buyList, placeList, refusalList = {}, {}, {}, {}
local portList, refusalPrefixList = {}, {}
local softJunkList, strongBuyList, mageList, purposeList = {}, {}, {}, {}

local function padded(...)
  local list = {}
  for _, words in ipairs({ ... }) do
    for _, w in ipairs(words) do list[#list + 1] = " " .. lower(w) .. " " end
  end
  return list
end

local function hasAny(text, list)
  for i = 1, #list do
    if find(text, list[i], 1, true) then return list[i] end
  end
end

-- counts at most limit + 1 words; Normalize may leave double spaces at the ends
local function Words(text, limit)
  local n, pos = 0, 1
  while n <= limit do
    local _, last = find(text, "%S+", pos)
    if not last then break end
    n, pos = n + 1, last + 1
  end
  return n
end

function Matcher.Normalize(msg)
  msg = lower(msg)
  -- only spell links say what is wanted; item or quest names would cause false hits
  msg = gsub(msg, "|hspell:.-|h(.-)|h", " %1 ")
  msg = gsub(msg, "|h.-|h.-|h", " ")
  msg = gsub(msg, "[%p%c]", " ")
  msg = gsub(msg, "%s+", " ")
  return " " .. msg .. " "
end

function Matcher:Rebuild(extraIntent, extraJunk)
  intentList = padded(keywords.intent, extraIntent)
  junkList = padded(keywords.junk, extraJunk)
  softJunkList = padded(keywords.softJunk)
  strongBuyList = padded(keywords.strongBuy)
  inviteList = padded(keywords.invite)
  portList = padded(keywords.port)
  mageList = padded(keywords.mage)
  purposeList = padded(keywords.purpose)
  -- a port or mage word alone must not count as its own buy word
  local notBuy = {}
  for _, words in ipairs({ keywords.port, keywords.mage }) do
    for _, w in ipairs(words) do notBuy[w] = true end
  end
  buyList = {}
  for _, words in ipairs({ keywords.intent, extraIntent }) do
    for _, w in ipairs(words) do
      if not notBuy[lower(w)] then buyList[#buyList + 1] = " " .. lower(w) .. " " end
    end
  end
  refusalList, refusalPrefixList = {}, {}
  for _, group in ipairs(keywords.refusal) do
    for _, prefix in ipairs(group.prefix) do
      refusalPrefixList[#refusalPrefixList + 1] = " " .. prefix .. " "
      for _, link in ipairs(group.link) do
        local head = link == "" and prefix or (prefix .. " " .. link)
        for _, noun in ipairs(group.noun) do
          refusalList[#refusalList + 1] = " " .. head .. " " .. noun .. " "
        end
      end
    end
  end
  placeList = {}
  for _, d in ipairs(destinations) do
    strong[d.key] = padded(keywords.dest[d.key].strong)
    weak[d.key] = padded(keywords.dest[d.key].weak)
    for _, w in ipairs(strong[d.key]) do placeList[#placeList + 1] = w end
  end
end

-- "wtb port to org pst" is a buyer, "ports to org, pst" a seller
function Matcher:Junk(text)
  local hit = hasAny(text, junkList)
  if hit then return hit end
  hit = hasAny(text, softJunkList)
  if hit and not hasAny(text, strongBuyList) then return hit end
end

function Matcher:Intent(text)
  return hasAny(text, intentList)
end

function Matcher:Invite(text)
  return hasAny(text, inviteList)
end

-- the full list has every prefix, link and noun combined; most whispers have no prefix at all
function Matcher:Refusal(text)
  if not hasAny(text, refusalPrefixList) then return end
  return hasAny(text, refusalList)
end

-- a mage word is vaguer than a port word: "LF mage for strat" or a question about the
-- trainer is no port request
function Matcher:Request(text)
  if not hasAny(text, buyList) then return end
  if hasAny(text, portList) then return true end
  if hasAny(text, mageList) and not hasAny(text, purposeList)
    and Words(text, MAX_MAGE_WORDS) <= MAX_MAGE_WORDS then
    return true
  end
end

-- a whisper like "port pls" or "portal?" asks as clearly as "inv"
function Matcher:PortRequest(text)
  if not hasAny(text, portList) then return end
  if hasAny(text, buyList) or Words(text, 1) == 1 then return true end
end

function Matcher:NamesPlace(text)
  return hasAny(text, placeList)
end

function Matcher:Destination(text, available)
  local weakHit
  for _, d in ipairs(destinations) do
    if available[d.key] then
      if hasAny(text, strong[d.key]) then return d end
      if not weakHit and hasAny(text, weak[d.key]) then weakHit = d end
    end
  end
  return weakHit
end

-- for updating a known destination: a weak word inside a sentence is just a word
function Matcher:ClearDestination(text, available)
  for _, d in ipairs(destinations) do
    if available[d.key] and hasAny(text, strong[d.key]) then return d end
  end
  -- Normalize pads and keeps spaces left by punctuation, so trim before comparing
  local core = " " .. text:match("^%s*(.-)%s*$") .. " "
  for _, d in ipairs(destinations) do
    if available[d.key] then
      for _, w in ipairs(weak[d.key]) do
        if core == w then return d end
      end
    end
  end
end

function Matcher:Service(text, available)
  for _, d in ipairs(destinations) do
    if d.service and available[d.key] and hasAny(text, strong[d.key]) then return d end
  end
end
