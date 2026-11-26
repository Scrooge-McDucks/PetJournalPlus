-------------------------------------------------------------------------------
-- collection.lua — Reads the whole pet journal into plain tables
--
-- Blizzard's journal only lists what its own filters allow, so a scan saves
-- the player's journal filters, opens them up to show everything, reads every
-- entry, then puts the filters back exactly as they were.
--
-- Scans are lazy: journal events only mark the data out of date, and the next
-- caller that needs it (the window, a team load) triggers the rescan.
--
-- Records:
--   species = { speciesID, name, icon, petType, sourceText, source, description,
--               canBattle, tradable, unique, obtainable, isWild,
--               owned = n, limit = n, pets = { pet, ... } }
--   pet     = { petID, speciesID, species, name, customName, level, favorite,
--               rarity, health, power, speed, canBattle, tradable, revoked,
--               role, predicted = { health, power, speed }, breed }
-------------------------------------------------------------------------------
local _, NS = ...

NS.Collection = {}

local C = NS.Collection
C.species     = {}   -- speciesID -> species record
C.speciesList = {}   -- every species, sorted by name
C.pets        = {}   -- every owned pet
C.petsByID    = {}   -- petID -> pet record
C.numOwned    = 0
C.dirty       = true
C.scanning    = false
C.ignoreUntil = 0    -- journal updates before this time were caused by our own scan

local ipairs     = ipairs
local math_abs   = math.abs
local math_floor = math.floor
local math_max   = math.max
local pcall      = pcall
local table_sort = table.sort

-------------------------------------------------------------------------------
-- Stats
-------------------------------------------------------------------------------

local function Round(v) return math_floor(v + 0.5) end

--- Predicts stats at level 25 and at least rare quality.
--- Battle pet stats grow linearly with level and with a per-rarity
--- multiplier; health has a flat 100 on top.
function C:Predict(level, rarity, health, power, speed)
  local cfg = NS.Config
  if not level or level < 1 or not rarity or not cfg.RARITY_MULT[rarity] then return nil end
  local target = math_max(rarity, cfg.RARE)
  local scale = (cfg.MAX_LEVEL / level) * (cfg.RARITY_MULT[target] / cfg.RARITY_MULT[rarity])
  return {
    health = Round((health - cfg.HEALTH_BASE) * scale + cfg.HEALTH_BASE),
    power  = Round(power * scale),
    speed  = Round(speed * scale),
    rarity = target,
  }
end

--- "power" | "speed" | "health" | "balance": the pet's strongest stat.
--- Health is compared on the same footing as power and speed (minus the
--- flat 100, divided by 5).
function C:Role(health, power, speed)
  local cfg = NS.Config
  if not health or not power or not speed then return nil end
  local stats = {
    { key = "power",  v = power },
    { key = "speed",  v = speed },
    { key = "health", v = (health - cfg.HEALTH_BASE) / cfg.HEALTH_SCALE },
  }
  table_sort(stats, function(a, b) return a.v > b.v end)
  local top, second = stats[1], stats[2]
  if top.v <= 0 then return nil end
  if math_abs(top.v - second.v) / top.v <= cfg.ROLE_TOLERANCE then return "balance" end
  return top.key
end

--- Breed text ("P/P", "S/B", ...) from BattlePetBreedID, when it's installed.
function C:Breed(petID)
  if not NS.Data.db.showBreeds then return nil end
  if type(GetBreedID_Journal) ~= "function" or type(retrieveBreedName) ~= "function" then return nil end
  local ok, id = pcall(GetBreedID_Journal, petID)
  if not ok or not id then return nil end
  local ok2, name = pcall(retrieveBreedName, id)
  if not ok2 or type(name) ~= "string" or name == "" or name == "NEW" or name == "???" then return nil end
  return name
end

function C:HasBreeds()
  return NS.Data.db.showBreeds and type(GetBreedID_Journal) == "function"
end

-------------------------------------------------------------------------------
-- Journal filters
-------------------------------------------------------------------------------

local PJ = function() return C_PetJournal end

-- Journal filter IDs; the globals have been stable for years, but don't break if they move.
local FILTER_COLLECTED     = LE_PET_JOURNAL_FILTER_COLLECTED or 1
local FILTER_NOT_COLLECTED = LE_PET_JOURNAL_FILTER_NOT_COLLECTED or 2

local function SearchBoxText()
  local box = _G.PetJournalSearchBox or (_G.PetJournal and _G.PetJournal.searchBox)
  local text = box and box.GetText and box:GetText()
  if type(text) == "string" and text ~= "" then return text end
  return nil
end

local function SaveFilters()
  local pj = PJ()
  local s = {
    collected    = pj.IsFilterChecked(FILTER_COLLECTED),
    notCollected = pj.IsFilterChecked(FILTER_NOT_COLLECTED),
    types = {}, sources = {},
    search = SearchBoxText(),
  }
  for i = 1, pj.GetNumPetTypes() do s.types[i] = pj.IsPetTypeChecked(i) end
  for i = 1, pj.GetNumPetSources() do s.sources[i] = pj.IsPetSourceChecked(i) end
  return s
end

local function OpenFilters()
  local pj = PJ()
  pj.SetFilterChecked(FILTER_COLLECTED, true)
  pj.SetFilterChecked(FILTER_NOT_COLLECTED, true)
  pj.SetAllPetTypesChecked(true)
  pj.SetAllPetSourcesChecked(true)
  pj.ClearSearchFilter()
