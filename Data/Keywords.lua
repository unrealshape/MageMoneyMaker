local _, ns = ...

ns.Keywords = {
  intent = {
    "wtb", "lf", "lfp", "need", "needs", "ned", "port", "ports", "portal", "portals", "prt",
    "mage", "mages", "inv", "invite", "buy", "buying", "any", "anyone", "looking",
    "suche", "brauche", "kaufe", "pls", "plz", "please", "bitte",
    "can", "could", "someone", "who", "how much", "is there", "do you", "can you", "jemand", "wer",
    "kann", "gesucht", "gibt es", "ist ein", "machst du", "zahle", "paying",
    "iso", "any1", "anybody", "whoever", "w t b", "brauch", "such", "möchte", "bräuchte",
    "wie viel", "wieviel", "was kostet", "einladen", "einladung", "price", "are you", "are u",
  },
  invite = { "inv", "invite", "einladen", "einladung" },
  port = {
    "port", "ports", "portal", "portals", "prt", "tp", "teleport", "teleports", "tele",
    "porten", "portale", "porting", "portet", "porte", "protal", "poral", "portl",
  },
  mage = { "mage", "mages", "magier" },
  -- "LF mage for strat": a mage wanted for something other than a port
  purpose = {
    "for", "für", "4", "strat", "scholo", "ubrs", "lbrs", "brd", "dm", "zg", "mc", "bwl", "aq", "aq20", "aq40",
    "naxx", "ony", "zf", "mara", "sm", "uld", "st", "wc", "sfk", "rfc", "rfk", "rfd", "bfd", "gnomer",
    "dire maul", "boost", "aoe", "farm", "dps", "raid", "group", "grp", "run", "runs", "gruppe", "guild", "gilde",
  },
  junk = {
    "wts", "verkaufe", "offering",
    "guild", "gilde", "recruit", "recruiting", "tank", "healer", "heiler", "heal", "dps",
    "lfm", "lf1m", "lf2m", "lf3m", "lfg", "all cities", "alle städte", "boost", "trainer",
    "vk", "lf work", "mage here",
    -- closing phrase of the default greeting, so another copy of this addon is not triggered
    "open trade",
  },
  -- seller words: a strong buy word overrides them
  softJunk = {
    "service", "shop", "open", "opening", "free", "cheap", "each", "fee", "orders", "trade me", "msg me",
    "hit me up", "come to", "is up", "click", "here", "online", "port you", "anyone need", "anybody need",
    "biete", "bietet", "gefällig", "anschreiben", "handeln", "steht", "öffne", "erwünscht",
    "möglich", "leaving", "flüstern", "anflüstern", "euch",
    "tips", "trinkgeld", "tg", "for hire", "lfw",
  },
  -- "selling" is an offer unless somebody asks for it
  sellJunk = { "sell", "selling", "verkauft" },
  question = {
    "any", "any1", "anyone", "anybody", "who", "do you", "do u", "are you", "are u", "sell me", "jemand", "wer",
  },
  -- sellers ask for whispers, but so do buyers
  whisperMe = { "whisper", "pst", "w me", "flüster", "flüstere", "flüstert" },
  whisperOverride = {
    "need", "pls", "plz", "please", "bitte", "any", "anyone", "can", "could", "kann",
  },
  strongBuy = {
    "wtb", "buying", "buy", "lf", "lfp", "looking", "suche", "brauche", "kaufe", "need", "needs", "ned",
    "iso", "brauch", "such", "bräuchte", "möchte", "zahle", "paying", "gesucht",
  },
  thanks = { "thx", "thanks", "thank you", "thank u", "ty", "tyvm", "danke", "dank", "merci" },
  thanksLink = { "for", "für", "fürs", "4" },
  -- "thanks in advance for a port" still asks
  advance = { "in advance" },
  done = {
    "got my", "got the", "got it", "found a", "found one", "ported", "nvm", "nevermind", "never mind",
    "no longer", "already", "anymore",
  },
  summon = { "summon", "summons", "summoning", "summ", "beschwörung" },
  -- places and items that make a message about something else
  elsewhere = {
    "booty bay", "gadgetzan", "moonglade", "theramore", "ratchet", "everlook", "light s hope", "lights hope",
    "silithus", "dalaran", "shattrath", "stonard", "karazhan", "winterspring",
  },
  waterCompound = {
    "essence of water", "water breathing", "water totem", "water elemental", "water walking", "holy water",
    "globe of water", "water shield", "elemental water",
  },
  -- words a tight message may hold besides buy words, port words and one city
  filler = {
    "pls", "plz", "please", "bitte", "thx", "ty", "thanks", "a", "an", "the", "me", "to", "nach", "2", "for",
    "für", "fuer", "one", "1", "x", "now", "asap", "how", "much", "wie", "viel", "kostet", "price", "cost",
    "ein", "einen", "eine", "nen", "mich", "mir", "hi", "hey", "hello", "yo",
  },
  direction = { "to", "nach", "2", "into" },
  location = { "in", "at", "from", "near", "outside", "im", "aus", "von" },
  article = { "the", "der", "die", "den", "das" },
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
  -- weak keywords are ambiguous: they count only after a direction word or in a tight message
  dest = {
    SW    = { strong = { "sw", "stormwind", "sturmwind", "storm", "stw", "stromwind" }, weak = {} },
    IF    = { strong = { "ironforge", "eisenschmiede", "ifo", "iforge", "iron forge" }, weak = { "if", "ei" } },
    DARN  = { strong = { "darn", "darna", "darnassus", "darnasus", "darnas" }, weak = {} },
    ORG   = { strong = { "org", "orgri", "orgrimmar", "orgrimar", "orgr", "ogrimmar", "orgimmar", "ogrimar" },
      weak = { "og" } },
    UC    = { strong = { "uc", "undercity", "unterstadt", "under city", "undercty" }, weak = {} },
    TB    = { strong = { "tb", "thunderbluff", "thunder bluff", "donnerfels", "bluff", "thunderbluf" }, weak = {} },
    WATER = { strong = { "water", "waters", "wasser", "drink", "drinks", "h2o", "watter", "wata", "wtr", "trinken" },
      weak = {} },
  },
}
