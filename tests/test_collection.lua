-------------------------------------------------------------------------------
-- test_collection.lua — reading the journal, putting its filters back,
-- rescan timing, breeds, and the list filters and stats built on top
-------------------------------------------------------------------------------
local H = dofile(TESTS_DIR .. "/wow_stub.lua")

local function scanned(opts)
  local ctx = H.newEnv(opts)
  ctx.ns.Collection:Scan()
  return ctx, ctx.ns.Collection
end

H.section("Scanning")

H.try("a scan reads every pet and every species", function()
  local _, C = scanned()
  H.eq("owned pets", #C.pets, 5)
  H.eq("species", #C.speciesList, 6)
  H.eq("copies of Bombay Cat", C.species[40].owned, 2)
  H.eq("pets on species", #C.species[40].pets, 2)
  H.eq("uncollected species has no pets", #C.species[80].pets, 0)
end)

H.try("the scan sees past the player's journal filters", function()
  local _, C = scanned({ hideUncollected = true, uncheckedType = 10, search = "cat" })
  H.eq("still every species", #C.speciesList, 6)
  H.check("mechanical pet found", C.species[39] ~= nil)
end)

H.try("the player's journal filters are put back afterwards", function()
  local ctx = scanned({ hideUncollected = true, uncheckedType = 10 })
  H.eq("collected", ctx.journal.collected, true)
  H.eq("not collected stays off", ctx.journal.notCollected, false)
  H.eq("mechanical stays off", ctx.journal.types[10], false)
  H.eq("beast still on", ctx.journal.types[8], true)
end)

H.try("the journal search text is put back", function()
  local ctx = H.newEnv({ search = "cat" })
  _G.PetJournalSearchBox = { GetText = function() return "cat" end }
  ctx.ns.Collection:Scan()
  _G.PetJournalSearchBox = nil
  H.eq("search restored", ctx.journal.search, "cat")
end)

H.try("records carry stats, role and prediction", function()
  local _, C = scanned()
  local cat = C.petsByID["BattlePet-0-0002"]
  H.eq("species link", cat.species.name, "Bombay Cat")
  H.eq("level", cat.level, 10)
  H.eq("role", cat.role, "power")
  H.eq("predicted power", cat.predicted.power, 325)
  H.eq("favorite", cat.favorite, true)
  local rabbit = C.petsByID["BattlePet-0-0004"]
  H.eq("custom name shown", rabbit.name, "Thumper")
  H.eq("species name kept", rabbit.species.name, "Rabbit")
end)

H.try("source text is parsed per species", function()
  local _, C = scanned()
  H.eq("wild zones", #C.species[50].source.zones, 3)
  H.eq("vendor type", C.species[40].source.type, "Vendor")
end)

H.section("Rescans")

H.try("journal updates caused by our own scan are ignored", function()
  local ctx, C = scanned()
  ctx.flushEvents()
  H.eq("still clean", C.dirty, false)
end)

H.try("a later journal update marks the data out of date", function()
  local ctx, C = scanned()
  ctx.flushEvents()
  ctx.clock = ctx.clock + 5
  ctx.fire("PET_JOURNAL_LIST_UPDATE")
  H.eq("dirty", C.dirty, true)
end)

H.try("a new pet always marks the data out of date, even right after a scan", function()
  local ctx, C = scanned()
  ctx.fire("NEW_PET_ADDED")
  H.eq("dirty", C.dirty, true)
end)

H.try("Ensure rescans only when needed", function()
  local ctx, C = scanned()
  local before = C.pets
  C:Ensure()
  H.check("same data", C.pets == before)
  ctx.fire("PET_JOURNAL_PET_DELETED")
  C:Ensure()
  H.check("new data", C.pets ~= before)
  H.eq("clean again", C.dirty, false)
end)

H.section("Breeds")

H.try("no breeds without Battle Pet BreedID", function()
  local _, C = scanned()
  H.eq("breed", C.petsByID["BattlePet-0-0002"].breed, nil)
  H.check("HasBreeds false", not C:HasBreeds())
end)

H.try("breeds come from Battle Pet BreedID when it's installed", function()
  local _, C = scanned({ before = function()
    _G.GetBreedID_Journal = function(id) return id == "BattlePet-0-0002" and 4 or 5 end
    _G.retrieveBreedName = function(b) return ({ [4] = "P/P", [5] = "S/S" })[b] end
  end })
  H.eq("cat breed", C.petsByID["BattlePet-0-0002"].breed, "P/P")
  H.eq("squirrel breed", C.petsByID["BattlePet-0-0001"].breed, "S/S")
  _G.GetBreedID_Journal, _G.retrieveBreedName = nil, nil
end)

H.try("the Show breeds option turns them off", function()
  local _, C = scanned({ db = { showBreeds = false }, before = function()
    _G.GetBreedID_Journal = function() return 4 end
    _G.retrieveBreedName = function() return "P/P" end
  end })
  H.eq("no breed", C.petsByID["BattlePet-0-0002"].breed, nil)
  _G.GetBreedID_Journal, _G.retrieveBreedName = nil, nil
end)

H.section("Collection filters")

local function names(list)
  local out = {}
  for i, p in ipairs(list) do out[i] = p.name end
  return table.concat(out, ", ")
end

local function ui(over)
  local u = { search = "", sortKey = "name", sortDesc = false, showHidden = false, filters = {} }
  for k, v in pairs(over or {}) do u[k] = v end
  return u
end

H.try("sort by name, ties broken by highest level", function()
  local ctx, C = scanned()
  local list = ctx.ns.Filters:CollectionList(C.pets, ui(), "Elwynn Forest")
  H.eq("order", names(list), "Bombay Cat, Bombay Cat, Lil' Ragnaros, Mechanical Squirrel, Thumper")
  H.eq("level 25 copy first", list[1].level, 25)
end)

H.try("sort by level, highest first", function()
  local ctx, C = scanned()
  local list = ctx.ns.Filters:CollectionList(C.pets, ui({ sortKey = "level", sortDesc = true }))
  H.eq("last is level 5", list[#list].level, 5)
  H.eq("first is level 25", list[1].level, 25)
end)

H.try("search matches custom name, species and family", function()
  local ctx, C = scanned()
  local F = ctx.ns.Filters
  H.eq("custom", names(F:CollectionList(C.pets, ui({ search = "thump" }))), "Thumper")
  H.eq("species", names(F:CollectionList(C.pets, ui({ search = "rabbit" }))), "Thumper")
  H.eq("family", names(F:CollectionList(C.pets, ui({ search = "mechanical" }))), "Mechanical Squirrel")
end)

H.try("set filters: rarity, family, level, copies", function()
  local ctx, C = scanned()
  local F = ctx.ns.Filters
  H.eq("uncommon", names(F:CollectionList(C.pets, ui({ filters = { rarity = { [3] = true } } }))), "Bombay Cat")
  H.eq("critter", names(F:CollectionList(C.pets, ui({ filters = { family = { [5] = true } } }))), "Thumper")
  H.eq("level 2-10", names(F:CollectionList(C.pets, ui({ filters = { level = { ["2-10"] = true } } }))), "Bombay Cat, Thumper")
  H.eq("two copies", #F:CollectionList(C.pets, ui({ filters = { quantity = { [2] = true } } })), 2)
  H.eq("empty set = no filter", #F:CollectionList(C.pets, ui({ filters = { rarity = {} } })), 5)
end)

H.try("yes/no filters and favorites", function()
  local ctx, C = scanned()
  local F = ctx.ns.Filters
  H.eq("tradable", #F:CollectionList(C.pets, ui({ filters = { tradable = "yes" } })), 3)
  H.eq("not tradable", #F:CollectionList(C.pets, ui({ filters = { tradable = "no" } })), 2)
  H.eq("favorites", names(F:CollectionList(C.pets, ui({ filters = { favorites = true } }))), "Bombay Cat")
end)

H.try("current-zone filter", function()
  local ctx, C = scanned()
  local list = ctx.ns.Filters:CollectionList(C.pets, ui({ filters = { zone = true } }), "Elwynn Forest")
  H.eq("cat and rabbit", names(list), "Bombay Cat, Bombay Cat, Thumper")
end)

H.try("hidden species drop out unless shown", function()
  local ctx, C = scanned()
  ctx.ns.Data:SetHidden(40, true)
  local F = ctx.ns.Filters
  H.eq("hidden", #F:CollectionList(C.pets, ui()), 3)
  H.eq("shown", #F:CollectionList(C.pets, ui({ showHidden = true })), 5)
end)

H.try("ActiveCount counts switched-on filters only", function()
  local F = H.newEnv().ns.Filters
  H.eq("none", F:ActiveCount({ rarity = {} }), 0)
  H.eq("two", F:ActiveCount({ rarity = { [4] = true }, tradable = "yes" }), 2)
end)

H.section("Missing pets")

local function missUI(over)
  local u = { missSearch = "", missSource = "all", missZoneOnly = false, missUnobtainable = false }
  for k, v in pairs(over or {}) do u[k] = v end
  return u
end

H.try("only uncollected, obtainable species by default", function()
  local ctx, C = scanned()
  H.eq("list", names(ctx.ns.Filters:MissingList(C.speciesList, missUI())), "Bel'ghast Pup")
end)

H.try("unobtainable pets can be included", function()
  local ctx, C = scanned()
  H.eq("list", names(ctx.ns.Filters:MissingList(C.speciesList, missUI({ missUnobtainable = true }))),
    "Ancient Companion, Bel'ghast Pup")
end)

H.try("source and zone filters", function()
  local ctx, C = scanned()
  local F = ctx.ns.Filters
  H.eq("drop", #F:MissingList(C.speciesList, missUI({ missSource = "Drop" })), 1)
  H.eq("vendor", #F:MissingList(C.speciesList, missUI({ missSource = "Vendor" })), 0)
  H.eq("in Suramar", #F:MissingList(C.speciesList, missUI({ missZoneOnly = true }), "Suramar"), 1)
  H.eq("in Elwynn", #F:MissingList(C.speciesList, missUI({ missZoneOnly = true }), "Elwynn Forest"), 0)
end)

H.try("missing search looks at the source text too", function()
  local ctx, C = scanned()
  H.eq("by boss", #ctx.ns.Filters:MissingList(C.speciesList, missUI({ missSearch = "bel'ghast" })), 1)
end)

H.section("Stats")

H.try("summary totals", function()
  local ctx, C = scanned()
  local s = ctx.ns.Stats:Summary(C)
  H.eq("species owned", s.speciesOwned, 4)
  H.eq("species total skips unobtainable", s.speciesTotal, 5)
  H.eq("pets", s.petsOwned, 5)
  H.eq("level 25", s.maxLevel, 3)
  H.eq("rare+", s.rareOrBetter, 3)
  H.eq("uncommon count", s.byRarity[3], 1)
  H.eq("magic family", s.families[2].owned, 1)
end)

H.try("spare copies are everything but your best copy", function()
  local ctx, C = scanned()
  local list = ctx.ns.Stats:List("duplicates", C)
  H.eq("one spare", #list, 1)
  H.eq("the level 10 cat", list[1].petID, "BattlePet-0-0002")
end)

H.try("no rare copy and not level 25 lists", function()
  local ctx, C = scanned()
  H.eq("below rare", names(ctx.ns.Stats:List("belowRare", C)), "Thumper")
  H.eq("under 25", names(ctx.ns.Stats:List("underMax", C)), "Thumper")
end)

H.try("an unknown view falls back to the first", function()
  local S = H.newEnv().ns.Stats
  H.eq("view", S:ViewInfo("nope").value, "duplicates")
end)

H.report()
