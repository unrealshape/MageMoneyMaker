local _, ns = ...

ns.Keywords = {
  intent = {
    "wtb", "lf", "lfp", "need", "needs", "ned", "port", "ports", "portal", "portals", "prt",
    "mage", "mages", "inv", "invite", "buy", "buying", "any", "anyone", "looking",
    "suche", "brauche", "pls", "plz",
  },
  invite = { "inv", "invite" },
  request = { "port", "ports", "portal", "portals", "prt", "mage", "mages" },
  junk = {
    "wts", "selling", "sell", "verkaufe", "offering", "whisper", "pst", "w me",
    "guild", "gilde", "recruit", "recruiting", "tank", "healer", "heal", "dps",
    "lfm", "lfg", "all cities", "alle städte", "tips", "trinkgeld", "boost",
  },
  -- weak keywords are ambiguous: they count only when no strong keyword matched
  dest = {
    SW    = { strong = { "sw", "stormwind", "sturmwind", "storm", "stw" }, weak = {} },
    IF    = { strong = { "ironforge", "eisenschmiede", "ifo", "iforge" }, weak = { "if", "ei" } },
    DARN  = { strong = { "darn", "darna", "darnassus", "darnasus", "darnas" }, weak = {} },
    ORG   = { strong = { "org", "orgri", "orgrimmar", "orgrimar", "orgr" }, weak = { "og" } },
    UC    = { strong = { "uc", "undercity", "unterstadt" }, weak = {} },
    TB    = { strong = { "tb", "thunderbluff", "thunder bluff", "donnerfels", "bluff" }, weak = {} },
    WATER = { strong = { "water", "waters", "wasser", "drink", "drinks", "h2o", "watter", "wata", "wtr" }, weak = {} },
  },
}
