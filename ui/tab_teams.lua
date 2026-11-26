-------------------------------------------------------------------------------
-- ui/tab_teams.lua — Saved teams, the NPCs they load for, and loading them
-------------------------------------------------------------------------------
local _, NS = ...

local W = NS.Widgets
local Tab = {}

local ipairs        = ipairs
local string_format = string.format

local NPC_ROWS   = 5
local SLOT_COUNT = 3

local RENAME_POPUP = "PETJOURNALPLUS_RENAME_TEAM"
local DELETE_POPUP = "PETJOURNALPLUS_DELETE_TEAM"

local function PopupEditBox(popup)
  return (popup.GetEditBox and popup:GetEditBox()) or popup.editBox or popup.EditBox
end

local function RegisterPopups()
  StaticPopupDialogs[RENAME_POPUP] = {
    text = "Name this team:",
    button1 = ACCEPT or "Accept",
    button2 = CANCEL or "Cancel",
    hasEditBox = true,
    maxLetters = 40,
    OnShow = function(self, data)
      local box = PopupEditBox(self)
      local team = data and NS.Teams:Get(data)
      if box then box:SetText(team and team.name or ""); box:HighlightText() end
    end,
    OnAccept = function(self, data)
      local box = PopupEditBox(self)
      local name = box and NS.Utils:Trim(box:GetText() or "")
      if name and name ~= "" then NS.Teams:Rename(data, name) end
    end,
    EditBoxOnEnterPressed = function(self)
      local parent = self:GetParent()
      local accept = StaticPopupDialogs[RENAME_POPUP].OnAccept
      accept(parent, parent.data)
      parent:Hide()
    end,
    EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
  }
  StaticPopupDialogs[DELETE_POPUP] = {
    text = "Delete the team |cffffd200%s|r?",
    button1 = DELETE or "Delete",
    button2 = CANCEL or "Cancel",
    OnAccept = function(_, data) NS.Teams:Delete(data) end,
    timeout = 0, whileDead = true, hideOnEscape = true, showAlert = true, preferredIndex = 3,
  }
end

-------------------------------------------------------------------------------
-- Team list rows
-------------------------------------------------------------------------------

