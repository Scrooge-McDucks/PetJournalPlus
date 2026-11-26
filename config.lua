-------------------------------------------------------------------------------
-- config.lua — Constants, defaults, and addon metadata
-- All tuning values live here. Nothing else should hard-code sizes, colours,
-- or option values.
-------------------------------------------------------------------------------
local _, NS = ...

NS.Config = {}

-- Addon metadata
NS.Config.ADDON_NAME = NS.name or "PetJournalPlus"
NS.Config.TITLE      = "Pet Journal Plus"
NS.Config.ICON       = "Interface\\Icons\\PetJournalPortrait"

-- Saved-variable defaults (PetJournalPlusDB, account-wide: pets are account-wide)
NS.Config.DEFAULTS = {
  -- Teams: what to do when you target an NPC that has a team assigned.
  --   "prompt" = ask first, "auto" = load it straight away, "off" = do nothing
  teamLoadMode   = "prompt",
  journalButton  = true,    -- show the "Plus" button on Blizzard's Pet Journal
  showBreeds     = true,    -- only has an effect when BattlePetBreedID is installed
  hidden         = {},      -- [speciesID] = true, species you hid from the list
  teams          = {},      -- array of team records, see teams.lua
  nextTeamID     = 1,
  ui = {
    tab        = "collection",
    -- Collection tab
    search     = "",
    sortKey    = "level",   -- see SORTS below
    sortDesc   = true,
    showHidden = false,
    filters    = {},        -- see filters.lua: key -> value
    -- Missing tab
    missSearch       = "",
    missSource       = "all",
    missZoneOnly     = false,
    missUnobtainable = false,
    -- Stats tab
    statsView  = "duplicates",
  },
}

-- Team load modes, in menu order
NS.Config.LOAD_MODES = {
  { value = "prompt", text = "Ask before loading" },
  { value = "auto",   text = "Load automatically" },
  { value = "off",    text = "Do nothing" },
}

-- Collection sort orders, in menu order
NS.Config.SORTS = {
  { value = "level",  text = "Level" },
  { value = "name",   text = "Name" },
  { value = "family", text = "Family" },
  { value = "rarity", text = "Rarity" },
  { value = "role",   text = "Role" },
  { value = "breed",  text = "Breed" },
}

-- Level ranges offered by the level filter
NS.Config.LEVEL_RANGES = {
  { value = "1",     text = "Level 1",     min = 1,  max = 1 },
  { value = "2-10",  text = "Level 2-10",  min = 2,  max = 10 },
  { value = "11-20", text = "Level 11-20", min = 11, max = 20 },
  { value = "21-24", text = "Level 21-24", min = 21, max = 24 },
  { value = "25",    text = "Level 25",    min = 25, max = 25 },
}

-- Battle pet rarity (C_PetJournal.GetPetStats) 1..6
NS.Config.RARITY_NAMES = { "Poor", "Common", "Uncommon", "Rare", "Epic", "Legendary" }
NS.Config.RARITY_COLORS = {
  "9d9d9d", -- poor
  "ffffff", -- common
  "1eff00", -- uncommon
  "0070dd", -- rare
  "a335ee", -- epic
  "ff8000", -- legendary
}
NS.Config.RARE = 4

-- Stat multiplier per rarity. Stats scale linearly with this and with level;
-- health also has a flat 100 on top. Used to predict level 25 rare stats.
NS.Config.RARITY_MULT = { 0.5, 0.55, 0.6, 0.65, 0.7, 0.75 }
NS.Config.MAX_LEVEL   = 25
NS.Config.HEALTH_BASE = 100
NS.Config.HEALTH_SCALE = 5   -- health points per point of the underlying stat

-- A pet's role is "Balanced" when its top two stats are this close.
NS.Config.ROLE_TOLERANCE = 0.05
NS.Config.ROLES = {
  power   = "Powerful",
  speed   = "Speedy",
  health  = "Resilient",
  balance = "Balanced",
}
NS.Config.ROLE_ORDER = { power = 1, speed = 2, health = 3, balance = 4 }

-- Seconds to wait after the journal changes before rescanning (it fires in bursts)
NS.Config.RESCAN_DELAY = 0.5
-- Don't ask about the same NPC's team again for this long after a "Not now"
NS.Config.PROMPT_SNOOZE = 60

-- Main window
NS.Config.WINDOW = {
  width     = 780,
  height    = 560,
  rowHeight = 24,
  rows      = 16,   -- visible rows in each list
}

-- Chat message colours (hex, no leading |cff)
NS.Config.COLORS = {
  TAG  = "66ccff",  -- blue addon prefix
  INFO = "aaaaaa",  -- grey informational
  GOOD = "66ffcc",  -- teal success
  WARN = "ffcc66",  -- amber warning
  BAD  = "ff6666",  -- red error
  DIM  = "888888",  -- secondary text in lists
}

-- Convenience accessor
function NS.Config:GetColor(name)
  return self.COLORS[name] or self.COLORS.INFO
end
