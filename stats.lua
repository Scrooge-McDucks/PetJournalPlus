-------------------------------------------------------------------------------
-- stats.lua — Collection totals and "what could be better" lists
-------------------------------------------------------------------------------
local _, NS = ...

NS.Stats = {}

local S = NS.Stats

local ipairs     = ipairs
local table_sort = table.sort

-- The upgrade lists, in menu order. Each returns pet records.
S.VIEWS = {
  { value = "duplicates", text = "Spare copies",       help = "Extra copies of species you own more than once. Tradable ones can be caged and sold." },
  { value = "belowRare",  text = "No rare copy",       help = "Battle pets where your best copy is below rare quality. Use a Battle-Stone or catch a better one." },
  { value = "underMax",   text = "Not level 25",       help = "Battle pets where even your highest copy is below level 25." },
}

--- Your best copy of each species: highest rarity, then level.
local function BestCopy(sp)
  local best
  for _, pet in ipairs(sp.pets) do
    if not best or pet.rarity > best.rarity
      or (pet.rarity == best.rarity and pet.level > best.level) then
      best = pet
    end
  end
  return best
end

function S:Summary(collection)
  local s = {
    speciesOwned = 0, speciesTotal = 0, petsOwned = #collection.pets,
    maxLevel = 0, rareOrBetter = 0,
    byRarity = { 0, 0, 0, 0, 0, 0 },
    families = {}, -- petType -> { owned = n, total = n }
  }
  for _, sp in ipairs(collection.speciesList) do
    local countable = sp.obtainable ~= false or sp.owned > 0
    if countable then
      s.speciesTotal = s.speciesTotal + 1
      local fam = s.families[sp.petType or 0]
      if not fam then fam = { owned = 0, total = 0 }; s.families[sp.petType or 0] = fam end
      fam.total = fam.total + 1
      if sp.owned > 0 then
        s.speciesOwned = s.speciesOwned + 1
        fam.owned = fam.owned + 1
      end
    end
  end
  for _, pet in ipairs(collection.pets) do
    if pet.level >= NS.Config.MAX_LEVEL then s.maxLevel = s.maxLevel + 1 end
    if pet.rarity >= NS.Config.RARE then s.rareOrBetter = s.rareOrBetter + 1 end
    s.byRarity[pet.rarity] = (s.byRarity[pet.rarity] or 0) + 1
  end
  return s
end

local builders = {}

-- Every copy except your best one of each species.
function builders.duplicates(collection)
  local out = {}
  for _, sp in ipairs(collection.speciesList) do
    if #sp.pets > 1 then
      local best = BestCopy(sp)
      for _, pet in ipairs(sp.pets) do
        if pet ~= best then out[#out + 1] = pet end
      end
    end
  end
  return out
end

function builders.belowRare(collection)
  local out = {}
  for _, sp in ipairs(collection.speciesList) do
    if sp.canBattle and #sp.pets > 0 then
      local best = BestCopy(sp)
      if best.rarity < NS.Config.RARE then out[#out + 1] = best end
    end
  end
  return out
end

function builders.underMax(collection)
  local out = {}
  for _, sp in ipairs(collection.speciesList) do
    if sp.canBattle and #sp.pets > 0 then
      local highest
      for _, pet in ipairs(sp.pets) do
        if not highest or pet.level > highest.level then highest = pet end
      end
      if highest.level < NS.Config.MAX_LEVEL then out[#out + 1] = highest end
    end
  end
  return out
end

function S:List(view, collection)
  local build = builders[view] or builders.duplicates
  local out = build(collection)
  table_sort(out, function(a, b)
    if a.name ~= b.name then return a.name < b.name end
    return a.petID < b.petID
  end)
  return out
end

function S:ViewInfo(view)
  for _, v in ipairs(self.VIEWS) do
    if v.value == view then return v end
  end
  return self.VIEWS[1]
end
