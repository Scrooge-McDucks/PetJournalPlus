-------------------------------------------------------------------------------
-- test_ui.lua — TOC and files, the window and its tabs, menus, the pet card,
-- the Pet Journal button, the options page
-------------------------------------------------------------------------------
local H = dofile(TESTS_DIR .. "/wow_stub.lua")

local function readFile(path)
  local f = io.open(path, "rb")
  if not f then return nil end
  local s = f:read("*a")
  f:close()
  return s
end

local function open(opts, tab)
  local ctx = H.newEnv(opts)
  ctx.ns.UI:Open(tab)
  return ctx, ctx.ns.UI
end

local function rows(tab) return tab.list.box.rows or {} end
local function click(row, mouse) row.scripts.OnClick(row, mouse or "LeftButton") end

H.section("Table of contents")

H.try("TOC has an Interface version", function()
  H.check("## Interface line", readFile(ADDON_DIR .. "/PetJournalPlus.toc"):match("## Interface: %d+") ~= nil)
end)

H.try("every file listed in the TOC exists", function()
  for _, path in ipairs(H.tocFiles()) do
    H.check(path, readFile(ADDON_DIR .. "/" .. path) ~= nil)
  end
end)

H.try("every Lua file on disk is listed in the TOC", function()
  local listed = {}
  for _, path in ipairs(H.tocFiles()) do listed[path] = true end
  for _, name in ipairs(SOURCE_FILES) do
    H.check(name .. " in TOC", listed[name] == true)
  end
end)

H.try("every Lua file compiles", function()
  for _, path in ipairs(H.tocFiles()) do
    local chunk, err = loadfile(ADDON_DIR .. "/" .. path)
    H.check(path, chunk ~= nil, err)
  end
end)

H.try("the compartment handlers named in the TOC exist", function()
  H.newEnv()
  local toc = readFile(ADDON_DIR .. "/PetJournalPlus.toc")
  for name in toc:gmatch("## AddonCompartmentFunc%w*: (%S+)") do
    H.check(name, type(_G[name]) == "function")
  end
end)

H.section("Window")

H.try("opening the window scans and shows the saved tab", function()
  local ctx, UI = open({ db = { ui = { tab = "missing" } } })
  H.check("shown", UI:IsShown())
  H.eq("registered as a UI panel", UIPanelWindows.PetJournalPlusFrame.area, "left")
  H.eq("tab", UI.current, "missing")
  H.eq("tab selected", UI.frame.selectedTab, 2)
  H.eq("scanned", ctx.ns.Collection.dirty, false)
end)

