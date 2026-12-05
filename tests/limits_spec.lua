local function whisper(w, msg, sender) w:chat("CHAT_MSG_WHISPER", msg, sender or "Buyer") end
local function channel(w, msg, sender) w:chat("CHAT_MSG_CHANNEL", msg, sender or "Buyer") end
local function system(w, msg) w:fire("CHAT_MSG_SYSTEM", msg) end
local function M() return MageMoneyMaker end
local function linesWith(w, needle)
  local n = 0
  for _, line in ipairs(w.printed) do
    if line:find(needle, 1, true) then n = n + 1 end
  end
  return n
end
local function declines(w, name) system(w, name .. " declines your group invitation.") end
local function grouped(w, name) system(w, name .. " is already in a group.") end
local function unknown(w, name) system(w, "Cannot find player '" .. name .. "'.") end

test("a buyer who declined is only listed for ten minutes", function()
  local w = Wow.boot()
  whisper(w, "wtb port org")
  declines(w, "Buyer")
  local sent = #w.sent
  eq(M().Requests:Count(), 0)
  whisper(w, "inv org")
  eq(M().Requests:Dest("Buyer").key, "ORG")
  w:advance(599)
  channel(w, "wtb port org")
  eq(w.invites, { "Buyer" })
  eq(#w.sent, sent)
  eq(M().Requests:Count(), 1)
  w:advance(1)
  channel(w, "wtb port org")
  eq(w.invites, { "Buyer", "Buyer" })
end)

test("a click still invites a buyer who declined", function()
  local w = Wow.boot()
  whisper(w, "wtb port org")
  declines(w, "Buyer")
  whisper(w, "inv")
  eq(M().Inviter:InviteRequest("Buyer"), "invited")
  eq(w.invites, { "Buyer", "Buyer" })
end)

test("the purge keeps a fresh decline", function()
  local w = Wow.boot()
  whisper(w, "wtb port org")
  declines(w, "Buyer")
  w:advance(300)
  M().Inviter:Purge()
  whisper(w, "wtb port org")
  eq(w.invites, { "Buyer" })
end)

test("a grouped buyer may bypass the cooldown once with an invite whisper", function()
  local w = Wow.boot()
  whisper(w, "wtb port org")
  grouped(w, "Buyer")
  whisper(w, "wtb port org")
  channel(w, "inv")
  whisper(w, "no inv pls")
  eq(w.invites, { "Buyer" })
  whisper(w, "inv")
  eq(w.invites, { "Buyer", "Buyer" })
  whisper(w, "no")
  w:advance(1)
  whisper(w, "inv org")
  eq(#w.invites, 2)
end)

test("a declined buyer gets no bypass", function()
  local w = Wow.boot()
  whisper(w, "wtb port org")
  declines(w, "Buyer")
  whisper(w, "inv")
  eq(w.invites, { "Buyer" })
end)

test("an unknown name frees the buyer and lists the wish", function()
  local w = Wow.boot()
  whisper(w, "wtb port org")
  unknown(w, "Buyer")
  eq(M().Buyers:Has("Buyer"), false)
  eq(M().Requests:Dest("Buyer").key, "ORG")
  eq(linesWith(w, "Buyer konnte nicht eingeladen werden - steht unter Anfragen."), 1)
  eq(linesWith(w, "Anfrage:"), 0)
  whisper(w, "wtb port org")
  eq(w.invites, { "Buyer", "Buyer" })
end)
