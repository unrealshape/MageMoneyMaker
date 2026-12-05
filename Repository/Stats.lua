local _, ns = ...

local Stats = {}
ns.Stats = Stats

local function Today() return date("%Y-%m-%d") end

local function NewBucket() return { income = 0, spent = 0, trades = 0, portals = 0, runesBought = 0 } end

local function TableOr(v) return type(v) == "table" and v or {} end

local function FixCounters(bucket)
  for k in pairs(NewBucket()) do
    if type(bucket[k]) ~= "number" then bucket[k] = 0 end
  end
end

local session = NewBucket()

local function Changed()
  if Stats.onChange then ns.Safe(Stats.onChange) end
end

function Stats:Load()
  local db = MageMoneyMakerDB
  db.stats = TableOr(db.stats)
  local stats = db.stats
  stats.total, stats.days = TableOr(stats.total), TableOr(stats.days)
  FixCounters(stats.total)
  for _, day in pairs(stats.days) do
    if type(day) == "table" then FixCounters(day) end
  end
end

function Stats:Bucket(which)
  if which == "session" then return session end
  local st = MageMoneyMakerDB.stats
  if which == "total" then return st.total end
  local d = Today()
  if type(st.days[d]) ~= "table" then st.days[d] = NewBucket() end
  return st.days[d]
end

function Stats:Add(field, amount)
  amount = amount or 1
  for _, b in ipairs({ session, self:Bucket("today"), self:Bucket("total") }) do
    b[field] = (b[field] or 0) + amount
  end
  Changed()
end

function Stats:ResetSession()
  session = NewBucket()
  Changed()
end
