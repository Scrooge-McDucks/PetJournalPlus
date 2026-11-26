-------------------------------------------------------------------------------
-- ui/widgets.lua — Building blocks shared by every tab
-- Everything uses Blizzard's own templates and art so the window reads as
-- part of the game: inset panels, the ScrollBox list with the minimal
-- scroll bar, SearchBoxTemplate, and the 11.0+ dropdown and filter buttons.
-------------------------------------------------------------------------------
local _, NS = ...

NS.UI = NS.UI or {}
NS.Widgets = {}

local W = NS.Widgets

local ipairs = ipairs
local pcall  = pcall

-------------------------------------------------------------------------------
-- Art helpers
-------------------------------------------------------------------------------

--- Uses an atlas when the client has it, otherwise a plain colour, so a
--- renamed atlas in a future patch degrades instead of showing green squares.
function W:Atlas(tex, atlas, r, g, b, a)
  local info = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas)
  if info then
    tex:SetAtlas(atlas)
  else
    tex:SetColorTexture(r or 0, g or 0, b or 0, a or 0)
  end
  return tex
end

--- Battle pet family badge, the same art the Pet Journal list uses.
function W:SetFamilyIcon(tex, petType)
  local path = (GetPetTypeTexture and petType and GetPetTypeTexture(petType))
  if not path and PET_TYPE_SUFFIX and petType and PET_TYPE_SUFFIX[petType] then
    path = "Interface\\PetBattles\\PetIcon-" .. PET_TYPE_SUFFIX[petType]
  end
  if path then
    tex:SetTexture(path)
    tex:SetTexCoord(0.79687500, 0.49218750, 0.50390625, 0.65625000)
    tex:Show()
  else
    tex:Hide()
  end
end

-- Health / power / speed icons from the pet battle UI.
W.STAT_COORDS = {
  health = { 0.5, 1.0, 0.5, 1.0 },
  power  = { 0.0, 0.5, 0.0, 0.5 },
  speed  = { 0.0, 0.5, 0.5, 1.0 },
}

function W:SetStatIcon(tex, stat)
  tex:SetTexture("Interface\\PetBattles\\PetBattle-StatIcons")
  local c = self.STAT_COORDS[stat]
  tex:SetTexCoord(c[1], c[2], c[3], c[4])
end

-------------------------------------------------------------------------------
-- Frames
-------------------------------------------------------------------------------

function W:Inset(parent)
  return CreateFrame("Frame", nil, parent, "InsetFrameTemplate")
end

function W:Label(parent, font, text, justify)
  local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontNormal")
  fs:SetJustifyH(justify or "LEFT")
  if text then fs:SetText(text) end
  return fs
end

function W:Button(parent, text, width, height)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(width or 120, height or 22)
  b:SetText(text)
  return b
end

function W:Tooltip(owner, title, body)
  owner:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(type(title) == "function" and title() or title, 1, 1, 1)
    local text = type(body) == "function" and body() or body
    if text then GameTooltip:AddLine(text, nil, nil, nil, true) end
    GameTooltip:Show()
  end)
  owner:SetScript("OnLeave", GameTooltip_Hide)
end

--- Blizzard's search box (magnifier, grey hint, clear button).
--- onChange(text) fires as the player types.
function W:SearchBox(parent, width, onChange)
  local box = CreateFrame("EditBox", nil, parent, "SearchBoxTemplate")
  box:SetSize(width, 20)
  box:SetAutoFocus(false)
  -- HookScript keeps the template's own handler (hint text, clear button).
  box:HookScript("OnTextChanged", function(self, userInput)
    if userInput then onChange(self:GetText() or "") end
  end)
  box:HookScript("OnEscapePressed", function(self) self:ClearFocus() end)
  if box.clearButton then
    box.clearButton:HookScript("OnClick", function() onChange("") end)
  end
  return box
end