end

local function RestoreFilters(s)
  local pj = PJ()
  pj.SetFilterChecked(FILTER_COLLECTED, s.collected)
  pj.SetFilterChecked(FILTER_NOT_COLLECTED, s.notCollected)
  for i, v in ipairs(s.types) do pj.SetPetTypeFilter(i, v) end
  for i, v in ipairs(s.sources) do pj.SetPetSourceChecked(i, v) end
  if s.search then pj.SetSearchFilter(s.search) end
end

-------------------------------------------------------------------------------
-- Scan
-------------------------------------------------------------------------------

local function NewSpecies(speciesID, name, icon, petType, companionID, sourceText,
                          description, isWild, canBattle, tradable, unique, obtainable)
  local owned, limit = C_PetJournal.GetNumCollectedInfo(speciesID)
  return {
    speciesID = speciesID, name = name or "?", icon = icon, petType = petType,
    companionID = companionID, sourceText = sourceText or "",
    source = NS.Sources:Parse(sourceText), description = description,
    isWild = isWild, canBattle = canBattle, tradable = tradable,
    unique = unique, obtainable = obtainable,
    owned = owned or 0, limit = limit or 3, pets = {},
  }
end

local function NewPet(petID, sp, customName, level, favorite, revoked)
  local health, maxHealth, power, speed, rarity = C_PetJournal.GetPetStats(petID)
  local pet = {
    petID = petID, speciesID = sp.speciesID, species = sp,
    customName = (customName ~= "" and customName) or nil,
    level = level or 1, favorite = favorite and true or false,
    rarity = rarity or 2, health = maxHealth or health or 0,
    power = power or 0, speed = speed or 0,
    canBattle = sp.canBattle, tradable = sp.tradable, revoked = revoked and true or false,
  }
  pet.name = pet.customName or sp.name
  if sp.canBattle then
    pet.predicted = C:Predict(pet.level, pet.rarity, pet.health, pet.power, pet.speed)
    pet.role = C:Role(pet.health, pet.power, pet.speed)
    pet.breed = C:Breed(petID)
  end
  return pet
end

local function ReadJournal()
  local species, speciesList, pets, petsByID = {}, {}, {}, {}
  local total, owned = C_PetJournal.GetNumPets()
  for i = 1, total or 0 do
    local petID, speciesID, isOwned, customName, level, favorite, revoked,
          name, icon, petType, companionID, sourceText, description,
          isWild, canBattle, tradable, unique, obtainable = C_PetJournal.GetPetInfoByIndex(i)
    if speciesID then
      local sp = species[speciesID]
      if not sp then
        sp = NewSpecies(speciesID, name, icon, petType, companionID, sourceText,
                        description, isWild, canBattle, tradable, unique, obtainable)
        species[speciesID] = sp
        speciesList[#speciesList + 1] = sp
      end
      if isOwned and petID then
        local pet = NewPet(petID, sp, customName, level, favorite, revoked)
        sp.pets[#sp.pets + 1] = pet
        pets[#pets + 1] = pet
        petsByID[petID] = pet
      end
    end
  end
  table_sort(speciesList, function(a, b) return a.name < b.name end)
  return species, speciesList, pets, petsByID, owned or #pets
end

--- Rereads the journal now. Safe to call any time out of a pet battle.
function C:Scan()
  if self.scanning or not C_PetJournal then return false end
  self.scanning = true
  local saved
  local ok, err = pcall(function()
    saved = SaveFilters()
    OpenFilters()
    self.species, self.speciesList, self.pets, self.petsByID, self.numOwned = ReadJournal()
  end)
  if saved then pcall(RestoreFilters, saved) end
  self.scanning = false
  self.ignoreUntil = GetTime() + 1
  if not ok then
    NS.Utils:PrintError("Couldn't read the pet journal: " .. tostring(err))
    return false
  end
  self.dirty = false
  NS.Signals:Fire("COLLECTION_CHANGED")
  return true
end

--- Scans first if anything changed since the last scan.
function C:Ensure()
  if self.dirty then self:Scan() end
  return self
end

--- Called by events.lua for journal events. Filter changes made by our own
--- scan also fire PET_JOURNAL_LIST_UPDATE, so those are ignored for a moment.
function C:MarkDirty(fromListUpdate)
  if self.scanning then return end
  if fromListUpdate and GetTime() < self.ignoreUntil then return end
  if self.dirty then return end
  self.dirty = true
  NS.Signals:Fire("COLLECTION_DIRTY")
end

-------------------------------------------------------------------------------
-- Lookups
-------------------------------------------------------------------------------

--- The owned pet with this GUID, read fresh from the game (not the cache).
function C:IsOwned(petID)
  if not petID then return false end
  local speciesID = C_PetJournal.GetPetInfoByPetID(petID)
  return speciesID ~= nil
end

--- Best owned pet of a species for battle: highest level, then rarity.
--- Pets in `exclude` (petID -> true) are skipped.
function C:BestOfSpecies(speciesID, exclude)
  self:Ensure()
  local sp = self.species[speciesID]
  if not sp then return nil end
  local best
  for _, pet in ipairs(sp.pets) do
    if not pet.revoked and not (exclude and exclude[pet.petID]) then
      if not best or pet.level > best.level
        or (pet.level == best.level and pet.rarity > best.rarity) then
        best = pet
      end
    end
  end
  return best
end