H.try("there are four tabs along the bottom", function()
  local _, UI = open()
  H.eq("tabs", #UI.frame.Tabs, 4)
  H.eq("third is Teams", UI.frame.Tabs[3].text, "Teams")
end)

H.try("clicking a tab switches pane and remembers it", function()
  local ctx, UI = open()
  local tab = UI.frame.Tabs[4]
  tab.scripts.OnClick(tab)
  H.eq("current", UI.current, "stats")
  H.eq("saved", ctx.db.ui.tab, "stats")
  H.check("stats pane shown", UI.tabs[4].pane:IsShown())
  H.check("collection pane hidden", not UI.tabs[1].pane:IsShown())
end)

H.try("the status line counts species and pets", function()
  local _, UI = open()
  H.check("species", UI.frame.status.text:find("4|r / 5 species", 1, true) ~= nil, UI.frame.status.text)
  H.check("pets", UI.frame.status.text:find("5|r pets", 1, true) ~= nil, UI.frame.status.text)
end)

H.try("toggling closes the window", function()
  local _, UI = open()
  UI:Toggle()
  H.check("hidden", not UI:IsShown())
end)

H.try("a journal change while open rescans after a short wait", function()
  local ctx, UI = open()
  ctx.pets[#ctx.pets + 1] = { petID = "BattlePet-0-0099", speciesID = 80, level = 1, rarity = 4, health = 160, power = 12, speed = 10 }
  ctx.fire("NEW_PET_ADDED")
  H.eq("not yet", #rows(UI.CollectionTab), 5)
  ctx.advance(1)
  H.eq("new pet listed", #rows(UI.CollectionTab), 6)
end)

H.section("Collection tab")

H.try("every pet gets a row, named in its rarity colour", function()
  local _, UI = open()
  local r = rows(UI.CollectionTab)
  H.eq("rows", #r, 5)
  H.check("coloured name", r[1].name.text:find("|cff", 1, true) == 1, r[1].name.text)
end)

H.try("clicking a row shows the pet card", function()
  local _, UI = open()
  local tab = UI.CollectionTab
  local row = rows(tab)[1]
  click(row)
  H.eq("card pet", tab.card.pet, row.item)
  H.check("selected highlight", row.selectedTex:IsShown())
end)

H.try("right-clicking a row opens the pet menu", function()
  local ctx, UI = open()
  click(rows(UI.CollectionTab)[1], "RightButton")
  local menu = ctx.lastContextMenu
  H.check("menu", menu ~= nil)
  H.check("summon entry", menu:Find("Summon") ~= nil)
  menu:Find("Summon").fn()
  H.eq("summoned", ctx.summoned[1], rows(UI.CollectionTab)[1].item.petID)
end)

H.try("hiding a species from the menu removes its pets from the list", function()
  local ctx, UI = open({ db = { ui = { sortKey = "name", sortDesc = false } } })
  local first = rows(UI.CollectionTab)[1].item -- a Bombay Cat
  click(rows(UI.CollectionTab)[1], "RightButton")
  ctx.lastContextMenu:Find("Hide this species").fn()
  H.eq("hidden", ctx.db.hidden[first.speciesID], true)
  H.eq("both cats gone", #rows(UI.CollectionTab), 3)
end)

H.try("searching narrows the list", function()
  local ctx, UI = open()
  local box = UI.CollectionTab.search
  box.text = "ragnar" -- "rag" alone would also match the Dragon family
  box.scripts.OnTextChanged(box, true)
  H.eq("one row", #rows(UI.CollectionTab), 1)
  H.eq("saved", ctx.db.ui.search, "ragnar")
end)

H.try("the filter menu filters, and its reset clears everything", function()
  local ctx, UI = open()
  local filter = UI.CollectionTab.filter
  local menu = filter:OpenMenu()
  menu:Find("Favorites only").set()
  H.eq("favorites only", #rows(UI.CollectionTab), 1)
  H.check("not default", not filter.isDefault())
  filter.reset()
  H.eq("all back", #rows(UI.CollectionTab), 5)
  H.check("default", filter.isDefault())
  H.eq("saved filters cleared", next(ctx.db.ui.filters), nil)
end)

H.try("quality checkboxes build a set filter", function()
  local ctx, UI = open()
  local menu = UI.CollectionTab.filter:OpenMenu()
  local quality = menu:Find("Quality")
  quality.entries[4].set() -- Rare
  H.eq("rare set", ctx.db.ui.filters.rarity[4], true)
  H.eq("three rare pets", #rows(UI.CollectionTab), 3)
  quality.entries[4].set()
  H.eq("unticked", ctx.db.ui.filters.rarity[4], nil)
end)

H.try("the sort menu changes the order", function()
  local ctx, UI = open()
  local menu = UI.CollectionTab.sort:OpenMenu()
  menu:Find("Name").set()
  H.eq("saved", ctx.db.ui.sortKey, "name")
  menu:Find("Highest first").set()
  H.eq("ascending now", ctx.db.ui.sortDesc, false)
  H.eq("first by name", rows(UI.CollectionTab)[1].item.name, "Bombay Cat")
end)

H.try("the card's favorite button flips the favorite", function()
  local ctx, UI = open()
  local tab = UI.CollectionTab
  local rabbitRow
  for _, r in ipairs(rows(tab)) do if r.item.name == "Thumper" then rabbitRow = r end end
  click(rabbitRow)
  tab.card.favorite.scripts.OnClick(tab.card.favorite)
  H.eq("favorite in game", ctx.petByID("BattlePet-0-0004").favorite, true)
end)

H.try("the card shows predicted stats for a pet below 25", function()
  local _, UI = open()
  local tab = UI.CollectionTab
  for _, r in ipairs(rows(tab)) do if r.item.petID == "BattlePet-0-0002" then click(r) end end
  H.eq("power now", tab.card.stats.power.value.text, 120)
  H.eq("power at 25", tab.card.stats.power.predicted.text, "→ 325")
end)

H.section("Missing tab")

H.try("missing species are listed and show a card", function()
  local _, UI = open(nil, "missing")
  local tab = UI.MissingTab
  local r = rows(tab)
  H.eq("one missing", #r, 1)
  click(r[1])
  H.eq("card species", tab.card.species.name, "Bel'ghast Pup")
  H.check("no summon for a pet you don't have", not tab.card.summon:IsShown())
end)

H.try("the source menu lists the source types", function()
  local _, UI = open(nil, "missing")
  local menu = UI.MissingTab.source:OpenMenu()
  H.check("Drop", menu:Find("Drop") ~= nil)
  H.check("All", menu:Find("All sources") ~= nil)
  menu:Find("Vendor").set()
  H.eq("no missing vendor pets", #rows(UI.MissingTab), 0)
end)

H.section("Teams tab")

H.try("New team saves your pets and asks for a name", function()
  local ctx, UI = open(nil, "teams")
  local tab = UI.TeamsTab
  tab.new.scripts.OnClick(tab.new)
  H.eq("saved", #ctx.db.teams, 1)
  H.eq("rename popup", ctx.popups[#ctx.popups].which, "PETJOURNALPLUS_RENAME_TEAM")
  H.eq("listed", #rows(tab), 1)
  H.eq("selected", tab.team, ctx.db.teams[1])
end)

H.try("the team detail shows each slot's pet", function()
  local ctx, UI = open(nil, "teams")
  local tab = UI.TeamsTab
  ctx.ns.Teams:SaveCurrent("Squirt")
  click(rows(tab)[1])
  H.check("slot 1 named", tab.detail.slots[1].name.text:find("Mechanical Squirrel", 1, true) ~= nil)
  H.check("loaded state", tab.detail.state.text:find("In your battle slots", 1, true) ~= nil)
  H.check("load disabled when already loaded", not tab.detail.load:IsEnabled())
end)

H.try("Assign my target follows your target", function()
  local ctx, UI = open(nil, "teams")
  local tab = UI.TeamsTab
  ctx.ns.Teams:SaveCurrent("Squirt")
  click(rows(tab)[1])
  H.check("disabled with no target", not tab.detail.assign:IsEnabled())
  ctx.setTarget(66352, "Aki the Chosen")
  H.check("enabled with a target", tab.detail.assign:IsEnabled())
  tab.detail.assign.scripts.OnClick(tab.detail.assign)
  H.eq("assigned", ctx.db.teams[1].npcs[66352], "Aki the Chosen")
  H.check("npc row shown", tab.detail.npcRows[1]:IsShown())
end)

H.try("typing an NPC ID assigns it", function()
  local ctx, UI = open(nil, "teams")
  local tab = UI.TeamsTab
  ctx.ns.Teams:SaveCurrent("Squirt")
  click(rows(tab)[1])
  tab.detail.npcBox.text = "12345"
  tab.detail.addNpc.scripts.OnClick(tab.detail.addNpc)
  H.eq("assigned", ctx.db.teams[1].npcs[12345], "NPC 12345")
end)

H.try("the delete popup removes the team from the list", function()
  local ctx, UI = open(nil, "teams")
  local tab = UI.TeamsTab
  local team = ctx.ns.Teams:SaveCurrent("Squirt")
  click(rows(tab)[1])
  tab.detail.delete.scripts.OnClick(tab.detail.delete)
  StaticPopupDialogs.PETJOURNALPLUS_DELETE_TEAM.OnAccept(nil, team.id)
  H.eq("gone", #rows(tab), 0)
  H.eq("detail cleared", tab.team, nil)
end)

H.section("Stats tab")

H.try("the stats tab lists spare copies and fills the summary", function()
  local _, UI = open(nil, "stats")
  local tab = UI.StatsTab
  H.eq("one spare", #rows(tab), 1)
  H.eq("total", tab.summary.total.text, "4 / 5")
  H.eq("percent", tab.summary.barText.text, "80%")
end)

H.try("clicking a pet in stats opens it on the Collection tab", function()
  local _, UI = open(nil, "stats")
  click(rows(UI.StatsTab)[1])
  H.eq("tab", UI.current, "collection")
  H.eq("card", UI.CollectionTab.card.pet.petID, "BattlePet-0-0002")
end)

H.section("Pet Journal button and options")

H.try("the button is added when the Collections window loads", function()
  local ctx = H.newEnv()
  _G.PetJournal = ctx.make("Frame", "PetJournal")
  ctx.fire("ADDON_LOADED", "Blizzard_Collections")
  local b = ctx.findButton("Journal Plus")
  H.check("button", b ~= nil)
  b.scripts.OnClick(b)
  H.check("opens the window", ctx.ns.UI:IsShown())
  _G.PetJournal = nil
end)

H.try("the options page uses Blizzard's settings controls", function()
  local ctx = H.newEnv()
  H.eq("category", ctx.settingsRegistered.name, "Pet Journal Plus")
  H.eq("load mode dropdown", ctx.settings.teamLoadMode.control, "dropdown")
  H.eq("three load modes", #ctx.settings.teamLoadMode.options(), 3)
  H.eq("journal checkbox", ctx.settings.journalButton.control, "checkbox")
end)

H.try("turning off the journal button hides it", function()
  local ctx = H.newEnv({ before = function(c) _G.PetJournal = c.make("Frame", "PetJournal") end })
  local b = ctx.findButton("Journal Plus")
  ctx.settings.journalButton:SetValue(false)
  H.check("hidden", not b:IsShown())
  _G.PetJournal = nil
end)

H.try("the window's Options button opens the settings page", function()
  local ctx, UI = open()
  local b = ctx.findButton("Options")
  b.scripts.OnClick(b)
  H.eq("opened", ctx.openedCategory, 777)
  H.check("window still open", UI:IsShown())
end)

H.try("the addon compartment toggles the window", function()
  local ctx = H.newEnv()
  PetJournalPlus_OnAddonCompartmentClick(nil, "LeftButton")
  H.check("open", ctx.ns.UI:IsShown())
  PetJournalPlus_OnAddonCompartmentClick(nil, "RightButton")
  H.eq("right-click opens options", ctx.openedCategory, 777)
end)

H.report()
