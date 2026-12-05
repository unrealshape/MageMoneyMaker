local _, ns = ...

ns.Keywords = {
  intent = {
    "wtb", "lf", "lfp", "need", "needs", "ned", "port", "ports", "portal", "portals", "prt",
    "mage", "mages", "inv", "invite", "buy", "buying", "any", "anyone", "looking",
    "suche", "brauche", "kaufe", "pls", "plz", "please", "bitte",
  },
  invite = { "inv", "invite" },
  port = { "port", "ports", "portal", "portals", "prt" },
  request = { "port", "ports", "portal", "portals", "prt", "mage", "mages" },
  junk = {
    "wts", "selling", "sell", "verkaufe", "offering", "whisper", "pst", "w me",
    "guild", "gilde", "recruit", "recruiting", "tank", "healer", "heal", "dps",
    "lfm", "lfg", "all cities", "alle städte", "tips", "trinkgeld", "boost",
    "vk", "flüster", "flüstere", "flüstert",
  },
  -- whispers that mention an invite or a service without asking for one: <prefix> <link> <noun>
  refusal = {
    {
      prefix = { "thanks", "thank you", "thank u", "thx", "ty", "tyvm", "danke", "dankeschön" },
      link = { "for", "for the", "for an", "for ur", "for your", "4", "4 the",
        "für", "für die", "für den", "für das", "für deine", "für deinen", "fürs" },
      noun = { "inv", "invite", "inviting", "einladung", "port", "ports", "portal", "portals",
        "water", "waters", "drink", "drinks", "wasser" },
    },
    {
      prefix = { "no", "not", "dont", "don t", "do not", "stop", "kein", "keine", "keinen", "nicht" },
      link = { "", "more", "mehr", "need to", "need an", "need" },
      noun = { "inv", "invite", "invites", "inviting", "inviten", "einladung", "einladen" },
    },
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
