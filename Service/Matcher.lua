local _, ns = ...

local Matcher = {}
ns.Matcher = Matcher

local find, lower, gsub = string.find, string.lower, string.gsub
local destinations, keywords = ns.Destinations.list, ns.Keywords

-- prebuilt so the chat handler allocates nothing
local intentList, junkList, strong, weak = {}, {}, {}, {}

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
  for _, d in ipairs(destinations) do
    strong[d.key] = padded(keywords.dest[d.key].strong)
    weak[d.key] = padded(keywords.dest[d.key].weak)
  end
end

function Matcher:Junk(text)
  return hasAny(text, junkList)
end

function Matcher:Intent(text)
  return hasAny(text, intentList)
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

function Matcher:Service(text, available)
  for _, d in ipairs(destinations) do
    if d.service and available[d.key] and hasAny(text, strong[d.key]) then return d end
  end
end
