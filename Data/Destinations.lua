local _, ns = ...

ns.Destinations = {
  list = {
    { key = "SW",   faction = "Alliance", name = "Sturmwind",     en = "Stormwind",     portal = 10059 },
    { key = "IF",   faction = "Alliance", name = "Eisenschmiede", en = "Ironforge",     portal = 11416 },
    { key = "DARN", faction = "Alliance", name = "Darnassus",     en = "Darnassus",     portal = 11419 },
    { key = "ORG",  faction = "Horde",    name = "Orgrimmar",     en = "Orgrimmar",     portal = 11417 },
    { key = "UC",   faction = "Horde",    name = "Unterstadt",    en = "Undercity",     portal = 11418 },
    { key = "TB",   faction = "Horde",    name = "Donnerfels",    en = "Thunder Bluff", portal = 11420 },
    -- water works for both factions and counts as learned with any rank
    { key = "WATER", service = true, name = "Wasser (Verkauf)", en = "Water",
      spells = { 5504, 5505, 5506, 6127, 10138, 10139, 10140 } },
  },
  runes = { portal = 17032, teleport = 17031 },
}
