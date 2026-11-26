-------------------------------------------------------------------------------
-- wow_stub.lua — a fake World of Warcraft client, good enough to run
-- Pet Journal Plus
--
-- The real game is not available in CI, so this file installs stand-ins for
-- every global the addon touches (CreateFrame, C_PetJournal, Settings, the
-- ScrollBox and menu APIs, ...) and returns a handle, H, that tests use to
-- drive the world: fire events, change the target, and check results.
--
-- The fake pet journal is a real model: its filters really hide entries from
-- GetNumPets/GetPetInfoByIndex, so tests prove the addon opens them up and
-- puts them back.
--
-- Usage from a test file:
--     local H = dofile(TESTS_DIR .. "/wow_stub.lua")
--     local ctx = H.newEnv({ db = { teamLoadMode = "auto" } })
--     H.try("name", function() H.eq("x", ctx.db.teamLoadMode, "auto") end)
--     H.report()
--
-- ADDON_DIR and TESTS_DIR are injected by run_tests.py.
-------------------------------------------------------------------------------

local H = {}

-- Keep the real print before the addon's chat output replaces it.
H.out = print

-------------------------------------------------------------------------------
-- Assertions
-------------------------------------------------------------------------------

H.passed, H.failed = 0, 0

function H.section(name)
  H.out("\n  " .. name)
end

function H.check(name, cond, extra)
  if cond then
    H.passed = H.passed + 1
    H.out("    PASS  " .. name)
  else
    H.failed = H.failed + 1
    H.out("    FAIL  " .. name .. (extra ~= nil and ("  [" .. tostring(extra) .. "]") or ""))
  end
end

function H.eq(name, got, want)
  H.check(name, got == want, "got " .. tostring(got) .. ", want " .. tostring(want))
end

-- Run one test. An unexpected Lua error counts as a failure, not a crash.
function H.try(name, fn)
  local ok, err = pcall(fn)
  if not ok then H.check(name, false, err) else H.check(name, true) end
end

function H.report()
  H.out(string.format("\n  %d passed, %d failed", H.passed, H.failed))
  TEST_FAILURES = (TEST_FAILURES or 0) + H.failed
end

-- A value the stubbed client treats as secret (Midnight).
function H.secret(v)
  return { __secret = true, value = v }
end

-------------------------------------------------------------------------------
-- Default pet data
-------------------------------------------------------------------------------

-- Species: petType 1 Humanoid .. 10 Mechanical. Abilities: 6 IDs, learned
-- at levels 1, 2, 4, 10, 15, 20.
function H.defaultSpecies()
  return {
    [39] = { name = "Mechanical Squirrel", petType = 10, source = "|cFFFFD200Profession: |rEngineering",
             canBattle = true, tradable = false, displayID = 391 },
    [40] = { name = "Bombay Cat", petType = 2, source = "|cFFFFD200Vendor: |rDonni Anthania\n|cFFFFD200Zone: |rElwynn Forest",
             canBattle = true, tradable = true, displayID = 401 },
    [50] = { name = "Rabbit", petType = 5, source = "|cFFFFD200Pet Battle: |rElwynn Forest, Westfall, Duskwood",
             canBattle = true, tradable = false, isWild = true, displayID = 501 },
    [60] = { name = "Lil' Ragnaros", petType = 7, source = "Pet Store",
             canBattle = true, tradable = true, displayID = 601 },
    [70] = { name = "Ancient Companion", petType = 6, source = "|cFFFFD200Promotion: |rRetired",
             canBattle = false, tradable = false, obtainable = false, displayID = 701 },
    [80] = { name = "Bel'ghast Pup", petType = 3, source = "|cFFFFD200Drop: |rBel'ghast\n|cFFFFD200Zone: |rSuramar",
             canBattle = true, tradable = true, displayID = 801 },
  }
end

-- Owned pets. Stats are what GetPetStats returns (max health, power, speed, rarity).
function H.defaultPets()
  return {
    { petID = "BattlePet-0-0001", speciesID = 39, level = 25, rarity = 4, health = 1546, power = 289, speed = 289 },
    { petID = "BattlePet-0-0002", speciesID = 40, level = 10, rarity = 3, health = 520, power = 120, speed = 80, favorite = true },
    { petID = "BattlePet-0-0003", speciesID = 40, level = 25, rarity = 4, health = 1400, power = 260, speed = 300 },
    { petID = "BattlePet-0-0004", speciesID = 50, level = 5, rarity = 2, health = 250, power = 40, speed = 60, customName = "Thumper" },
    { petID = "BattlePet-0-0005", speciesID = 60, level = 25, rarity = 4, health = 1400, power = 340, speed = 240 },
  }
