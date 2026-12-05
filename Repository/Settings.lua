local _, ns = ...

local Settings = {}
ns.Settings = Settings

Settings.defaults = {
  enabled    = true,
  dest       = {},     -- nil = automatic, true/false = manual
  channels   = { CHANNEL = true, SAY = true, YELL = true, WHISPER = true },
  whisperLoose = true,
  cooldown   = 60,
  autoRaid   = false,
  joinSound  = true,
  portalPrice = "1g",     -- a plain number is read as gold
  waterPrice  = "20s",
  whisperPrice = true,
  sendBye    = true,
  greetText  = "Hi {name}! {angebot}. Please open trade once you're in the group.",
  byeText    = "Thanks {name}, have a safe trip!",
  german     = false,
  extraJunk  = {},
  extraIntent = {},
  debug      = false,
  barShown   = true,
  scale      = 100,
}

Settings.SCALE_MIN, Settings.SCALE_MAX, Settings.SCALE_STEP = 70, 130, 5

-- percent value on the slider grid; NaN is the only value unequal to itself
function Settings.SnapScale(value)
  if type(value) ~= "number" or value ~= value then return Settings.defaults.scale end
  local step = Settings.SCALE_STEP
  local snapped = math.floor(value / step + 0.5) * step
  return math.max(Settings.SCALE_MIN, math.min(Settings.SCALE_MAX, snapped))
end

local function TableOr(v) return type(v) == "table" and v or {} end

local function CopyDefaults(src, dst)
  for k, v in pairs(src) do
    if type(v) == "table" then
      if type(dst[k]) ~= "table" then dst[k] = {} end
      CopyDefaults(v, dst[k])
    elseif dst[k] == nil then
      dst[k] = v
    end
  end
end

-- saved variables may come from an older version or a manual edit
local function Sanitize(s)
  for k, default in pairs(Settings.defaults) do
    if s[k] ~= nil and type(s[k]) ~= type(default) then s[k] = nil end
  end
  -- NaN fails this comparison too
  if s.cooldown and not (s.cooldown >= 0) then s.cooldown = nil end
  if s.scale ~= nil then s.scale = Settings.SnapScale(s.scale) end
  for _, key in ipairs({ "dest", "channels" }) do
    for k, v in pairs(s[key] or {}) do
      if type(v) ~= "boolean" then s[key][k] = nil end
    end
  end
  for _, key in ipairs({ "extraJunk", "extraIntent" }) do
    local words = {}
    for _, v in pairs(s[key] or {}) do
      if type(v) == "string" then words[#words + 1] = v end
    end
    s[key] = words
  end
  for _, key in ipairs({ "pos", "barPos" }) do
    local p = s[key]
    if not (type(p) == "table" and type(p[1]) == "string" and type(p[2]) == "string"
      and type(p[3]) == "number" and type(p[4]) == "number") then
      s[key] = nil
    end
  end
end

function Settings:Load()
  MageMoneyMakerDB = TableOr(MageMoneyMakerDB)
  MageMoneyMakerDB.settings = TableOr(MageMoneyMakerDB.settings)
  local s = MageMoneyMakerDB.settings
  Sanitize(s)
  CopyDefaults(self.defaults, s)
  if not s.destAuto then
    -- migration from 1.0.0: drop the old "everything on" values
    wipe(s.dest)
    s.destAuto = true
  end
  self.db = s
end
