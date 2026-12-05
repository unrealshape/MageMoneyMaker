test("matcher runs without the game API", function()
  local ns, env = {}, { string = string, table = table, ipairs = ipairs, pairs = pairs, type = type }
  for _, path in ipairs({ "Data/Destinations.lua", "Data/Keywords.lua", "Service/Matcher.lua" }) do
    setfenv(assert(loadfile(ROOT .. "/" .. path)), env)("MageMoneyMaker", ns)
  end
  ns.Matcher:Rebuild({}, {})
  local text = ns.Matcher.Normalize("WTB Port->Org!!")
  ok(text:find(" org ", 1, true))
  eq(ns.Matcher:Intent(text), " wtb ")
  eq(ns.Matcher:Destination(text, { ORG = true }).key, "ORG")
  eq(ns.Matcher:Destination(text, {}), nil)
end)

test("toc lists the layers bottom-up", function()
  local ranks = { Data = 1, Repository = 2, Service = 3, Controller = 4, UI = 5 }
  local highest = 0
  for _, path in ipairs(Wow.tocFiles(ROOT)) do
    local folder = path:match("^([^/]+)/")
    if folder then
      local rank = ranks[folder]
      ok(rank, "unknown layer " .. folder)
      ok(rank >= highest, path .. " is listed above its layer")
      highest = rank
    end
  end
end)
