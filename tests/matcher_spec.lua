local ALL = { SW = true, IF = true, DARN = true, ORG = true, UC = true, TB = true, WATER = true }

local M = setmetatable({ Normalize = function(s) return MageMoneyMaker.Matcher.Normalize(s) end },
  { __call = function() return MageMoneyMaker.Matcher end })

-- action, destination key, reason for a public message; whisper and loose are optional
local function cl(msg, whisper, loose, available)
  local action, d, why = M():Classify(M.Normalize(msg), whisper or false, loose or false, available or ALL)
  return action, d and d.key or nil, why
end

local function invites(msg, key, whisper, loose, available)
  local action, d = cl(msg, whisper, loose, available)
  eq({ action, d }, { "invite", key }, msg)
end

local function lists(msg, key, whisper, loose, available)
  local action, d = cl(msg, whisper, loose, available)
  eq({ action, d }, { "list", key }, msg)
end

local function ignores(msg, whisper, loose, available)
  local action, _, why = cl(msg, whisper, loose, available)
  eq(action, nil, msg)
  ok(type(why) == "string", msg .. ": no reason")
end

-- rule 1
test("normalize lower-cases umlauts", function()
  Wow.boot()
  eq(MageMoneyMaker.Matcher.Normalize("ÄÖÜ Städte"), " äöü städte ")
end)

test("normalize turns arrows into to and @ into at", function()
  Wow.boot()
  local n = MageMoneyMaker.Matcher.Normalize
  eq(n("uc->org"), " uc to org ")
  eq(n("uc=>org"), " uc to org ")
  eq(n("uc>org"), " uc to org ")
  eq(n("water @ bank"), " water at bank ")
end)

test("normalize keeps spell links and conjured items only", function()
  Wow.boot()
  -- the padding may double at the ends, so compare trimmed
  local function n(s) return (MageMoneyMaker.Matcher.Normalize(s):gsub("^%s+", " "):gsub("%s+$", " ")) end
  eq(n("wtb |cff71d5ff|Hspell:11417|h[Portal: Orgrimmar]|h|r"), " wtb portal orgrimmar ")
  eq(n("|cffffffff|Hitem:8079::::|h[Conjured Crystal Water]|h|r x4"), " conjured crystal water x4 ")
  eq(n("wtb |cffffffff|Hitem:7080::::|h[Essence of Water]|h|r"), " wtb ")
  eq(n("|cffffff00|Hquest:5092:58|h[Clear the Way]|h|r help"), " help ")
end)

-- rule 2
test("a service word and a destination with buying intent invite", function()
  Wow.boot()
  invites("wtb port to org", "ORG")
  invites("any mage that can port me to uc", "UC")
end)

test("a tight message of buy words, fillers and one city invites", function()
  Wow.boot()
  invites("wtb org", "ORG")
  invites("org pls", "ORG")
  invites("lf sw", "SW")
  invites("how much for org?", "ORG")
end)

test("in, at and from are no fillers and a bare city is no request", function()
  Wow.boot()
  ignores("wtb in org")
  ignores("org")
  ignores("need enchanter org pls")
  ignores("wtb at org bank")
end)

-- rule 3
test("a port word alone is intent only in short messages", function()
  Wow.boot()
  invites("port org?", "ORG")
  invites("port to uc pls", "UC")
end)

test("a long message with a port word needs a real buy word", function()
  Wow.boot()
  ignores("port to org is so expensive these days lol")
  invites("can someone port me to org when i am done", "ORG")
  ignores("port")
end)

-- rule 4
test("a city after a direction word wins over a location", function()
  Wow.boot()
  invites("wtb port from UC to TB", "TB")
  invites("can a mage port me to UC? im at the org zep tower", "UC")
  invites("Suche Port in die Unterstadt", "UC")
  invites("suche mage für port von og nach uc", "UC")
end)

test("a location city is no destination", function()
  Wow.boot()
  lists("wtb port, im in tb", nil)
  lists("LF mage in Org for port", nil)
  ignores("anyone in UC with Crusader enchant?")
end)

test("a water word beats a location city", function()
  Wow.boot()
  invites("wtb water in UC", "WATER")
  invites("LF mage for food/water in org", "WATER")
end)