end

-------------------------------------------------------------------------------
-- The client
-------------------------------------------------------------------------------

local function newClient(opts)
  local ctx = {
    frames = {},          -- every frame or widget created, in order
    printed = {},         -- every line the addon printed
    clock = 0,            -- fake GetTime()
    timers = {},          -- pending C_Timer.After callbacks
    popups = {},          -- StaticPopup_Show calls: { which, text1, text2, data }
    hiddenPopups = {},
    summoned = {},
    target = opts.target, -- { guid, name }
    combat = opts.combat or false,
    inBattle = opts.inBattle or false,
    loadedAddons = opts.loadedAddons or {},
    settings = {},        -- registered Settings controls
    uiPanels = {},
    loadoutSets = 0,
  }

  -- Pet journal state -------------------------------------------------------
  local species = opts.species or H.defaultSpecies()
  for id, sp in pairs(species) do
    sp.speciesID = id
    sp.icon = sp.icon or ("icon" .. id)
    if sp.obtainable == nil then sp.obtainable = true end
    sp.abilities = sp.abilities or { id * 10 + 1, id * 10 + 2, id * 10 + 3, id * 10 + 4, id * 10 + 5, id * 10 + 6 }
  end
  local pets = opts.pets or H.defaultPets()
  ctx.species, ctx.pets = species, pets
  ctx.journal = {
    collected = true, notCollected = not opts.hideUncollected,
    types = {}, sources = {}, search = opts.search,
  }
  for i = 1, 10 do ctx.journal.types[i] = not (opts.uncheckedType == i) end
  for i = 1, 12 do ctx.journal.sources[i] = true end
  ctx.loadout = opts.loadout or {
    { petID = "BattlePet-0-0001", abilities = { 391, 392, 393 } },
    { petID = "BattlePet-0-0003", abilities = { 401, 405, 403 } },
    { petID = "BattlePet-0-0005", abilities = { 601, 602, 606 } },
  }

  local function petByID(id)
    for _, p in ipairs(pets) do if p.petID == id then return p end end
  end
  ctx.petByID = petByID

  local function ownedCount(speciesID)
    local n = 0
    for _, p in ipairs(pets) do if p.speciesID == speciesID then n = n + 1 end end
    return n
  end

  -- The entries the journal currently lists, honouring its filters.
  local function visibleEntries()
    local j = ctx.journal
    local out = {}
    local function passes(sp)
      if not j.types[sp.petType] then return false end
      if j.search and j.search ~= "" and not sp.name:lower():find(j.search:lower(), 1, true) then return false end
      return true
    end
    if j.collected then
      for _, p in ipairs(pets) do
        if passes(species[p.speciesID]) then out[#out + 1] = { pet = p, sp = species[p.speciesID] } end
      end
    end
    if j.notCollected then
      local ids = {}
      for id in pairs(species) do ids[#ids + 1] = id end
      table.sort(ids)
      for _, id in ipairs(ids) do
        if ownedCount(id) == 0 and passes(species[id]) then out[#out + 1] = { sp = species[id] } end
      end
    end
    return out
  end

  local function fireLater(event)
    ctx.pendingEvents = ctx.pendingEvents or {}
    ctx.pendingEvents[#ctx.pendingEvents + 1] = event
  end

  _G.LE_PET_JOURNAL_FILTER_COLLECTED = 1
  _G.LE_PET_JOURNAL_FILTER_NOT_COLLECTED = 2
  _G.C_PetJournal = {
    GetNumPets = function()
      local n = #visibleEntries()
      return n, #pets
    end,
    GetPetInfoByIndex = function(i)
      local e = visibleEntries()[i]
      if not e then return nil end
      local sp, p = e.sp, e.pet
      return p and p.petID or nil, sp.speciesID, p ~= nil, p and p.customName or "", p and p.level or 1,
        p and p.favorite or false, false, sp.name, sp.icon, sp.petType, sp.speciesID * 100,
        sp.source, "About " .. sp.name, sp.isWild or false, sp.canBattle, sp.tradable, false, sp.obtainable
    end,
    GetPetInfoByPetID = function(id)
      local p = petByID(id)
      if not p then return nil end
      local sp = species[p.speciesID]
      return p.speciesID, p.customName, p.level, 0, 100, sp.displayID, p.favorite, sp.name, sp.icon, sp.petType
    end,
    GetPetInfoBySpeciesID = function(id)
      local sp = species[id]
      if not sp then return nil end
      return sp.name, sp.icon, sp.petType, id * 100, sp.source, "About " .. sp.name,
        sp.isWild, sp.canBattle, sp.tradable, false, sp.obtainable, sp.displayID
    end,
    GetPetStats = function(id)
      local p = petByID(id)
      if not p then return nil end
      return p.health, p.health, p.power, p.speed, p.rarity
    end,
    GetNumCollectedInfo = function(id) return ownedCount(id), 3 end,
    GetPetAbilityList = function(id)
      local sp = species[id]
      if not sp then return {}, {} end
      local ids = {}
      for i, a in ipairs(sp.abilities) do ids[i] = a end
      return ids, { 1, 2, 4, 10, 15, 20 }
    end,
    GetPetAbilityInfo = function(id) return "Ability " .. id, "abilityIcon" .. id, 1 end,
    GetPetLoadOutInfo = function(slot)
      local l = ctx.loadout[slot]
      if not l or not l.petID then return nil end
      return l.petID, l.abilities[1], l.abilities[2], l.abilities[3], false
    end,
    SetPetLoadOutInfo = function(slot, petID)
      ctx.loadoutSets = ctx.loadoutSets + 1
      ctx.loadout[slot] = { petID = petID, abilities = {} }
      local sp = species[petByID(petID).speciesID]
      -- A newly slotted pet starts on its first three abilities.
      ctx.loadout[slot].abilities = { sp.abilities[1], sp.abilities[2], sp.abilities[3] }
      fireLater("PET_JOURNAL_LIST_UPDATE")
    end,
    SetAbility = function(slot, index, abilityID)
      ctx.loadout[slot].abilities[index] = abilityID
    end,
    SetFavorite = function(id, v)
      local p = petByID(id)
      if p then p.favorite = v == 1 end
      fireLater("PET_JOURNAL_LIST_UPDATE")
    end,
    SummonPetByGUID = function(id) ctx.summoned[#ctx.summoned + 1] = id end,

    IsFilterChecked = function(f)
      if f == 1 then return ctx.journal.collected end
      return ctx.journal.notCollected
    end,
    SetFilterChecked = function(f, v)
      if f == 1 then ctx.journal.collected = v else ctx.journal.notCollected = v end
      fireLater("PET_JOURNAL_LIST_UPDATE")
    end,
    GetNumPetTypes = function() return 10 end,
    GetNumPetSources = function() return 12 end,
    IsPetTypeChecked = function(i) return ctx.journal.types[i] end,
    SetPetTypeFilter = function(i, v) ctx.journal.types[i] = v end,
    SetAllPetTypesChecked = function(v) for i = 1, 10 do ctx.journal.types[i] = v end end,
    IsPetSourceChecked = function(i) return ctx.journal.sources[i] end,
    SetPetSourceChecked = function(i, v) ctx.journal.sources[i] = v end,
    SetAllPetSourcesChecked = function(v) for i = 1, 12 do ctx.journal.sources[i] = v end end,
    SetSearchFilter = function(s) ctx.journal.search = s end,
    ClearSearchFilter = function() ctx.journal.search = nil end,
  }

  -- Widgets ---------------------------------------------------------------
  local Widget = {}
  local mt = {}
  mt.__index = function(_, k)
    if Widget[k] then return Widget[k] end
    -- Any unstubbed widget method (Capitalised, like the real API) is a no-op;
    -- data fields (lowercase) are simply absent.
    if type(k) == "string" and k:match("^%u") then return function() end end
    return nil
  end

  local function newWidget(kind, name, template, parent)
    local o = {
      kind = kind, name = name, template = template, parent = parent,
      scripts = {}, events = {}, shown = true, enabled = true,
      value = 0, checked = false, text = "", id = 0,
    }
    return setmetatable(o, mt)
  end

  function Widget.SetScript(self, k, fn) self.scripts[k] = fn end
  function Widget.HookScript(self, k, fn)
    local old = self.scripts[k]
    self.scripts[k] = function(...)
      if old then old(...) end
      fn(...)
    end
  end
  function Widget.GetScript(self, k) return self.scripts[k] end
  function Widget.RegisterEvent(self, e) self.events[e] = true end
  function Widget.UnregisterEvent(self, e) self.events[e] = nil end
  function Widget.SetValue(self, v) self.value = v end
  function Widget.GetValue(self) return self.value end
  function Widget.SetChecked(self, v) self.checked = v end
  function Widget.GetChecked(self) return self.checked end
  function Widget.SetText(self, t) self.text = t end
  function Widget.GetText(self) return self.text end
  function Widget.SetID(self, v) self.id = v end
  function Widget.GetID(self) return self.id end
  function Widget.SetEnabled(self, v) self.enabled = v and true or false end
  function Widget.IsEnabled(self) return self.enabled end
  function Widget.SetTexture(self, t) self.texture = t end
  function Widget.SetAtlas(self, a) self.atlas = a end
  function Widget.Show(self)
    local was = self.shown
    self.shown = true
    if not was and self.scripts.OnShow then self.scripts.OnShow(self) end
  end
  function Widget.Hide(self)
    local was = self.shown
    self.shown = false
    if was and self.scripts.OnHide then self.scripts.OnHide(self) end
  end
  function Widget.IsShown(self) return self.shown end
  function Widget.SetShown(self, v) if v then self:Show() else self:Hide() end end
  function Widget.GetParent(self) return self.parent end
  function Widget.SetupMenu(self, fn) self.menuFn = fn end
  function Widget.SetIsDefaultCallback(self, fn) self.isDefault = fn end
  function Widget.SetDefaultCallback(self, fn) self.reset = fn end
  -- Build the dropdown's menu the way the game does when it's clicked.
  function Widget.OpenMenu(self)
    local root = H.newMenu("root")
    self.menuFn(self, root)
    return root
  end
  function Widget.CreateFontString(self) return ctx.make("FontString", nil, nil, self) end
  function Widget.CreateTexture(self) return ctx.make("Texture", nil, nil, self) end

  -- ScrollBox: every item gets a row frame, initialised through the view.
  function Widget.SetDataProvider(self, provider)
    self.provider = provider
    self.rows = {}
    local view = self.view
    for i, item in ipairs(provider.items) do
      local row = self.pool and self.pool[i]
      if not row then
        row = ctx.make("Button", nil, nil, self)
        self.pool = self.pool or {}
        self.pool[i] = row
      end
      if view and view.init then view.init(row, item) end
      self.rows[i] = row
    end
  end
  function Widget.ForEachFrame(self, fn)
    for _, row in ipairs(self.rows or {}) do fn(row) end
  end

  function ctx.make(kind, name, template, parent)
    local o = newWidget(kind, name, template, parent)
    ctx.frames[#ctx.frames + 1] = o
    return o
  end

  -- Globals -------------------------------------------------------------------
  _G.CreateFrame = function(kind, name, parent, template)
    local o = ctx.make(kind, name, template, parent)
    if name then _G[name] = o end
    if template == "SearchBoxTemplate" then o.clearButton = ctx.make("Button", nil, nil, o) end
    return o
  end
  _G.UIParent = newWidget("UIParent")
  _G.GameTooltip = newWidget("GameTooltip")
  _G.GameTooltip_Hide = function() end
  _G.UIPanelWindows = {}
  _G.ShowUIPanel = function(f) ctx.uiPanels[#ctx.uiPanels + 1] = f; f:Show() end
  _G.HideUIPanel = function(f) f:Hide() end
  _G.SettingsPanel = newWidget("SettingsPanel")
  _G.PlaySound = function() end
  _G.SOUNDKIT = {}
  _G.PanelTemplates_SetNumTabs = function(f, n) f.numTabs = n end
  _G.PanelTemplates_SetTab = function(f, i) f.selectedTab = i end
  _G.PanelTemplates_TabResize = function() end
  _G.PET_TYPE_SUFFIX = { "Humanoid", "Dragon", "Flying", "Undead", "Critter", "Magical", "Elemental", "Beast", "Water", "Mechanical" }
  for i, s in ipairs(_G.PET_TYPE_SUFFIX) do _G["BATTLE_PET_NAME_" .. i] = s end
  _G.C_Texture = { GetAtlasInfo = function(a) return a ~= "MissingAtlas" and {} or nil end }

  _G.CreateScrollBoxListLinearView = function()
    return {
      SetElementExtent = function() end,
      SetElementInitializer = function(self, _, fn) self.init = fn end,
    }
  end
  _G.ScrollUtil = { InitScrollBoxListWithScrollBar = function(box, _, view) box.view = view end }
  _G.CreateDataProvider = function(items) return { items = items } end
  _G.ScrollBoxConstants = { RetainScrollPosition = true }

  -- Menus: a description tree tests can walk and click.
  local function newMenu(title)
    local m = { title = title, entries = {} }
    local function add(e) m.entries[#m.entries + 1] = e; return e end
    function m:CreateButton(text, fn)
      local sub = newMenu(text)
      sub.kind, sub.fn = "button", fn
      return add(sub)
    end
    function m:CreateCheckbox(text, isSet, set) return add({ kind = "checkbox", title = text, isSet = isSet, set = set }) end
    function m:CreateRadio(text, isSet, set) return add({ kind = "radio", title = text, isSet = isSet, set = set }) end
    function m:CreateDivider() return add({ kind = "divider" }) end
    function m:CreateTitle(text) return add({ kind = "title", title = text }) end
    function m:Find(text)
      for _, e in ipairs(self.entries) do if e.title == text then return e end end
    end
    return m
  end
  H.newMenu = newMenu
  _G.MenuUtil = {
    CreateContextMenu = function(owner, fn)
      local root = newMenu("context")
      fn(owner, root)
      ctx.lastContextMenu = root
    end,
  }

  _G.StaticPopupDialogs = {}
  _G.StaticPopup_Show = function(which, text1, text2, data)
    ctx.popups[#ctx.popups + 1] = { which = which, text1 = text1, text2 = text2, data = data }
  end
  _G.StaticPopup_Hide = function(which) ctx.hiddenPopups[#ctx.hiddenPopups + 1] = which end

  _G.Settings = {
    VarType = { String = "string", Boolean = "boolean", Number = "number" },
    RegisterVerticalLayoutCategory = function(name)
      local cat = { name = name, GetID = function() return 777 end }
      local layout = { initializers = {}, AddInitializer = function(self, i) self.initializers[#self.initializers + 1] = i end }
      ctx.settingsCategory, ctx.settingsLayout = cat, layout
      return cat, layout
    end,
    RegisterAddOnSetting = function(_, variable, key, tbl, varType, name, default)
      local s = { variable = variable, key = key, tbl = tbl, name = name, default = default }
      function s:SetValueChangedCallback(fn) self.onChange = fn end
      function s:SetValue(v) self.tbl[self.key] = v; if self.onChange then self.onChange(self, v) end end
      function s:GetVariable() return self.variable end
      ctx.settings[key] = s
      return s
    end,
    CreateCheckbox = function(_, s) s.control = "checkbox" end,
    CreateDropdown = function(_, s, options) s.control = "dropdown"; s.options = options end,
    CreateControlTextContainer = function()
      local c = { data = {} }
      function c:Add(v, t) self.data[#self.data + 1] = { value = v, label = t } end
      function c:GetData() return self.data end
      return c
    end,
    RegisterAddOnCategory = function(cat) ctx.settingsRegistered = cat end,
    OpenToCategory = function(id) ctx.openedCategory = id end,
  }
  _G.CreateSettingsButtonInitializer = function(name, text, fn) return { name = name, text = text, fn = fn } end

  _G.GetTime = function() return ctx.clock end
  _G.C_Timer = { After = function(sec, fn) ctx.timers[#ctx.timers + 1] = { at = ctx.clock + sec, fn = fn } end }
  _G.GetCursorPosition = function() return 0, 0 end
  _G.print = function(...)
    local t = {}
    for i = 1, select("#", ...) do t[i] = tostring((select(i, ...))) end
    ctx.printed[#ctx.printed + 1] = table.concat(t, " ")
  end
  _G.strsplit = function(sep, s, limit)
    local out, start = {}, 1
    while true do
      if limit and #out == limit - 1 then out[#out + 1] = s:sub(start); break end
      local i = s:find(sep, start, true)
      if not i then out[#out + 1] = s:sub(start); break end
      out[#out + 1] = s:sub(start, i - 1)
      start = i + #sep
    end
    return table.unpack(out)
  end
  _G.CopyTable = function(t)
    local function copy(x)
      if type(x) ~= "table" then return x end
      local r = {}
      for k, v in pairs(x) do r[k] = copy(v) end
      return r
    end
    return copy(t)
  end
  _G.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
  _G.issecretvalue = function(v) return type(v) == "table" and v.__secret == true end
  _G.UnitExists = function(u) return u == "target" and ctx.target ~= nil end
  _G.UnitGUID = function(u) return u == "target" and ctx.target and ctx.target.guid or nil end
  _G.UnitName = function(u) return u == "target" and ctx.target and ctx.target.name or nil end
  _G.InCombatLockdown = function() return ctx.combat end
  _G.C_PetBattles = { IsInBattle = function() return ctx.inBattle end }
  _G.GetRealZoneText = function() return ctx.zone or "Elwynn Forest" end
  _G.C_AddOns = { IsAddOnLoaded = function(n) return ctx.loadedAddons[n] == true end }
  _G.SlashCmdList = {}

  -- Helpers for tests ---------------------------------------------------------

  -- Fire a game event on every frame that registered for it.
  function ctx.fire(event, ...)
    for _, f in ipairs(ctx.frames) do
      if f.events[event] and f.scripts.OnEvent then f.scripts.OnEvent(f, event, ...) end
    end
  end

  -- Deliver journal events the fake API queued (the real client fires them a
  -- frame later, not inside the call).
  function ctx.flushEvents()
    local list = ctx.pendingEvents or {}
    ctx.pendingEvents = {}
    for _, e in ipairs(list) do ctx.fire(e) end
  end

  -- Advance the clock and run due timers.
  function ctx.advance(seconds)
    ctx.clock = ctx.clock + seconds
    local due, keep = {}, {}
    for _, t in ipairs(ctx.timers) do
      if t.at <= ctx.clock then due[#due + 1] = t else keep[#keep + 1] = t end
    end
    ctx.timers = keep
    for _, t in ipairs(due) do t.fn() end
  end

  function ctx.setTarget(npcID, name)
    if npcID then
      ctx.target = { guid = "Creature-0-1-2-3-" .. npcID .. "-0000ABCD", name = name or ("NPC " .. npcID) }
    else
      ctx.target = nil
    end
    ctx.fire("PLAYER_TARGET_CHANGED")
  end

  function ctx.countPrinted(needle)
    local n = 0
    for _, line in ipairs(ctx.printed) do
      if line:find(needle, 1, true) then n = n + 1 end
    end
    return n
  end

  function ctx.findWidget(pred)
    for _, f in ipairs(ctx.frames) do
      if pred(f) then return f end
    end
  end

  function ctx.findButton(text)
    return ctx.findWidget(function(f) return f.kind == "Button" and f.text == text end)
  end

  return ctx
end

-- Lua files listed in PetJournalPlus.toc, in load order.
function H.tocFiles()
  local f = assert(io.open(ADDON_DIR .. "/PetJournalPlus.toc", "rb"))
  local toc = f:read("*a")
  f:close()
  local files = {}
  for line in toc:gmatch("[^\r\n]+") do
    local s = line:match("^%s*(.-)%s*$")
    if s ~= "" and s:sub(1, 1) ~= "#" then
      files[#files + 1] = (s:gsub("\\", "/"))
    end
  end
  return files
end

-- Load every TOC file from the addon folder, fire PLAYER_LOGIN, and return
-- the client context.
-- opts: db (saved variables), species, pets, loadout, target, combat, inBattle,
--       hideUncollected, uncheckedType, search, loadedAddons, before(ctx)
function H.newEnv(opts)
  opts = opts or {}
  local ctx = newClient(opts)
  _G.PetJournalPlusDB = opts.db
  if opts.before then opts.before(ctx) end
  local ns = {}
  for _, file in ipairs(H.tocFiles()) do
    if file:match("%.lua$") then
      local chunk, err = loadfile(ADDON_DIR .. "/" .. file)
      assert(chunk, err)
      chunk("PetJournalPlus", ns)
    end
  end
  ctx.ns = ns
  ctx.fire("PLAYER_LOGIN")
  ctx.db = ns.Data.db
  return ctx
end

return H
