local ASK = "Which city do you need?"
local GREETING = "Hi Buyer! Portal to Orgrimmar: 1g. Please open trade once you're in the group."

local function whisper(w, msg, sender) w:chat("CHAT_MSG_WHISPER", msg, sender or "Buyer") end
local function channel(w, msg, sender) w:chat("CHAT_MSG_CHANNEL", msg, sender or "Buyer") end
local function M() return MageMoneyMaker.Matcher end
local function B() return MageMoneyMaker.Buyers end
local function R() return MageMoneyMaker.Requests end
local function norm(s) return MageMoneyMaker.Matcher.Normalize(s) end
local function lineWith(w, needle)
  for i = #w.printed, 1, -1 do
    if w.printed[i]:find(needle, 1, true) then return w.printed[i] end
  end
end
local function others(count)
  local members = {}
  for i = 1, count do members[i] = "Member" .. i end
  return members
end

test("invite words", function()
  Wow.boot()
  ok(M():Invite(norm("inv")))
  ok(M():Invite(norm("Invite pls!")))
  eq(M():Invite(norm("invoice")), nil)
end)

test("a request needs a port word and a separate buy word", function()
  Wow.boot()
  ok(M():Request(norm("LF mage")))
  ok(M():Request(norm("wtb portal")))
  ok(M():Request(norm("any port?")))
  eq(M():Request(norm("port")), nil)
  eq(M():Request(norm("wtb water")), nil)
end)

test("extra buy words count for requests", function()
  local w = Wow.boot()
  w:slash("kauf bitte")
  ok(M():Request(norm("bitte portal")))
end)

test("a place is named regardless of faction, weak words do not count", function()
  Wow.boot()
  ok(M():NamesPlace(norm("lf port sw")))
  ok(M():NamesPlace(norm("wtb water")))
  eq(M():NamesPlace(norm("lf port if anyone")), nil)
end)
