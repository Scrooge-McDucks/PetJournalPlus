-------------------------------------------------------------------------------
-- filters.lua — Search, filter and sort rules for the lists
-- Pure functions over the records from collection.lua, so they're easy to test.
--
-- Collection filters (PetJournalPlusDB.ui.filters):
--   tradable = "yes" | "no"        battle   = "yes" | "no"
--   favorites = true               zone     = true (obtainable in current zone)
--   rarity   = { [1..6] = true }   role     = { [roleKey] = true }
--   level    = { [rangeValue] = true }
--   family   = { [petType] = true }
--   quantity = { [1|2|3] = true }  (copies of that species you own)
-- A missing key, or an empty set, means "don't filter on this".
-------------------------------------------------------------------------------
local _, NS = ...

NS.Filters = {}

local F = NS.Filters

local ipairs     = ipairs
local next       = next
local string_lower = string.lower
local table_sort = table.sort

local function Matches(text, needle)
  return text and string_lower(text):find(needle, 1, true) ~= nil
end

local function InSet(set, v)
  if not set or next(set) == nil then return true end
  return set[v] == true
end

local function YesNo(want, v)
  if want == "yes" then return v and true or false end
  if want == "no" then return not v end
  return true
end

local function InLevelRanges(set, level)
  if not set or next(set) == nil then return true end
  for _, r in ipairs(NS.Config.LEVEL_RANGES) do
    if set[r.value] and level >= r.min and level <= r.max then return true end
  end
  return false
end

--- Number of filters currently switched on (for the filter button's count).
function F:ActiveCount(filters)
  local n = 0
  for _, v in pairs(filters or {}) do
    if type(v) ~= "table" or next(v) ~= nil then n = n + 1 end
  end
  return n
end

-------------------------------------------------------------------------------
-- Collection
-------------------------------------------------------------------------------

function F:PetMatches(pet, ui, zone)
  local sp = pet.species
  if not ui.showHidden and NS.Data:IsHidden(pet.speciesID) then return false end
  local f = ui.filters or {}
  if not YesNo(f.tradable, pet.tradable) then return false end
  if not YesNo(f.battle, pet.canBattle) then return false end
  if f.favorites and not pet.favorite then return false end
  if not InSet(f.rarity, pet.rarity) then return false end
  if not InSet(f.role, pet.role or "none") then return false end
  if not InSet(f.family, sp.petType) then return false end
  if not InSet(f.quantity, #sp.pets) then return false end
  if not InLevelRanges(f.level, pet.level) then return false end
  if f.zone and not NS.Sources:InZone(sp.source, zone) then return false end
  local q = ui.search
  if q and q ~= "" then
    q = string_lower(q)
    if not (Matches(pet.name, q) or Matches(sp.name, q)
            or Matches(NS.Utils:FamilyName(sp.petType), q)
            or Matches(pet.breed, q)) then
      return false
    end
  end
  return true
end

local SORTERS = {
  level  = function(p) return p.level end,
  name   = function(p) return p.name end,
  family = function(p) return p.species.petType or 0 end,
  rarity = function(p) return p.rarity end,
  role   = function(p) return NS.Config.ROLE_ORDER[p.role] or 9 end,
  breed  = function(p) return p.breed or "~" end,  -- unknown breeds sort last
}

--- Sorts in place. Ties fall back to name, then level (highest first),
--- then petID so the order never jumps between refreshes.
function F:SortPets(list, key, desc)
  local get = SORTERS[key] or SORTERS.level
  table_sort(list, function(a, b)
    local va, vb = get(a), get(b)
    if va ~= vb then
      if desc then return va > vb end
      return va < vb
    end
    if a.name ~= b.name then return a.name < b.name end
    if a.level ~= b.level then return a.level > b.level end
    return a.petID < b.petID
  end)
  return list
end

function F:CollectionList(pets, ui, zone)
  local out = {}
  for _, pet in ipairs(pets) do
    if self:PetMatches(pet, ui, zone) then out[#out + 1] = pet end
  end
  return self:SortPets(out, ui.sortKey, ui.sortDesc)
end

-------------------------------------------------------------------------------
-- Missing pets
-------------------------------------------------------------------------------

function F:MissingList(speciesList, ui, zone)
  local out = {}
  local q = ui.missSearch and ui.missSearch ~= "" and string_lower(ui.missSearch)
  for _, sp in ipairs(speciesList) do
    local keep = sp.owned == 0
      and (ui.missUnobtainable or sp.obtainable ~= false)
      and (ui.missSource == "all" or sp.source.type == ui.missSource)
      and (not ui.missZoneOnly or NS.Sources:InZone(sp.source, zone))
    if keep and q then
      keep = Matches(sp.name, q) or Matches(sp.source.text, q)
    end
    if keep then out[#out + 1] = sp end
  end
  return out -- speciesList is already sorted by name
end
