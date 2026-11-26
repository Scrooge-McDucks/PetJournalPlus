-------------------------------------------------------------------------------
-- ui/tab_missing.lua — Pets you don't own yet, and where to get them
-------------------------------------------------------------------------------
local _, NS = ...

local W = NS.Widgets
local Tab = {}

local ipairs        = ipairs
local string_format = string.format

local function UIState() return NS.Data.db.ui end

local function BuildSourceMenu(_, root)
  local ui = UIState()
  root:CreateRadio("All sources",
    function() return ui.missSource == "all" end,
    function() ui.missSource = "all"; Tab:Refresh() end)
  for _, t in ipairs(NS.Sources:Types(NS.Collection.speciesList)) do
    root:CreateRadio(t,
      function() return ui.missSource == t end,
      function() ui.missSource = t; Tab:Refresh() end)
  end
end

local function BuildFilterMenu(_, root)
  local ui = UIState()
  root:CreateCheckbox("Found in my current zone",
    function() return ui.missZoneOnly end,
    function() ui.missZoneOnly = not ui.missZoneOnly; Tab:Refresh() end)
  root:CreateCheckbox("Include pets you can no longer get",
    function() return ui.missUnobtainable end,
    function() ui.missUnobtainable = not ui.missUnobtainable; Tab:Refresh() end)
end

function Tab:Build(pane)
  local L = NS.UI.LAYOUT

  self.search = W:SearchBox(pane, 170, function(text)
    UIState().missSearch = text
    self:Refresh()
  end)
  self.search:SetPoint("TOPLEFT", L.headerX + 8, L.headerY - 2)
  self.search:SetText(UIState().missSearch or "")

  self.source = W:Dropdown(pane, 130, BuildSourceMenu)
  self.source:SetPoint("LEFT", self.search, "RIGHT", 8, 0)

  self.filter = W:FilterButton(pane, 90, BuildFilterMenu,
    function() local ui = UIState(); return not ui.missZoneOnly and not ui.missUnobtainable end,
    function()
      local ui = UIState()
      ui.missZoneOnly, ui.missUnobtainable = false, false
      self:Refresh()
    end)
  self.filter:SetPoint("LEFT", self.source, "RIGHT", 6, 0)

  local listInset = W:Inset(pane)
  listInset:SetPoint("TOPLEFT", L.listLeft, L.listTop)
  listInset:SetPoint("BOTTOMLEFT", L.listLeft, L.bottom)
  listInset:SetWidth(L.listWidth)

  local cardInset = W:Inset(pane)
  cardInset:SetPoint("TOPLEFT", listInset, "TOPRIGHT", 4, 0)
  cardInset:SetPoint("BOTTOMRIGHT", -6, L.bottom)
  self.card = NS.Card:Create(cardInset)

  self.zone = W:Label(pane, "GameFontNormalSmall", "", "RIGHT")
  self.zone:SetPoint("BOTTOMRIGHT", cardInset, "TOPRIGHT", -4, 8)

  self.list = W:List(listInset, W.PET_ROW_HEIGHT,
    function(b, sp, list) W:InitSpeciesRow(b, sp, list) end,
    function(sp) self.card:ShowSpecies(sp) end)

  self.empty = W:Label(listInset, "GameFontDisable", "Nothing missing here. Nice!", "CENTER")
  self.empty:SetPoint("CENTER")
end

function Tab:Refresh()
  if not self.list then return end
  local C = NS.Collection
  local zone = NS.Sources:CurrentZone()
  local ui = UIState()
  -- A source type from an older scan may not exist any more.
  if ui.missSource ~= "all" then
    local ok = false
    for _, t in ipairs(NS.Sources:Types(C.speciesList)) do if t == ui.missSource then ok = true end end
    if not ok then ui.missSource = "all" end
  end
  local items = NS.Filters:MissingList(C.speciesList, ui, zone)
  self.list:SetItems(items, true)
  self.empty:SetShown(#items == 0)
  self.zone:SetText(string_format("%d missing%s", #items,
    (ui.missZoneOnly and zone) and (" in " .. zone) or ""))
  self.source:GenerateMenu()

  local sel = self.list.selected or self.card.species
  local sp = sel and C.species[sel.speciesID]
  if sp and sp.owned == 0 then
    self.list.selected = sp
    self.list:RefreshRows()
    self.card:ShowSpecies(sp)
  else
    self.card:Clear()
  end
  if self.filter.ValidateResetState then self.filter:ValidateResetState() end
end

NS.UI:AddTab("missing", "Missing", Tab)
NS.UI.MissingTab = Tab
