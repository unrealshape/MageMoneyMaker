local _, ns = ...

ns.Keywords = {
  intent = {
    "wtb", "lf", "lfp", "need", "needs", "ned", "port", "ports", "portal", "portals", "prt",
    "mage", "mages", "inv", "invite", "buy", "buying", "any", "anyone", "looking",
    "suche", "brauche", "kaufe", "pls", "plz", "please", "bitte",
  },
  invite = { "inv", "invite" },
  port = { "port", "ports", "portal", "portals", "prt" },
  mage = { "mage", "mages" },
  -- "LF mage for strat": a mage wanted for something other than a port
  purpose = { "for", "für" },
  junk = {
    "wts", "selling", "sell", "verkaufe", "offering",
    "guild", "gilde", "recruit", "recruiting", "tank", "healer", "heal", "dps",
    "lfm", "lfg", "all cities", "alle städte", "tips", "trinkgeld", "boost",
    "vk", "lfw", "lf work", "for hire",
    -- closing phrase of the default greeting, so another copy of this addon is not triggered
    "open trade",
  },
  -- sellers ask for whispers, but so do buyers: these count only without a strong buy word
  softJunk = { "whisper", "pst", "w me", "flüster", "flüstere", "flüstert" },
  strongBuy = { "wtb", "buying", "buy", "lf", "lfp", "looking", "suche", "brauche", "kaufe" },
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
