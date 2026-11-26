-------------------------------------------------------------------------------
-- ui/card.lua — The pet card on the right of the Collection, Missing and
-- Stats tabs: model, name, family, stats with predicted level 25 rare
-- values, abilities, and where the pet comes from.
-------------------------------------------------------------------------------
local _, NS = ...

NS.Card = {}

local W = NS.Widgets
local ipairs        = ipairs
local string_format = string.format

local ABILITY_SLOTS = 6

local function StatLine(parent, stat, anchor, x, y)
  local icon = parent:CreateTexture(nil, "ARTWORK")
  icon:SetSize(16, 16)
  icon:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", x, y)
  W:SetStatIcon(icon, stat)
  local value = W:Label(parent, "GameFontHighlight")
  value:SetPoint("LEFT", icon, "RIGHT", 6, 0)
  local predicted = W:Label(parent, "GameFontDisableSmall")
  predicted:SetPoint("LEFT", value, "RIGHT", 8, 0)
  return { icon = icon, value = value, predicted = predicted }
end

--- Builds a card inside `inset`. Returns an object with ShowPet, ShowSpecies, Clear.
function NS.Card:Create(inset)
  local card = {}
  local f = CreateFrame("Frame", nil, inset)
  f:SetAllPoints()
  card.frame = f

  -- Model stage
  local stage = CreateFrame("Frame", nil, f)
  stage:SetPoint("TOPLEFT", 4, -4)
  stage:SetPoint("TOPRIGHT", -4, -4)
  stage:SetHeight(200)
  local bg = stage:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetTexture("Interface\\FrameGeneral\\UI-Background-Marble", true, true)
  bg:SetHorizTile(true)
  bg:SetVertTile(true)
  local shade = stage:CreateTexture(nil, "BORDER")
  shade:SetAllPoints()
  shade:SetColorTexture(0, 0, 0, 0.35)

  local model = CreateFrame("PlayerModel", nil, stage)
  model:SetAllPoints()
  model:EnableMouse(true)
  model.rotation = 0.6
  model:SetScript("OnMouseDown", function(self, button)
    if button == "LeftButton" then self.dragX = GetCursorPosition() end
  end)
  model:SetScript("OnMouseUp", function(self) self.dragX = nil end)
  model:SetScript("OnUpdate", function(self)
    if self.dragX then
      local x = GetCursorPosition()
      self.rotation = self.rotation + (x - self.dragX) * 0.02
      self.dragX = x
      self:SetRotation(self.rotation)
    end
  end)
  card.model = model

  local hint = W:Label(stage, "GameFontDisableSmall", "Drag to rotate", "RIGHT")
  hint:SetPoint("BOTTOMRIGHT", -6, 4)

  -- Title block
  card.familyIcon = f:CreateTexture(nil, "ARTWORK")
  card.familyIcon:SetSize(30, 30)
  card.familyIcon:SetPoint("TOPLEFT", stage, "BOTTOMLEFT", 6, -10)
  card.name = W:Label(f, "GameFontHighlightLarge")
  card.name:SetPoint("TOPLEFT", card.familyIcon, "TOPRIGHT", 8, 0)
  card.name:SetPoint("RIGHT", f, "RIGHT", -10, 0)
  card.name:SetWordWrap(false)
  card.sub = W:Label(f, "GameFontNormalSmall")
  card.sub:SetPoint("TOPLEFT", card.name, "BOTTOMLEFT", 0, -3)
  card.sub:SetPoint("RIGHT", f, "RIGHT", -10, 0)

  -- Stats (owned pets)
  card.statsHeader = W:Label(f, "GameFontNormal", "Stats")
  card.statsHeader:SetPoint("TOPLEFT", card.familyIcon, "BOTTOMLEFT", 0, -12)
  card.statsNote = W:Label(f, "GameFontDisableSmall", "", "RIGHT")
  card.statsNote:SetPoint("RIGHT", f, "RIGHT", -10, 0)
  card.statsNote:SetPoint("TOP", card.statsHeader, "TOP", 0, 0)
  card.stats = {
    health = StatLine(f, "health", card.statsHeader, 0, -6),
  }
  card.stats.power = StatLine(f, "power", card.stats.health.icon, 0, -4)
  card.stats.speed = StatLine(f, "speed", card.stats.power.icon, 0, -4)

  -- Abilities: two rows of three, like the journal's ability picker
  card.abilityHeader = W:Label(f, "GameFontNormal", ABILITIES or "Abilities")
  card.abilityHeader:SetPoint("TOPLEFT", card.stats.speed.icon, "BOTTOMLEFT", 0, -12)
  card.abilities = {}
  for i = 1, ABILITY_SLOTS do
    local b = CreateFrame("Button", nil, f)
    b:SetSize(30, 30)
    local col, row = (i - 1) % 3, (i > 3) and 1 or 0
    b:SetPoint("TOPLEFT", card.abilityHeader, "BOTTOMLEFT", col * 36, -6 - row * 36)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.lock = W:Label(b, "NumberFontNormal", "", "CENTER")
    b.lock:SetPoint("CENTER")
    b:SetScript("OnEnter", function(self)
      if not self.abilityID then return end
      local name = C_PetJournal.GetPetAbilityInfo(self.abilityID)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText(name or "?", 1, 1, 1)
      if self.learnLevel then
        GameTooltip:AddLine(string_format("Learned at level %d", self.learnLevel), nil, nil, nil, true)
      end
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", GameTooltip_Hide)
    card.abilities[i] = b
  end

  -- Source and description, right of the stats
  card.sourceHeader = W:Label(f, "GameFontNormal", SOURCES or "Source")
  card.sourceHeader:SetPoint("TOPLEFT", card.familyIcon, "BOTTOMLEFT", 200, -12)
  card.source = W:Label(f, "GameFontHighlightSmall")
  card.source:SetPoint("TOPLEFT", card.sourceHeader, "BOTTOMLEFT", 0, -6)
  card.source:SetPoint("RIGHT", f, "RIGHT", -10, 0)
  card.source:SetJustifyV("TOP")
  card.source:SetSpacing(2)
  card.source:SetMaxLines(9)
  card.desc = W:Label(f, "GameFontNormalSmall")
  card.desc:SetPoint("TOPLEFT", card.source, "BOTTOMLEFT", 0, -10)
  card.desc:SetPoint("RIGHT", f, "RIGHT", -10, 0)
  card.desc:SetTextColor(0.8, 0.75, 0.6)
  card.desc:SetMaxLines(4)

  -- Actions
  card.summon = W:Button(f, SUMMON or "Summon", 110, 22)
  card.summon:SetPoint("BOTTOMLEFT", 8, 8)
  card.favorite = W:Button(f, "Favorite", 110, 22)
  card.favorite:SetPoint("LEFT", card.summon, "RIGHT", 6, 0)
  card.hide = W:Button(f, "Hide species", 110, 22)
  card.hide:SetPoint("LEFT", card.favorite, "RIGHT", 6, 0)
  card.summon:SetScript("OnClick", function() if card.pet then NS.UI:SummonPet(card.pet) end end)
  card.favorite:SetScript("OnClick", function() if card.pet then NS.UI:ToggleFavorite(card.pet) end end)
  card.hide:SetScript("OnClick", function()
    local id = (card.pet and card.pet.speciesID) or (card.species and card.species.speciesID)
    if id then NS.UI:ToggleHidden(id) end
  end)

  card.empty = W:Label(f, "GameFontDisable", "Select a pet to see its details.", "CENTER")
  card.empty:SetPoint("CENTER", 0, -40)

  local detail = { stage, card.familyIcon, card.name, card.sub, card.statsHeader, card.statsNote,
                   card.abilityHeader, card.sourceHeader, card.source, card.desc,
                   card.summon, card.favorite, card.hide }
  for _, s in pairs(card.stats) do detail[#detail + 1] = s.icon; detail[#detail + 1] = s.value; detail[#detail + 1] = s.predicted end
  for _, b in ipairs(card.abilities) do detail[#detail + 1] = b end

  local function SetDetailShown(shown)
    for _, r in ipairs(detail) do r:SetShown(shown) end
    card.empty:SetShown(not shown)
  end

  local function SetModel(displayID)
    model:ClearModel()
    if displayID and displayID > 0 then
      model:SetDisplayInfo(displayID)
      model:SetRotation(model.rotation)
    end
  end

  local function SetAbilities(speciesID, level, show)
    local ids, levels
    if show then ids, levels = C_PetJournal.GetPetAbilityList(speciesID) end
    card.abilityHeader:SetShown(show and ids and #ids > 0)
    for i, b in ipairs(card.abilities) do
      local id = ids and ids[i]
      b.abilityID, b.learnLevel = id, levels and levels[i]
      if id then
        local _, icon = C_PetJournal.GetPetAbilityInfo(id)
        b.icon:SetTexture(icon)
        local locked = level and b.learnLevel and level < b.learnLevel
        b.icon:SetDesaturated(locked or level == nil)
        b.lock:SetText(locked and b.learnLevel or "")
        b:Show()
      else
        b:Hide()
      end
    end
  end

  local function SetSource(sp)
    local lines = {}
    for _, l in ipairs(sp.source.lines) do
      if l.label then
        lines[#lines + 1] = "|cffffd200" .. l.label .. ":|r " .. l.value
      else
        lines[#lines + 1] = l.value
      end
    end
    card.source:SetText(#lines > 0 and table.concat(lines, "\n") or "Unknown")
    card.desc:SetText(sp.description or "")
  end

  function card:Clear()
    self.pet, self.species = nil, nil
    SetDetailShown(false)
    model:ClearModel()
  end

  function card:ShowPet(pet)
    local U = NS.Utils
    local sp = pet.species
    self.pet, self.species = pet, sp
    SetDetailShown(true)
    local displayID = select(6, C_PetJournal.GetPetInfoByPetID(pet.petID))
    SetModel(displayID)
    self.familyIcon:SetTexCoord(0, 1, 0, 1)
    self.familyIcon:SetTexture(U:FamilyIcon(sp.petType))
    self.name:SetText(U:RarityText(pet.rarity, pet.name))

    local bits = {}
    if pet.canBattle then bits[#bits + 1] = string_format("Level %d", pet.level) end
    bits[#bits + 1] = U:RarityText(pet.rarity, NS.Config.RARITY_NAMES[pet.rarity] or "")
    bits[#bits + 1] = U:FamilyName(sp.petType)
    if pet.breed then bits[#bits + 1] = pet.breed end
    if pet.role then bits[#bits + 1] = NS.Config.ROLES[pet.role] end
    if pet.customName then bits[#bits + 1] = "|cff888888" .. sp.name .. "|r" end
    self.sub:SetText(table.concat(bits, "  ·  "))

    local battle = pet.canBattle
    self.statsHeader:SetShown(battle)
    self.statsNote:SetShown(battle and pet.predicted ~= nil)
    if battle then
      local p = pet.predicted
      self.statsNote:SetText(p and ("At 25 " .. U:RarityText(p.rarity, NS.Config.RARITY_NAMES[p.rarity])) or "")
      for _, stat in ipairs({ "health", "power", "speed" }) do
        local line = self.stats[stat]
        line.value:SetText(pet[stat])
        local atMax = pet.level >= NS.Config.MAX_LEVEL and pet.rarity >= NS.Config.RARE
        line.predicted:SetText((p and not atMax) and ("→ " .. p[stat]) or "")
        line.icon:Show(); line.value:Show(); line.predicted:Show()
      end
    else
      for _, line in pairs(self.stats) do line.icon:Hide(); line.value:Hide(); line.predicted:Hide() end
    end
    SetAbilities(sp.speciesID, pet.level, battle)
    SetSource(sp)

    self.summon:Show()
    self.favorite:Show()
    self.favorite:SetText(pet.favorite and "Unfavorite" or "Favorite")
    self.hide:SetText(NS.Data:IsHidden(sp.speciesID) and "Show species" or "Hide species")
  end

  function card:ShowSpecies(sp)
    local U = NS.Utils
    self.pet, self.species = nil, sp
    SetDetailShown(true)
    local displayID = select(12, C_PetJournal.GetPetInfoBySpeciesID(sp.speciesID))
    SetModel(displayID)
    self.familyIcon:SetTexCoord(0, 1, 0, 1)
    self.familyIcon:SetTexture(U:FamilyIcon(sp.petType))
    self.name:SetText(sp.name)
    local bits = { U:FamilyName(sp.petType), "|cffff6666Not collected|r" }
    if not sp.canBattle then bits[#bits + 1] = "Can't battle" end
    if sp.tradable then bits[#bits + 1] = "Tradable" end
    self.sub:SetText(table.concat(bits, "  ·  "))
    self.statsHeader:Hide(); self.statsNote:Hide()
    for _, line in pairs(self.stats) do line.icon:Hide(); line.value:Hide(); line.predicted:Hide() end
    SetAbilities(sp.speciesID, nil, sp.canBattle)
    SetSource(sp)
    self.summon:Hide()
    self.favorite:Hide()
    self.hide:Hide()
  end

  card:Clear()
  return card
end
