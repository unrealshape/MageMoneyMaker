local corpus = dofile(ROOT .. "/tests/corpus.lua")

local EVENT = {
  trade = "CHAT_MSG_CHANNEL", general = "CHAT_MSG_CHANNEL",
  say = "CHAT_MSG_SAY", yell = "CHAT_MSG_YELL", whisper = "CHAT_MSG_WHISPER",
}
local BOOT = {
  Horde = { faction = "Horde", known = { 11417, 11418, 11420, 10140 } },
  Alliance = { faction = "Alliance", known = { 10059, 11416, 11419, 10140 } },
}

-- Deviations from the labels that are accepted: [line number] = { text, what the addon does, why }.
-- A line that no longer deviates must be removed from here.
local ACCEPTED = {
  [63] = { "mage in org for a port to TB? 1g", "IGNORE",
    "no buy word and more than four words: a mage word with a port word is no request without one" },
  [130] = { "suche port nach df", "LIST",
    "df is no city word, so the buyer is only listed and the mage clicks" },
  [138] = { "hat ein mage was zu trinken für mich?", "IGNORE",
    "no buy word, only a mage word and a water word; one missed sale" },
  [216] = { "is there a mage online?", "IGNORE",
    "online is a soft junk word and a question is no strong buy word" },
  [221] = { "anyone know a mage that is online?", "IGNORE",
    "online is a soft junk word and a question is no strong buy word" },
  [223] = { "any mage for hire?", "IGNORE",
    "for hire is soft junk and any is no strong buy word" },
}

local function classify(line)
  local w = Wow.boot(BOOT[line.faction])
  local ns = MageMoneyMaker
  w:chat(assert(EVENT[line.channel], "unknown channel"), line.text, "Buyer")
  if #w.invites > 0 then
    local label, dest = ns.Buyers:Label("Buyer"), "?"
    for _, d in ipairs(ns.Destinations.list) do
      if ns.Buyers.DestLabel(d) == label then dest = d.key end
    end
    return "INVITE", dest
  end
  if ns.Requests:Count() > 0 then return "LIST" end
  return "IGNORE"
end

-- what the addon did, as the key of ACCEPTED values: "INVITE ORG", "LIST" or "IGNORE"
local function result(action, dest)
  return action == "INVITE" and (action .. " " .. dest) or action
end

local function expected(line)
  return line.expect == "INVITE" and ("INVITE " .. line.dest) or line.expect
end

local function run()
  local matrix, deviations = {}, {}
  for _, a in ipairs({ "INVITE", "LIST", "IGNORE" }) do
    matrix[a] = { INVITE = 0, LIST = 0, IGNORE = 0 }
  end
  for i, line in ipairs(corpus) do
    local action, dest = classify(line)
    matrix[line.expect][action] = matrix[line.expect][action] + 1
    local got = result(action, dest)
    if got ~= expected(line) then
      deviations[#deviations + 1] = { index = i, line = line, got = got }
    end
  end
  return matrix, deviations
end

local matrix, deviations

local function results()
  if not matrix then matrix, deviations = run() end
  return matrix, deviations
end

test("every corpus line is classified as labelled or is an accepted deviation", function()
  local _, devs = results()
  local problems = {}
  local seen = {}
  for _, dev in ipairs(devs) do
    local accepted = ACCEPTED[dev.index]
    seen[dev.index] = true
    if not accepted then
      problems[#problems + 1] = string.format("#%d %s | want %s got %s", dev.index, dev.line.text,
        expected(dev.line), dev.got)
    elseif accepted[1] ~= dev.line.text or accepted[2] ~= dev.got then
      problems[#problems + 1] = string.format("#%d accepted entry does not match: %s got %s",
        dev.index, dev.line.text, dev.got)
    end
  end
  for index, accepted in pairs(ACCEPTED) do
    if not seen[index] then
      problems[#problems + 1] = string.format("#%d is accepted but no longer deviates: %s", index, accepted[1])
    end
  end
  table.sort(problems)
  if #problems > 0 then error(#problems .. " problems\n" .. table.concat(problems, "\n"), 0) end
end)

test("every accepted deviation names a reason", function()
  for index, accepted in pairs(ACCEPTED) do
    ok(type(accepted[3]) == "string" and #accepted[3] > 10, "#" .. index .. " has no reason")
  end
end)

test("lines to ignore are almost never invited and listed lines never", function()
  local m = results()
  ok(m.IGNORE.INVITE <= 3, "ignored lines invited: " .. m.IGNORE.INVITE)
  eq(m.LIST.INVITE, 0)
end)

test("few buyers are missed and few deviations are accepted", function()
  local m = results()
  ok(m.INVITE.IGNORE <= 12, "invite lines ignored: " .. m.INVITE.IGNORE)
  local accepted = 0
  for _ in pairs(ACCEPTED) do accepted = accepted + 1 end
  ok(accepted <= 30, "accepted deviations: " .. accepted)
end)