test("a whisper with a location and a port word invites without destination", function()
  Wow.boot()
  invites("inv pls, im in org", nil, true, true)
  invites("port pls, im in org", nil, true, true)
end)

-- rule 5
test("weak city words count after a direction word or in a tight message", function()
  Wow.boot()
  invites("wtb port to og", "ORG")
  invites("og port pls", "ORG")
  invites("lf port 2 if", "IF")
  invites("suche magier für port nach if", "IF")
end)

test("weak city words are ignored elsewhere and df is no city", function()
  Wow.boot()
  lists("need a port if any mage is around", nil)
  invites("LF port to SW, if anyone can", "SW")
  lists("suche port nach df", nil)
end)

-- rule 6
test("two cities without a direction marker go to the request list", function()
  Wow.boot()
  lists("wtb port org uc", nil)
  invites("wtb port to org or uc", "ORG")
end)

test("three cities are another seller's advert", function()
  Wow.boot()
  ignores("wtb port org uc tb")
  ignores("need a port? Org, UC, TB - 1g")
end)

-- rule 7
test("seller words are soft junk and strong buy words override them", function()
  Wow.boot()
  ignores("port to org 1g service")
  ignores("Ports to Org, 1g each")
  ignores("Port to UC up at bank, hop in (tips welcome)")
  invites("wtb port to org, service pls", "ORG")
  invites("WTB port to Org, good tips", "ORG")
  invites("Suche Port nach OG, biete 1g", "ORG")
end)

test("anyone need is an offer, not a strong buy word", function()
  Wow.boot()
  ignores("Anyone need a port to Org? Leaving in 2 min, 1g")
end)

test("sell and selling are junk unless a question word is near", function()
  Wow.boot()
  ignores("selling ports to org")
  ignores("Mage verkauft Wasser, 20s der Stack")
  invites("anyone selling ports to org?", "ORG")
  invites("do you sell water?", "WATER")
  invites("verkauft jemand wasser?", "WATER")
end)

test("tips, work and hire words are soft junk", function()
  Wow.boot()
  ignores("Mage LFW, ports to org")
  ignores("any mage for hire? port to org")
  invites("LF mage port UC, tips!", "UC")
end)

test("whisper me phrases are overridden by plain buy words", function()
  Wow.boot()
  ignores("ports to org, pst")
  invites("need port org pst", "ORG")
  invites("port org pls, w me", "ORG")
  invites("can you port me to org? whisper me", "ORG")
  ignores("PORTAL NACH OG ODER UC? FLÜSTER MICH AN!")
end)

-- rule 8
test("thanks followed by for is ignored from every source", function()
  Wow.boot()
  ignores("thx for the port to org")
  ignores("danke fürs wasser")
  ignores("ty for the port to org", false)
  ignores("thanks for the port", true, true)
  invites("org pls, thanks!", "ORG", true, true)
  invites("thanks in advance for a port to org", "ORG", true, true)
end)

test("done markers are ignored", function()
  Wow.boot()
  ignores("nvm, found a port to org")
  ignores("got my port to org, thanks Mage!")
  ignores("no longer need the port to uc, thx")
  invites("wtb port to org", "ORG")
end)

-- rule 9
test("new buy words count", function()
  Wow.boot()
  invites("can someone port me to org", "ORG")
  invites("is there a mage who can port to uc", "UC")
  invites("kann mich ein Mage nach OG porten?", "ORG")
  invites("jemand da der mich nach donnerfels porten kann?", "TB")
  invites("paying 3g for port to tb right now", "TB")
  invites("wie viel kostet ein port nach uc?", "UC")
  lists("gibt es hier einen mage der ports macht?", nil)
end)

test("new port, mage, invite and water words count", function()
  Wow.boot()
  invites("wtb portale nach uc", "UC")
  invites("suche magier für porting to org", "ORG")
  invites("einladen bitte", nil, true, true)
  invites("hat jemand was zu trinken", "WATER", true, true)
  invites("wtb tp to org", "ORG")
end)

