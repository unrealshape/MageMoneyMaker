local _, ns = ...

local Matcher = {}
ns.Matcher = Matcher

local find, lower, gsub, sub = string.find, string.lower, string.gsub, string.sub
local destinations, keywords = ns.Destinations.list, ns.Keywords

-- longer sentences that only mention a mage are chat about something else
local MAX_MAGE_WORDS = 6
-- a request is short; anything longer is no buyer
local MAX_TOKENS = 48

-- how a city stands in the message: after to/nach, unmarked, or as the buyer's own location
local DIR, PLAIN, LOC = 3, 2, 1

local REASON = {
  long = "zu lang",
  empty = "leer",
  nothing = "weder Ziel noch Dienst",
  refusal = "Dank/Absage",
  place = "anderer Ort",
  compound = "Wasser-Begriff",
  done = "erledigt",
  thanks = "Dank",
  summon = "Beschwörung",
  many = "mehrere Ziele (Werbung)",
  unavailable = "Ziel nicht verfügbar",
  unclear = "kein klarer Wunsch",
  location = "nur Standort",
}

-- prebuilt so the chat handler allocates nothing
local intentList, junkList, strong, weak = {}, {}, {}, {}
local inviteList, buyList, placeList, refusalList = {}, {}, {}, {}
local portList, refusalPrefixList = {}, {}
local softJunkList, strongBuyList, mageList, purposeList = {}, {}, {}, {}
local sellList, questionList, whisperMeList, whisperOverrideList = {}, {}, {}, {}
local thanksList, thanksLinkList, advanceList, doneList = {}, {}, {}, {}
local summonList, elsewhereList, compoundList = {}, {}, {}
local multiFrom, multiTo = {}, {}
local cityOf, weakOf = {}, {}
local waterSet, portSet, mageSet, inviteSet, buySet, fillerSet = {}, {}, {}, {}, {}, {}
local dirSet, locSet, articleSet = {}, {}, {}
local waterIndex

-- scratch space of Classify, reused for every message
local tok, roleOf = {}, {}