local function InitTeamRow(b, team, list)
  if not b.pjpTeamRow then
    b.bg = W:Atlas(b:CreateTexture(nil, "BACKGROUND"), "PetList-ButtonBackground", 0.1, 0.1, 0.1, 0.6)
    b.bg:SetAllPoints()
    b.selectedTex = W:Atlas(b:CreateTexture(nil, "BORDER"), "PetList-ButtonSelect", 1, 0.82, 0, 0.18)
    b.selectedTex:SetAllPoints()
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    W:Atlas(hl, "PetList-ButtonHighlight", 1, 1, 1, 0.08)
    hl:SetAllPoints()
    b.icons = {}
    for i = 1, SLOT_COUNT do
      local t = b:CreateTexture(nil, "ARTWORK")
      t:SetSize(30, 30)
      t:SetPoint("LEFT", 6 + (i - 1) * 33, 0)
      b.icons[i] = t
    end
    b.name = W:Label(b, "GameFontNormal")
    b.name:SetPoint("TOPLEFT", 112, -8)
    b.name:SetPoint("RIGHT", -8, 0)
    b.name:SetWordWrap(false)
    b.sub = W:Label(b, "GameFontHighlightSmall")
    b.sub:SetPoint("TOPLEFT", b.name, "BOTTOMLEFT", 0, -4)
    b.sub:SetPoint("RIGHT", -8, 0)
    b.sub:SetWordWrap(false)
    b.pjpTeamRow = true
  end
  for i = 1, SLOT_COUNT do
    local s = team.pets[i] or {}
    local sp = s.speciesID and NS.Collection.species[s.speciesID]
    b.icons[i]:SetTexture(sp and sp.icon or "Interface\\PaperDoll\\UI-Backpack-EmptySlot")
  end
  b.name:SetText(team.name)
  local npcs = NS.Teams:NpcList(team)
  if #npcs == 0 then
    b.sub:SetText("|cff888888No NPC assigned|r")
  elseif #npcs == 1 then
    b.sub:SetText(npcs[1].name)
  else
    b.sub:SetText(string_format("%s and %d more", npcs[1].name, #npcs - 1))
  end
  b.selectedTex:SetShown(list.selected == team)
end

-------------------------------------------------------------------------------
-- Detail panel
-------------------------------------------------------------------------------

local function BuildSlot(parent, index)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(400, 52)
  f.bg = W:Atlas(f:CreateTexture(nil, "BACKGROUND"), "PetList-ButtonBackground", 0.1, 0.1, 0.1, 0.6)
  f.bg:SetAllPoints()
  f.icon = f:CreateTexture(nil, "ARTWORK")
  f.icon:SetSize(40, 40)
  f.icon:SetPoint("LEFT", 6, 0)
  f.border = f:CreateTexture(nil, "OVERLAY")
  f.border:SetTexture("Interface\\Common\\WhiteIconFrame")
  f.border:SetAllPoints(f.icon)
  f.num = W:Label(f, "GameFontNormalLarge", tostring(index), "CENTER")
  f.num:SetPoint("CENTER", f.icon)
  f.name = W:Label(f, "GameFontNormal")
  f.name:SetPoint("TOPLEFT", f.icon, "TOPRIGHT", 10, -3)
  f.name:SetWidth(200)
  f.name:SetWordWrap(false)
  f.sub = W:Label(f, "GameFontHighlightSmall")
  f.sub:SetPoint("TOPLEFT", f.name, "BOTTOMLEFT", 0, -4)
  f.sub:SetWidth(200)
  f.sub:SetWordWrap(false)
  f.abilities = {}
  for i = 1, 3 do
    local a = CreateFrame("Button", nil, f)
    a:SetSize(30, 30)
    a:SetPoint("RIGHT", -6 - (3 - i) * 34, 0)
    a.icon = a:CreateTexture(nil, "ARTWORK")
    a.icon:SetAllPoints()
    a:SetScript("OnEnter", function(self)
      if not self.abilityID then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText((C_PetJournal.GetPetAbilityInfo(self.abilityID)) or "?", 1, 1, 1)
      GameTooltip:Show()
    end)
    a:SetScript("OnLeave", GameTooltip_Hide)
    f.abilities[i] = a
  end
  return f
end

local function FillSlot(f, saved, petID)
  local U = NS.Utils
  local pet = petID and NS.Collection.petsByID[petID]
  local sp = saved.speciesID and NS.Collection.species[saved.speciesID]
  if pet then
    f.icon:SetTexture(pet.species.icon)
    f.icon:SetDesaturated(false)
    f.border:SetVertexColor(U:RarityRGB(pet.rarity))
    f.border:Show()
    f.num:SetText("")
    f.name:SetText(U:RarityText(pet.rarity, pet.name))
    local sub = string_format("Level %d", pet.level)
    if pet.breed then sub = sub .. "  ·  " .. pet.breed end
    if petID ~= saved.petID then sub = sub .. "  ·  |cffffcc66stand-in|r" end
    f.sub:SetText(sub)
  elseif sp then
    f.icon:SetTexture(sp.icon)
    f.icon:SetDesaturated(true)
    f.border:Hide()
    f.num:SetText("")
    f.name:SetText("|cff9d9d9d" .. sp.name .. "|r")
    f.sub:SetText("|cffff6666You no longer own this pet|r")
  else
    f.icon:SetTexture("Interface\\PaperDoll\\UI-Backpack-EmptySlot")
    f.icon:SetDesaturated(false)
    f.border:Hide()
    f.name:SetText("|cff888888Empty slot|r")
    f.sub:SetText("")
  end
  local useAbilities = pet and petID == saved.petID and saved.abilities
  for i, a in ipairs(f.abilities) do
    local id = useAbilities and saved.abilities[i]
    a.abilityID = id
    if id then
      local _, icon = C_PetJournal.GetPetAbilityInfo(id)
      a.icon:SetTexture(icon)
      a:Show()
    else
      a:Hide()
    end
  end
end

local function BuildDetail(self, inset)
  local d = CreateFrame("Frame", nil, inset)
  d:SetAllPoints()
  self.detail = d

  d.title = W:Label(d, "GameFontHighlightLarge")
  d.title:SetPoint("TOPLEFT", 12, -12)
  d.title:SetPoint("RIGHT", -12, 0)
  d.title:SetWordWrap(false)
  d.state = W:Label(d, "GameFontNormalSmall")
  d.state:SetPoint("TOPLEFT", d.title, "BOTTOMLEFT", 0, -4)

  d.slots = {}
  for i = 1, SLOT_COUNT do
    local s = BuildSlot(d, i)
    s:SetPoint("TOPLEFT", 10, -52 - (i - 1) * 56)
    s:SetPoint("RIGHT", -10, 0)
    d.slots[i] = s
  end

  d.npcHeader = W:Label(d, "GameFontNormal", "Loads when you target")
  d.npcHeader:SetPoint("TOPLEFT", 12, -230)
  d.mode = W:Label(d, "GameFontDisableSmall", "", "RIGHT")
  d.mode:SetPoint("TOP", d.npcHeader, "TOP")
  d.mode:SetPoint("RIGHT", -12, 0)

  d.npcRows = {}
  for i = 1, NPC_ROWS do
    local row = CreateFrame("Frame", nil, d)
    row:SetHeight(20)
    row:SetPoint("TOPLEFT", 12, -250 - (i - 1) * 22)
    row:SetPoint("RIGHT", -12, 0)
    row.text = W:Label(row, "GameFontHighlight")
    row.text:SetPoint("LEFT", 4, 0)
    row.remove = W:Button(row, REMOVE or "Remove", 70, 18)
    row.remove:SetPoint("RIGHT")
    row.remove:SetScript("OnClick", function()
      if self.team and row.npcID then NS.Teams:Unassign(self.team.id, row.npcID) end
    end)
    d.npcRows[i] = row
  end
  d.npcMore = W:Label(d, "GameFontDisableSmall")
  d.npcMore:SetPoint("TOPLEFT", 16, -250 - NPC_ROWS * 22)
  d.npcEmpty = W:Label(d, "GameFontDisable", "No NPC yet. Target a pet tamer and click Assign my target.")
  d.npcEmpty:SetPoint("TOPLEFT", 16, -254)

  d.assign = W:Button(d, "Assign my target", 140, 22)
  d.assign:SetPoint("TOPLEFT", 12, -370)
  d.assign:SetScript("OnClick", function()
    local npcID, name = NS.Utils:TargetNpc()
    if not npcID then
      NS.Utils:PrintWarning("Target the NPC first.")
      return
    end
    NS.Teams:Assign(self.team.id, npcID, name)
  end)
  W:Tooltip(d.assign, "Assign my target", "This team will load when you target this NPC. An NPC can only have one team.")

  d.npcBox = CreateFrame("EditBox", nil, d, "InputBoxTemplate")
  d.npcBox:SetSize(90, 20)
  d.npcBox:SetPoint("LEFT", d.assign, "RIGHT", 14, 0)
  d.npcBox:SetAutoFocus(false)
  d.npcBox:SetNumeric(true)
  d.npcBox:SetMaxLetters(9)
  d.addNpc = W:Button(d, "Add NPC ID", 100, 22)
  d.addNpc:SetPoint("LEFT", d.npcBox, "RIGHT", 6, 0)
  local function AddTyped()
    local id = tonumber(d.npcBox:GetText())
    if id and self.team then
      NS.Teams:Assign(self.team.id, id, nil)
      d.npcBox:SetText("")
      d.npcBox:ClearFocus()
    end
  end
  d.addNpc:SetScript("OnClick", AddTyped)
  d.npcBox:SetScript("OnEnterPressed", AddTyped)
  d.npcBox:SetScript("OnEscapePressed", d.npcBox.ClearFocus)
  W:Tooltip(d.addNpc, "Add NPC ID", "For an NPC you can't target right now. Wowhead shows the ID in the NPC's page address.")

  d.load = W:Button(d, "Load team", 120, 24)
  d.load:SetPoint("BOTTOMLEFT", 10, 10)
  d.load:SetScript("OnClick", function() if self.team then NS.Teams:LoadAndReport(self.team.id) end end)
  d.update = W:Button(d, "Save current pets", 140, 24)
  d.update:SetPoint("LEFT", d.load, "RIGHT", 6, 0)
  d.update:SetScript("OnClick", function()
    if self.team then
      NS.Teams:UpdateFromLoadout(self.team.id)
      NS.Utils:PrintSuccess("Saved your current pets to " .. self.team.name .. ".")
    end
  end)
  W:Tooltip(d.update, "Save current pets", "Replace this team's pets and abilities with the ones in your battle slots now.")
  d.rename = W:Button(d, "Rename", 80, 24)
  d.rename:SetPoint("LEFT", d.update, "RIGHT", 6, 0)
  d.rename:SetScript("OnClick", function()
    if self.team then StaticPopup_Show(RENAME_POPUP, nil, nil, self.team.id) end
  end)
  d.delete = W:Button(d, DELETE or "Delete", 80, 24)
  d.delete:SetPoint("LEFT", d.rename, "RIGHT", 6, 0)
  d.delete:SetScript("OnClick", function()
    if self.team then StaticPopup_Show(DELETE_POPUP, self.team.name, nil, self.team.id) end
  end)

  self.none = W:Label(inset, "GameFontDisable",
    "Set up your pets in the Pet Journal, then click New team to save them here.", "CENTER")
  self.none:SetPoint("CENTER")
  self.none:SetWidth(320)
end

function Tab:Build(pane)
  local L = NS.UI.LAYOUT
  RegisterPopups()

  self.new = W:Button(pane, "New team", 120, 22)
  self.new:SetPoint("TOPLEFT", L.headerX + 8, L.headerY - 1)
  self.new:SetScript("OnClick", function()
    local team = NS.Teams:SaveCurrent()
    self.list.selected = team
    self:Refresh()
    StaticPopup_Show(RENAME_POPUP, nil, nil, team.id)
  end)
  W:Tooltip(self.new, "New team", "Save the pets and abilities in your battle slots as a new team.")

  self.count = W:Label(pane, "GameFontNormalSmall")
  self.count:SetPoint("LEFT", self.new, "RIGHT", 12, 0)

  local listInset = W:Inset(pane)
  listInset:SetPoint("TOPLEFT", L.listLeft, L.listTop)
  listInset:SetPoint("BOTTOMLEFT", L.listLeft, L.bottom)
  listInset:SetWidth(L.listWidth)

  local detailInset = W:Inset(pane)
  detailInset:SetPoint("TOPLEFT", listInset, "TOPRIGHT", 4, 0)
  detailInset:SetPoint("BOTTOMRIGHT", -6, L.bottom)
  BuildDetail(self, detailInset)

  self.list = W:List(listInset, W.PET_ROW_HEIGHT, InitTeamRow, function(team)
    self.team = team
    self:RefreshDetail()
  end)
  self.empty = W:Label(listInset, "GameFontDisable", "No teams yet.", "CENTER")
  self.empty:SetPoint("CENTER")
end

function Tab:RefreshDetail()
  local d, team = self.detail, self.team
  d:SetShown(team ~= nil)
  self.none:SetShown(team == nil)
  if not team then return end

  d.title:SetText(team.name)
  local loaded = NS.Teams:IsLoaded(team)
  d.state:SetText(loaded and "|cff66ffccIn your battle slots now|r" or "|cff888888Not loaded|r")

  local chosen = NS.Teams:Resolve(team)
  for i, slot in ipairs(d.slots) do FillSlot(slot, team.pets[i] or {}, chosen[i]) end

  local modeText = ""
  for _, m in ipairs(NS.Config.LOAD_MODES) do
    if m.value == NS.Data.db.teamLoadMode then modeText = m.text end
  end
  d.mode:SetText(modeText)

  local npcs = NS.Teams:NpcList(team)
  for i, row in ipairs(d.npcRows) do
    local n = npcs[i]
    row.npcID = n and n.npcID
    if n then
      row.text:SetText(string_format("%s  |cff888888%d|r", n.name, n.npcID))
      row:Show()
    else
      row:Hide()
    end
  end
  d.npcMore:SetText(#npcs > NPC_ROWS and string_format("and %d more", #npcs - NPC_ROWS) or "")
  d.npcEmpty:SetShown(#npcs == 0)
  local npcID = NS.Utils:TargetNpc()
  d.assign:SetEnabled(npcID ~= nil)
  d.load:SetEnabled(not loaded and NS.Utils:CanChangeLoadout())
end

function Tab:Refresh()
  if not self.list then return end
  local teams = NS.Teams:All()
  -- Keep the selection on the same team (records are long-lived, but a
  -- deleted team must drop out).
  local keep = self.list.selected and NS.Teams:Get(self.list.selected.id)
  self.list:SetItems(teams, true)
  self.list.selected = keep
  self.list:RefreshRows()
  self.team = keep
  self.empty:SetShown(#teams == 0)
  self.count:SetText(#teams == 1 and "1 team" or string_format("%d teams", #teams))
  self:RefreshDetail()
end

NS.UI:AddTab("teams", "Teams", Tab)
NS.UI.TeamsTab = Tab