test("city misspellings are recognized", function()
  Wow.boot()
  invites("wtb port to ogrimmar", "ORG")
  invites("wtb port to under city", "UC")
  invites("wtb port to thunderbluf", "TB")
  invites("wtb port to iron forge", "IF")
  invites("wtb port to stromwind", "SW")
end)

-- rule 10
test("summons without a port word are ignored", function()
  Wow.boot()
  ignores("LF summon to Org, paying 2g")
  ignores("suche hexer für summon nach og")
  invites("wtb port or summon to org", "ORG")
end)

test("water compounds are ignored", function()
  Wow.boot()
  ignores("WTB Essence of Water x5")
  ignores("need water breathing potion for BFD")
  ignores("selling Globe of Water 3g")
  invites("wtb conjured water, 10 stacks", "WATER")
end)

test("other places are ignored", function()
  Wow.boot()
  ignores("any mage port to booty bay?")
  ignores("wtb port to gadgetzan")
  ignores("can you port to ratchet?", true, true)
  ignores("wtb port to light's hope chapel")
end)

-- rule 11
test("a mage request without a purpose goes to the list", function()
  Wow.boot()
  lists("LF mage", nil)
  lists("need a mage real quick please", nil)
  lists("any mage in org?", nil)
end)

test("a mage wanted for a purpose or in a long sentence is ignored", function()
  Wow.boot()
  ignores("LF mage for strat")
  ignores("need mage MC")
  ignores("LF mage 4 UBRS")
  ignores("anyone know where the mage trainer is in org?")
  ignores("need a mage real quick for something please")
  lists("strat is done, lf mage", nil)
end)

-- rule 12
test("a destination answer may carry fillers around a weak word", function()
  Wow.boot()
  local n = MageMoneyMaker.Matcher.Normalize
  eq(M():ClearDestination(n("og pls"), ALL).key, "ORG")
  eq(M():ClearDestination(n("to og"), ALL).key, "ORG")
  eq(M():ClearDestination(n("og"), ALL).key, "ORG")
  eq(M():ClearDestination(n("og is far away"), ALL), nil)
end)

-- rule 13
test("a loose whisper needs no buy word", function()
  Wow.boot()
  invites("org", "ORG", true, true)
  invites("price for org?", "ORG", true, true)
  invites("inv", nil, true, true)
  invites("water", "WATER", true, true)
  ignores("org", true, false)
end)

test("a loose whisper still ignores locations, junk and thanks", function()
  Wow.boot()
  ignores("are you in org?", true, true)
  ignores("wanna do UBRS later? meet in org", true, true)
  ignores("wts port org", true, true)
  ignores("thanks for the water", true, true)
  ignores("hello, are you busy?", true, true)
end)

test("a city that is not available is ignored", function()
  Wow.boot()
  ignores("wtb port to org", false, false, { SW = true, IF = true, DARN = true, WATER = true })
  ignores("inv sw", true, true, { ORG = true, UC = true, TB = true, WATER = true })
end)

-- Inviter wiring
test("a clear request is invited and an unclear one listed", function()
  local w = Wow.boot()
  w:chat("CHAT_MSG_CHANNEL", "wtb port to org", "Ann")
  w:chat("CHAT_MSG_CHANNEL", "LF mage", "Bob")
  eq(w.invites, { "Ann" })
  eq(MageMoneyMaker.Requests:Count(), 1)
  eq(MageMoneyMaker.Requests:List()[1].name, "Bob")
end)

test("a listed request without a destination keeps none", function()
  local w = Wow.boot()
  w:chat("CHAT_MSG_CHANNEL", "wtb port org uc", "Ann")
  eq(#w.invites, 0)
  eq(MageMoneyMaker.Requests:Dest("Ann"), nil)
  eq(MageMoneyMaker.Requests:Count(), 1)
end)

test("debug names the reason of an ignored message", function()
  local w = Wow.boot()
  w:slash("debug")
  w:chat("CHAT_MSG_CHANNEL", "WTS port org", "Ann")
  has(w.printed[#w.printed], "ignoriert (Junk ' wts '):")
  w:chat("CHAT_MSG_CHANNEL", "thx for the port to org", "Bob")
  has(w.printed[#w.printed], "ignoriert (")
end)