local function padded(...)
  local list = {}
  for _, words in ipairs({ ... }) do
    for _, w in ipairs(words) do list[#list + 1] = " " .. lower(w) .. " " end
  end
  return list
end

-- single words only: phrases are found in the text, words in the token list
local function wordSet(...)
  local set = {}
  for _, words in ipairs({ ... }) do
    for _, w in ipairs(words) do
      w = lower(w)
      if not find(w, " ", 1, true) then set[w] = true end
    end
  end
  return set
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

-- fills tok and returns the word count, MAX_TOKENS + 1 for a longer message
local function Tokenize(text)
  local n, pos = 0, 1
  while true do
    local s, e = find(text, "%S+", pos)
    if not s then return n end
    if n >= MAX_TOKENS then return n + 1 end
    n = n + 1
    tok[n] = sub(text, s, e)
    pos = e + 1
  end
end

-- the name of a conjured item says what is wanted, other item names would cause false hits
local function KeepConjured(name)
  if find(name, "conjured", 1, true) then return " " .. name .. " " end
  return " "
end

function Matcher.Normalize(msg)
  msg = lower(msg)
  if find(msg, "\195", 1, true) then
    msg = gsub(msg, "\195\132", "\195\164")
    msg = gsub(msg, "\195\150", "\195\182")
    msg = gsub(msg, "\195\156", "\195\188")
  end
  msg = gsub(msg, "|c%x%x%x%x%x%x%x%x", "")
  msg = gsub(msg, "|r", " ")
  -- only spell links say what is wanted; item or quest names would cause false hits
  msg = gsub(msg, "|hspell:.-|h(.-)|h", " %1 ")
  msg = gsub(msg, "|hitem:.-|h(.-)|h", KeepConjured)
  msg = gsub(msg, "|h.-|h.-|h", " ")
  -- guild tags and raid icons are no words of the request; arrows must survive the tag pattern
  msg = gsub(msg, "<[^<>=%-]*>", " ")
  msg = gsub(msg, "{%w-}", " ")
  msg = gsub(msg, "[%-=]?>", " to ")
  msg = gsub(msg, "@", " at ")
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
  sellList = padded(keywords.sellJunk)
  questionList = padded(keywords.question)
  whisperMeList = padded(keywords.whisperMe)
  whisperOverrideList = padded(keywords.whisperOverride, keywords.strongBuy)
  thanksList = padded(keywords.thanks)
  thanksLinkList = padded(keywords.thanksLink)
  advanceList = padded(keywords.advance)
  doneList = padded(keywords.done)
  summonList = padded(keywords.summon)
  elsewhereList = padded(keywords.elsewhere)
  compoundList = padded(keywords.waterCompound)
  portSet = wordSet(keywords.port)
  mageSet = wordSet(keywords.mage)
  inviteSet = wordSet(keywords.invite)
  fillerSet = wordSet(keywords.filler)
  dirSet = wordSet(keywords.direction)
  locSet = wordSet(keywords.location)
  articleSet = wordSet(keywords.article)
  -- a port or mage word alone must not count as its own buy word
  local notBuy = {}
  for _, words in ipairs({ keywords.port, keywords.mage }) do
    for _, w in ipairs(words) do notBuy[w] = true end
  end
  buyList = {}
  local buyWords = {}
  for _, words in ipairs({ keywords.intent, extraIntent }) do
    for _, w in ipairs(words) do
      if not notBuy[lower(w)] then
        buyList[#buyList + 1] = " " .. lower(w) .. " "
        buyWords[#buyWords + 1] = w
      end
    end
  end
  buySet = wordSet(buyWords)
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
  placeList, multiFrom, multiTo, cityOf, weakOf = {}, {}, {}, {}, {}
  for index, d in ipairs(destinations) do
    local words = keywords.dest[d.key]
    strong[d.key] = padded(words.strong)
    weak[d.key] = padded(words.weak)
    for _, w in ipairs(strong[d.key]) do placeList[#placeList + 1] = w end
    if d.service then
      waterIndex = index
      waterSet = wordSet(words.strong)
    else
      for _, w in ipairs(words.strong) do
        w = lower(w)
        if find(w, " ", 1, true) then
          -- a city of two words becomes one token
          local joined = (gsub(w, " ", "_"))
          multiFrom[#multiFrom + 1] = " " .. w .. " "
          multiTo[#multiTo + 1] = " " .. joined .. " "
          cityOf[joined] = index
        else
          cityOf[w] = index
        end
      end
      for _, w in ipairs(words.weak) do weakOf[lower(w)] = index end
    end
  end
end

-- an offer word counts unless an override word is left; strip drops the offer word first, so
-- that "anyone need a port" does not count as the strong buy word "need"
local function Offer(text, words, overrides, strip)
  for i = 1, #words do
    local word = words[i]
    local s, e = find(text, word, 1, true)
    if s then
      local rest = strip and (sub(text, 1, s) .. sub(text, e)) or text
      if not hasAny(rest, overrides) then return word end
    end
  end
end

-- "wtb port to org pst" is a buyer, "ports to org, pst" a seller
function Matcher:Junk(text)
  local hit = hasAny(text, junkList)
  if hit then return hit end
  return Offer(text, softJunkList, strongBuyList, true)
    or Offer(text, sellList, questionList, false)
    or Offer(text, whisperMeList, whisperOverrideList, false)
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
  -- a weak word counts when only filler words stand around it: "og pls", "to og"
  local n = Tokenize(text)
  if n == 0 or n > MAX_TOKENS then return end
  local found
  for i = 1, n do
    local w = tok[i]
    local index = weakOf[w]
    if index and not found and available[destinations[index].key] then
      found = destinations[index]
    elseif not fillerSet[w] then
      return
    end
  end
  return found
end

function Matcher:Service(text, available)
  for _, d in ipairs(destinations) do
    if d.service and available[d.key] and hasAny(text, strong[d.key]) then return d end
  end
end

-- the city word that stands in front of i: "to", "nach" and "2" name the destination, "in" and
-- "at" the buyer's own place; "in die Unterstadt" is German for "to"
local function CityRole(i)
  local j = i - 1
  local p = tok[j]
  local article
  if p and articleSet[p] then
    article = p
    j = j - 1
    p = tok[j]
  end
  if p then
    if dirSet[p] then return DIR end
    if locSet[p] then
      if p == "in" and (article == "die" or article == "den") then return DIR end
      return LOC
    end
  end
  return PLAIN
end

local function PurposeAfterMage(text)
  for i = 1, #mageList do
    local s = find(text, mageList[i], 1, true)
    if s then
      for j = 1, #purposeList do
        if find(text, purposeList[j], s, true) then return true end
      end
    end
  end
  return false
end

-- A message decides one of three things: invite (destination may be nil, then the buyer is asked),
-- list (the mage decides with a click) or nil (reason says why, the matched word comes fourth).
-- text is normalized; loose is the whisper setting that needs no buy word.
function Matcher:Classify(text, whisper, loose, available)
  for i = 1, #multiFrom do
    if find(text, multiFrom[i], 1, true) then text = gsub(text, multiFrom[i], multiTo[i]) end
  end
  local n = Tokenize(text)
  if n > MAX_TOKENS then return nil, nil, REASON.long end
  if n == 0 then return nil, nil, REASON.empty end

  local hasCity, water, port, mage, invite = false, false, false, false, false
  for i = 1, n do
    local w = tok[i]
    if cityOf[w] or weakOf[w] then hasCity = true end
    if waterSet[w] then water = true end
    if portSet[w] then port = true end
    if mageSet[w] then mage = true end
    if inviteSet[w] then invite = true end
  end
  if not (hasCity or water or port or mage or invite) then return nil, nil, REASON.nothing end

  local hit = self:Junk(text)
  if hit then return nil, nil, "Junk", hit end
  if whisper and self:Refusal(text) then return nil, nil, REASON.refusal end
  if hasAny(text, elsewhereList) then return nil, nil, REASON.place end
  if water and hasAny(text, compoundList) then return nil, nil, REASON.compound end
  if hasAny(text, doneList) then return nil, nil, REASON.done end
  local thanks = hasAny(text, thanksList)
  if thanks and not hasAny(text, advanceList) then
    local from = find(text, thanks, 1, true)
    for i = 1, #thanksLinkList do
      if find(text, thanksLinkList[i], from, true) then return nil, nil, REASON.thanks end
    end
  end
  if not port and hasAny(text, summonList) then return nil, nil, REASON.summon end

  local hasBuy = hasAny(text, buyList) ~= nil
  local looseWhisper = whisper and loose

  -- tight: only buy, port, mage and filler words around one city ("wtb org", "org pls")
  local tight, first = true, nil
  for i = 1, n do
    local w = tok[i]
    local index = cityOf[w] or weakOf[w]
    if index then
      if first and first ~= index then tight = false end
      first = index
    elseif not (fillerSet[w] or buySet[w] or portSet[w] or mageSet[w] or inviteSet[w]
      or find(w, "^x?%d+[gsc]?x?$")) then
      tight = false
    end
  end
  tight = tight and first ~= nil and (hasBuy or looseWhisper)

  local cities = 0
  for i = 1, #destinations do roleOf[i] = 0 end
  for i = 1, n do
    local w = tok[i]
    local index, role = cityOf[w], nil
    if index then
      role = CityRole(i)
    else
      index = weakOf[w]
      if index then
        if i > 1 and dirSet[tok[i - 1]] then role = DIR elseif tight then role = PLAIN end
      end
    end
    if role and role > roleOf[index] then
      if roleOf[index] == 0 then cities = cities + 1 end
      roleOf[index] = role
    end
  end
  if cities >= 3 then return nil, nil, REASON.many end

  local top, topRole, ties = nil, 0, 0
  for i = 1, #destinations do
    local role = roleOf[i]
    if role > topRole then
      top, topRole, ties = i, role, 1
    elseif role == topRole and role > 0 then
      ties = ties + 1
    end
  end

  -- "port org?" asks; so does a whispered "port", but "nice portal" does not
  local short = port and ((topRole >= PLAIN and n >= 2 and n <= 4) or (whisper and n == 1))
  local intent = hasBuy or short

  if topRole >= PLAIN then
    local wanted = looseWhisper or (intent and port) or (hasBuy and mage and topRole == DIR) or tight
    if wanted then
      if ties > 1 then return "list", nil, REASON.many end
      local d = destinations[top]
      if not available[d.key] then return nil, nil, REASON.unavailable end
      return "invite", d
    end
  end

  if water and (hasBuy or looseWhisper) then return "invite", destinations[waterIndex] end

  if whisper then
    if (port or invite) and intent then return "invite", nil end
    return nil, nil, topRole == LOC and REASON.location or REASON.unclear
  end
  if port and intent then return "list", nil end
  if mage and hasBuy and n <= MAX_MAGE_WORDS and not PurposeAfterMage(text) then return "list", nil end
  return nil, nil, topRole == LOC and REASON.location or REASON.unclear
end