--- 11.0+ dropdown. setup(dropdown, rootDescription) builds the menu.
function W:Dropdown(parent, width, setup)
  local dd = CreateFrame("DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
  dd:SetWidth(width)
  dd:SetupMenu(setup)
  return dd
end

--- The "Filter" button used by the Collections journal, with its reset X.
--- isDefault() says whether every filter is off; reset() turns them all off.
function W:FilterButton(parent, width, setup, isDefault, reset)
  local ok, dd = pcall(CreateFrame, "DropdownButton", nil, parent, "WowStyle1FilterDropdownTemplate")
  if not ok or not dd then
    dd = CreateFrame("DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
  end
  dd:SetWidth(width)
  if dd.SetText then dd:SetText(FILTER or "Filter") end
  dd:SetupMenu(setup)
  if dd.SetIsDefaultCallback then dd:SetIsDefaultCallback(isDefault) end
  if dd.SetDefaultCallback then dd:SetDefaultCallback(reset) end
  return dd
end

--- Small helper: a set-valued filter as checkboxes in a menu.
function W:MenuSet(root, label, set, options, onChange)
  local sub = root:CreateButton(label)
  for _, o in ipairs(options) do
    sub:CreateCheckbox(o.text,
      function() return set()[o.value] == true end,
      function()
        local s = set()
        s[o.value] = (not s[o.value]) and true or nil
        onChange()
      end)
  end
  return sub
end

-------------------------------------------------------------------------------
-- Scrolling list
-------------------------------------------------------------------------------

--- A ScrollBox list with the minimal scroll bar, filling `inset`.
--- init(button, item, list) sets up a row; rows are recycled, so init must
--- set every field it uses. list.selected holds the clicked item.
function W:List(inset, rowHeight, init, onSelect)
  local list = { selected = nil, items = {} }

  local box = CreateFrame("Frame", nil, inset, "WowScrollBoxList")
  box:SetPoint("TOPLEFT", 4, -4)
  box:SetPoint("BOTTOMRIGHT", -22, 4)
  local bar = CreateFrame("EventFrame", nil, inset, "MinimalScrollBar")
  bar:SetPoint("TOPLEFT", box, "TOPRIGHT", 6, -2)
  bar:SetPoint("BOTTOMLEFT", box, "BOTTOMRIGHT", 6, 2)

  local view = CreateScrollBoxListLinearView()
  view:SetElementExtent(rowHeight)
  view:SetElementInitializer("Button", function(button, item)
    if not button.pjpReady then
      button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
      button:SetScript("OnClick", function(self, mouse)
        list.selected = self.item
        list:RefreshRows()
        if onSelect then onSelect(self.item, mouse, self) end
      end)
      button.pjpReady = true
    end
    button.item = item
    init(button, item, list)
  end)
  ScrollUtil.InitScrollBoxListWithScrollBar(box, bar, view)

  list.box, list.bar, list.view = box, bar, view

  function list:SetItems(items, keepScroll)
    self.items = items
    local found = false
    for _, it in ipairs(items) do if it == self.selected then found = true break end end
    if not found then self.selected = nil end
    local provider = CreateDataProvider(items)
    if keepScroll and ScrollBoxConstants then
      box:SetDataProvider(provider, ScrollBoxConstants.RetainScrollPosition)
    else
      box:SetDataProvider(provider)
    end
  end

  -- Re-run init on visible rows, e.g. after the selection moved.
  function list:RefreshRows()
    box:ForEachFrame(function(button) init(button, button.item, list) end)
  end

  return list
end

-------------------------------------------------------------------------------
-- Pet row, styled after the Pet Journal list entry
-------------------------------------------------------------------------------

W.PET_ROW_HEIGHT = 46

local function BuildPetRow(b)
  b.bg = W:Atlas(b:CreateTexture(nil, "BACKGROUND"), "PetList-ButtonBackground", 0.1, 0.1, 0.1, 0.6)
  b.bg:SetAllPoints()
  b.selectedTex = W:Atlas(b:CreateTexture(nil, "BORDER"), "PetList-ButtonSelect", 1, 0.82, 0, 0.18)
  b.selectedTex:SetAllPoints()
  local hl = b:CreateTexture(nil, "HIGHLIGHT")
  W:Atlas(hl, "PetList-ButtonHighlight", 1, 1, 1, 0.08)
  hl:SetAllPoints()

  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetSize(38, 38)
  b.icon:SetPoint("LEFT", 4, 0)
  b.iconBorder = b:CreateTexture(nil, "OVERLAY")
  b.iconBorder:SetTexture("Interface\\Common\\WhiteIconFrame")
  b.iconBorder:SetAllPoints(b.icon)

  b.fav = b:CreateTexture(nil, "OVERLAY", nil, 2)
  W:Atlas(b.fav, "PetJournal-FavoritesIcon", 1, 0.82, 0, 1)
  b.fav:SetSize(18, 18)
  b.fav:SetPoint("TOPLEFT", b.icon, "TOPLEFT", -6, 6)

  b.level = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  b.level:SetPoint("BOTTOMRIGHT", b.icon, "BOTTOMRIGHT", 0, 1)

  b.family = b:CreateTexture(nil, "ARTWORK")
  b.family:SetSize(90, 44)
  b.family:SetPoint("RIGHT", -2, 0)
  b.family:SetAlpha(0.8)

  b.name = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  b.name:SetPoint("TOPLEFT", b.icon, "TOPRIGHT", 10, -4)
  b.name:SetPoint("RIGHT", -60, 0)
  b.name:SetJustifyH("LEFT")
  b.name:SetWordWrap(false)

  b.sub = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  b.sub:SetPoint("TOPLEFT", b.name, "BOTTOMLEFT", 0, -4)
  b.sub:SetPoint("RIGHT", -60, 0)
  b.sub:SetJustifyH("LEFT")
  b.sub:SetWordWrap(false)

  b.pjpPetRow = true
end

--- Fills a row for an owned pet (record from collection.lua).
function W:InitPetRow(b, pet, list)
  if not b.pjpPetRow then BuildPetRow(b) end
  local U = NS.Utils
  local sp = pet.species
  b.icon:SetTexture(sp.icon)
  b.icon:SetDesaturated(pet.revoked)
  b.iconBorder:SetVertexColor(U:RarityRGB(pet.rarity))
  b.iconBorder:SetShown(pet.canBattle)
  b.fav:SetShown(pet.favorite)
  b.level:SetText(pet.canBattle and pet.level or "")
  W:SetFamilyIcon(b.family, sp.petType)

  b.name:SetText(U:RarityText(pet.rarity, pet.name))
  local bits = {}
  if pet.customName then bits[#bits + 1] = sp.name end
  if pet.breed then bits[#bits + 1] = pet.breed end
  if pet.role then bits[#bits + 1] = NS.Config.ROLES[pet.role] end
  if not pet.canBattle then bits[#bits + 1] = "Can't battle" end
  if NS.Data:IsHidden(pet.speciesID) then bits[#bits + 1] = "|cffff6666Hidden|r" end
  b.sub:SetText(table.concat(bits, "  ·  "))
  b.selectedTex:SetShown(list and list.selected == pet)
  b:SetAlpha(NS.Data:IsHidden(pet.speciesID) and 0.6 or 1)
end

--- Fills a row for a species you don't own (Missing tab).
function W:InitSpeciesRow(b, sp, list)
  if not b.pjpPetRow then BuildPetRow(b) end
  b.icon:SetTexture(sp.icon)
  b.icon:SetDesaturated(true)
  b.iconBorder:Hide()
  b.fav:Hide()
  b.level:SetText("")
  W:SetFamilyIcon(b.family, sp.petType)
  b.name:SetText("|cff9d9d9d" .. sp.name .. "|r")
  local where = sp.source.zones[1]
  local sub = sp.source.type
  if where then sub = sub .. "  ·  " .. where .. (#sp.source.zones > 1 and (" +" .. (#sp.source.zones - 1)) or "") end
  b.sub:SetText(sub)
  b.selectedTex:SetShown(list and list.selected == sp)
  b:SetAlpha(1)
end

-------------------------------------------------------------------------------
-- Pet context menu (right-click on an owned pet)
-------------------------------------------------------------------------------

function W:PetMenu(owner, pet)
  if not MenuUtil or not MenuUtil.CreateContextMenu then return end
  MenuUtil.CreateContextMenu(owner, function(_, root)
    root:CreateTitle(pet.name)
    root:CreateButton(SUMMON or "Summon", function() NS.UI:SummonPet(pet) end)
    root:CreateButton(pet.favorite and (BATTLE_PET_UNFAVORITE or "Remove favorite") or (BATTLE_PET_FAVORITE or "Set favorite"),
      function() NS.UI:ToggleFavorite(pet) end)
    local hidden = NS.Data:IsHidden(pet.speciesID)
    root:CreateButton(hidden and "Show this species" or "Hide this species",
      function() NS.UI:ToggleHidden(pet.speciesID) end)
  end)
end
