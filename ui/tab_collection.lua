-------------------------------------------------------------------------------
-- ui/tab_collection.lua — Every pet you own, with search, sort and filters
-------------------------------------------------------------------------------
local _, NS = ...

local W = NS.Widgets
local Tab = {}

local ipairs        = ipairs
local string_format = string.format

local function UIState() return NS.Data.db.ui end
local function Filters() return NS.Data.db.ui.filters end

local function SetFilter(key, value)
  Filters()[key] = value
  Tab:Refresh()
end

local function SetOf(key)
  return function()
    local f = Filters()
    if type(f[key]) ~= "table" then f[key] = {} end
    return f[key]
  end
end

local function RadioGroup(root, label, key, options)
  local sub = root:CreateButton(label)
  for _, o in ipairs(options) do
    sub:CreateRadio(o.text,
      function() return Filters()[key] == o.value end,
      function() SetFilter(key, o.value) end)
  end
end

local function BuildFilterMenu(_, root)
  local U, C = NS.Utils, NS.Config
  local refresh = function() Tab:Refresh() end

  root:CreateCheckbox("Favorites only",
    function() return Filters().favorites == true end,
    function() SetFilter("favorites", (not Filters().favorites) or nil) end)
  root:CreateCheckbox("Found in my current zone",
    function() return Filters().zone == true end,
    function() SetFilter("zone", (not Filters().zone) or nil) end)
  root:CreateDivider()

  RadioGroup(root, "Tradable", "tradable", {
    { text = "Any", value = nil }, { text = "Tradable", value = "yes" }, { text = "Not tradable", value = "no" },
  })
  RadioGroup(root, "Battle", "battle", {
    { text = "Any", value = nil }, { text = "Can battle", value = "yes" }, { text = "Can't battle", value = "no" },
  })

  local rarities = {}
  for i, name in ipairs(C.RARITY_NAMES) do rarities[i] = { value = i, text = U:RarityText(i, name) } end
  W:MenuSet(root, "Quality", SetOf("rarity"), rarities, refresh)

  local roles = {}
  for _, key in ipairs({ "power", "speed", "health", "balance" }) do
    roles[#roles + 1] = { value = key, text = C.ROLES[key] }
  end
  W:MenuSet(root, "Role", SetOf("role"), roles, refresh)

  local families = {}
  local n = (C_PetJournal.GetNumPetTypes and C_PetJournal.GetNumPetTypes()) or 10
  for i = 1, n do families[i] = { value = i, text = U:FamilyName(i) } end
  W:MenuSet(root, "Family", SetOf("family"), families, refresh)

  W:MenuSet(root, "Level", SetOf("level"), C.LEVEL_RANGES, refresh)
  W:MenuSet(root, "Copies owned", SetOf("quantity"), {
    { value = 1, text = "1 copy" }, { value = 2, text = "2 copies" }, { value = 3, text = "3 copies" },
  }, refresh)

  root:CreateDivider()
  root:CreateCheckbox("Show hidden species",
    function() return UIState().showHidden end,
    function() UIState().showHidden = not UIState().showHidden; Tab:Refresh() end)
end

local function BuildSortMenu(_, root)
  for _, s in ipairs(NS.Config.SORTS) do
    root:CreateRadio(s.text,
      function() return UIState().sortKey == s.value end,
      function() UIState().sortKey = s.value; Tab:Refresh() end)
  end
  root:CreateDivider()
  root:CreateCheckbox("Highest first",
    function() return UIState().sortDesc end,
    function() UIState().sortDesc = not UIState().sortDesc; Tab:Refresh() end)
end

function Tab:Build(pane)
  local L = NS.UI.LAYOUT

  self.search = W:SearchBox(pane, 170, function(text)
    UIState().search = text
    self:Refresh()
  end)
  self.search:SetPoint("TOPLEFT", L.headerX + 8, L.headerY - 2)
  self.search:SetText(UIState().search or "")

  self.sort = W:Dropdown(pane, 110, BuildSortMenu)
  self.sort:SetPoint("LEFT", self.search, "RIGHT", 8, 0)

  self.filter = W:FilterButton(pane, 90, BuildFilterMenu,
    function() return NS.Filters:ActiveCount(Filters()) == 0 and not UIState().showHidden end,
    function()
      UIState().filters = {}
      UIState().showHidden = false
      self:Refresh()
    end)
  self.filter:SetPoint("LEFT", self.sort, "RIGHT", 6, 0)

  local listInset = W:Inset(pane)
  listInset:SetPoint("TOPLEFT", L.listLeft, L.listTop)
  listInset:SetPoint("BOTTOMLEFT", L.listLeft, L.bottom)
  listInset:SetWidth(L.listWidth)

  local cardInset = W:Inset(pane)
  cardInset:SetPoint("TOPLEFT", listInset, "TOPRIGHT", 4, 0)
  cardInset:SetPoint("BOTTOMRIGHT", -6, L.bottom)
  self.card = NS.Card:Create(cardInset)

  self.count = W:Label(pane, "GameFontNormalSmall", "", "RIGHT")
  self.count:SetPoint("BOTTOMRIGHT", cardInset, "TOPRIGHT", -4, 8)

  self.list = W:List(listInset, W.PET_ROW_HEIGHT,
    function(b, pet, list) W:InitPetRow(b, pet, list) end,
    function(pet, mouse, button)
      self.card:ShowPet(pet)
      if mouse == "RightButton" then W:PetMenu(button, pet) end
    end)

  self.empty = W:Label(listInset, "GameFontDisable", "No pets match.", "CENTER")
  self.empty:SetPoint("CENTER")
end

function Tab:Refresh()
  if not self.list then return end
  local C = NS.Collection
  local items = NS.Filters:CollectionList(C.pets, UIState(), NS.Sources:CurrentZone())
  self.list:SetItems(items, true)
  self.empty:SetShown(#items == 0)
  self.count:SetText(string_format("Showing %d of %d", #items, #C.pets))

  -- Keep the card on the selected pet; the scan made new records, so match by ID.
  local sel = self.list.selected or self.card.pet
  local pet = sel and C.petsByID[sel.petID]
  if pet then
    self.list.selected = pet
    self.list:RefreshRows()
    self.card:ShowPet(pet)
  else
    self.card:Clear()
  end
  if self.filter.ValidateResetState then self.filter:ValidateResetState() end
end

NS.UI:AddTab("collection", COLLECTIONS or "Collection", Tab)
NS.UI.CollectionTab = Tab
