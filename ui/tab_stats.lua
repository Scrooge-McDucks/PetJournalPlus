-------------------------------------------------------------------------------
-- ui/tab_stats.lua — Collection totals, and lists of pets worth upgrading
-------------------------------------------------------------------------------
local _, NS = ...

local W = NS.Widgets
local Tab = {}

local ipairs        = ipairs
local math_max      = math.max
local string_format = string.format

local BAR_TEXTURE = "Interface\\TargetingFrame\\UI-StatusBar"

local function UIState() return NS.Data.db.ui end

local function Bar(parent, width, height, r, g, b)
  local bar = CreateFrame("StatusBar", nil, parent)
  bar:SetSize(width, height)
  bar:SetStatusBarTexture(BAR_TEXTURE)
  bar:SetStatusBarColor(r, g, b)
  bar:SetMinMaxValues(0, 1)
  local bg = bar:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(0, 0, 0, 0.5)
  return bar
end

local function BuildViewMenu(_, root)
  for _, v in ipairs(NS.Stats.VIEWS) do
    root:CreateRadio(v.text,
      function() return UIState().statsView == v.value end,
      function() UIState().statsView = v.value; Tab:Refresh() end)
  end
end

local function BuildSummary(self, inset)
  local s = {}
  self.summary = s

  s.header = W:Label(inset, "GameFontNormalLarge", "Species collected")
  s.header:SetPoint("TOPLEFT", 14, -14)
  s.total = W:Label(inset, "GameFontHighlightLarge", "", "RIGHT")
  s.total:SetPoint("TOPRIGHT", -14, -14)
  s.bar = Bar(inset, 430, 16, 1, 0.82, 0)
  s.bar:SetPoint("TOPLEFT", s.header, "BOTTOMLEFT", 0, -8)
  s.bar:SetPoint("RIGHT", -14, 0)
  s.barText = W:Label(s.bar, "GameFontHighlightSmall", "", "CENTER")
  s.barText:SetPoint("CENTER")

  s.facts = W:Label(inset, "GameFontHighlight")
  s.facts:SetPoint("TOPLEFT", s.bar, "BOTTOMLEFT", 0, -12)
  s.facts:SetSpacing(4)

  -- Left column: pets by quality. Right column: species by family.
  s.qualityHeader = W:Label(inset, "GameFontNormal", "Pets by quality")
  s.qualityHeader:SetPoint("TOPLEFT", 14, -120)
  s.quality = {}
  for i = 1, #NS.Config.RARITY_NAMES do
    local row = {}
    row.label = W:Label(inset, "GameFontHighlightSmall")
    row.label:SetPoint("TOPLEFT", 14, -142 - (i - 1) * 22)
    row.label:SetWidth(80)
    row.bar = Bar(inset, 110, 12, NS.Utils:RarityRGB(i))
    row.bar:SetPoint("LEFT", row.label, "RIGHT", 4, 0)
    row.count = W:Label(inset, "GameFontHighlightSmall", "", "RIGHT")
    row.count:SetPoint("LEFT", row.bar, "RIGHT", 6, 0)
    row.count:SetWidth(36)
    s.quality[i] = row
  end

  s.familyHeader = W:Label(inset, "GameFontNormal", "Species by family")
  s.familyHeader:SetPoint("TOPLEFT", 250, -120)
  s.families = {}
  for i = 1, 10 do
    local row = {}
    row.icon = inset:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(18, 18)
    row.icon:SetPoint("TOPLEFT", 250, -140 - (i - 1) * 24)
    row.label = W:Label(inset, "GameFontHighlightSmall")
    row.label:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.label:SetWidth(70)
    row.bar = Bar(inset, 70, 12, 0.25, 0.6, 1)
    row.bar:SetPoint("LEFT", row.label, "RIGHT", 2, 0)
    row.count = W:Label(inset, "GameFontHighlightSmall", "", "RIGHT")
    row.count:SetPoint("LEFT", row.bar, "RIGHT", 4, 0)
    row.count:SetWidth(58)
    s.families[i] = row
  end
end

function Tab:Build(pane)
  local L = NS.UI.LAYOUT

  self.view = W:Dropdown(pane, 170, BuildViewMenu)
  self.view:SetPoint("TOPLEFT", L.headerX + 8, L.headerY)
  self.help = W:Label(pane, "GameFontDisableSmall")
  self.help:SetPoint("LEFT", self.view, "RIGHT", 10, 0)
  self.help:SetWidth(L.listWidth - 190)
  self.help:SetMaxLines(2)

  local listInset = W:Inset(pane)
  listInset:SetPoint("TOPLEFT", L.listLeft, L.listTop)
  listInset:SetPoint("BOTTOMLEFT", L.listLeft, L.bottom)
  listInset:SetWidth(L.listWidth)

  local summaryInset = W:Inset(pane)
  summaryInset:SetPoint("TOPLEFT", listInset, "TOPRIGHT", 4, 0)
  summaryInset:SetPoint("BOTTOMRIGHT", -6, L.bottom)
  BuildSummary(self, summaryInset)

  self.list = W:List(listInset, W.PET_ROW_HEIGHT,
    function(b, pet, list) W:InitPetRow(b, pet, list) end,
    function(pet, mouse, button)
      if mouse == "RightButton" then
        W:PetMenu(button, pet)
      else
        -- Open the pet on the Collection tab, where the full card lives.
        NS.UI.CollectionTab.list.selected = pet
        NS.UI.CollectionTab.card.pet = pet
        NS.UI:SelectTab("collection")
      end
    end)
  self.empty = W:Label(listInset, "GameFontDisable", "Nothing to upgrade here.", "CENTER")
  self.empty:SetPoint("CENTER")
end

function Tab:Refresh()
  if not self.list then return end
  local C, U = NS.Collection, NS.Utils
  local info = NS.Stats:ViewInfo(UIState().statsView)
  self.help:SetText(info.help)
  local items = NS.Stats:List(info.value, C)
  self.list:SetItems(items, true)
  self.empty:SetShown(#items == 0)

  local sum = NS.Stats:Summary(C)
  local s = self.summary
  s.total:SetText(string_format("%d / %d", sum.speciesOwned, sum.speciesTotal))
  local pct = sum.speciesTotal > 0 and sum.speciesOwned / sum.speciesTotal or 0
  s.bar:SetValue(pct)
  s.barText:SetText(string_format("%d%%", math.floor(pct * 100 + 0.5)))
  s.facts:SetText(string_format("Pets owned: |cffffffff%d|r     Level 25: |cffffffff%d|r     Rare or better: |cffffffff%d|r",
    sum.petsOwned, sum.maxLevel, sum.rareOrBetter))

  local most = 1
  for _, n in ipairs(sum.byRarity) do most = math_max(most, n) end
  for i, row in ipairs(s.quality) do
    local n = sum.byRarity[i] or 0
    row.label:SetText(U:RarityText(i, NS.Config.RARITY_NAMES[i]))
    row.bar:SetValue(n / most)
    row.count:SetText(n)
  end

  for i, row in ipairs(s.families) do
    local fam = sum.families[i] or { owned = 0, total = 0 }
    row.icon:SetTexture(U:FamilyIcon(i))
    row.label:SetText(U:FamilyName(i))
    row.bar:SetValue(fam.total > 0 and fam.owned / fam.total or 0)
    row.count:SetText(string_format("%d/%d", fam.owned, fam.total))
  end
end

NS.UI:AddTab("stats", STATISTICS or "Stats", Tab)
NS.UI.StatsTab = Tab
