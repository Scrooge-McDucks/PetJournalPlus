-------------------------------------------------------------------------------
-- ui/frame.lua — The main window
-- A portrait frame like the Collections journal, opened as a standard UI
-- panel (so it lines up with the other panels and Esc closes it), with tabs
-- along the bottom edge. Each tab lives in its own file and registers
-- itself with NS.UI:AddTab.
-------------------------------------------------------------------------------
local _, NS = ...

NS.UI = NS.UI or {}

local UI = NS.UI
local W  = NS.Widgets

local ipairs        = ipairs
local string_format = string.format

local FRAME_NAME = "PetJournalPlusFrame"

-- Shared layout, in pixels from the frame's top-left. The portrait covers
-- the top-left corner, so header controls start right of it.
UI.LAYOUT = {
  width      = 880,
  height     = 600,
  headerX    = 64,   -- first header control, right of the portrait
  headerY    = -30,
  listTop    = -62,  -- top of the list and card insets
  listLeft   = 6,
  listWidth  = 400,
  bottom     = 28,   -- room under the insets for the status line
}

UI.tabs = {}      -- { key, title, module } in tab order
UI.frame = nil
UI.current = nil

function UI:AddTab(key, title, module)
  self.tabs[#self.tabs + 1] = { key = key, title = title, module = module }
end

local function TabIndex(key)
  for i, t in ipairs(UI.tabs) do if t.key == key then return i end end
  return 1
end

-------------------------------------------------------------------------------
-- Actions shared by the tabs
-------------------------------------------------------------------------------

function UI:SummonPet(pet)
  if pet and C_PetJournal.SummonPetByGUID then C_PetJournal.SummonPetByGUID(pet.petID) end
end

function UI:ToggleFavorite(pet)
  if not pet then return end
  pet.favorite = not pet.favorite
  C_PetJournal.SetFavorite(pet.petID, pet.favorite and 1 or 0)
  self:RefreshTab()
end

function UI:ToggleHidden(speciesID)
  NS.Data:SetHidden(speciesID, not NS.Data:IsHidden(speciesID))
  self:RefreshTab()
end

-------------------------------------------------------------------------------
-- Refreshing
-------------------------------------------------------------------------------

function UI:IsShown()
  return self.frame ~= nil and self.frame:IsShown()
end

local refreshing = false

--- Rescans if needed, then redraws the visible tab.
function UI:Refresh()
  if not self:IsShown() or refreshing then return end
  refreshing = true
  NS.Collection:Ensure()
  self:RefreshTab()
  refreshing = false
end

function UI:RefreshTab()
  if not self:IsShown() then return end
  self:UpdateStatus()
  local tab = self.tabs[TabIndex(self.current)]
  if tab and tab.module.Refresh then tab.module:Refresh() end
end

function UI:UpdateStatus()
  local C = NS.Collection
  local owned, total = 0, 0
  for _, sp in ipairs(C.speciesList) do
    if sp.obtainable ~= false or sp.owned > 0 then
      total = total + 1
      if sp.owned > 0 then owned = owned + 1 end
    end
  end
  self.frame.status:SetText(string_format("|cffffd200%d|r / %d species collected   ·   |cffffd200%d|r pets",
    owned, total, #C.pets))
end

-- Journal changes arrive in bursts; wait for them to settle.
local pendingRescan = false
local function ScheduleRescan()
  if pendingRescan then return end
  pendingRescan = true
  C_Timer.After(NS.Config.RESCAN_DELAY, function()
    pendingRescan = false
    UI:Refresh()
  end)
end

function UI:RegisterSignals()
  NS.Signals:On("COLLECTION_DIRTY", function() if UI:IsShown() then ScheduleRescan() end end)
  NS.Signals:On("TEAMS_CHANGED", function() if UI.current == "teams" then UI:RefreshTab() end end)
  NS.Signals:On("LOADOUT_CHANGED", function() if UI.current == "teams" then UI:RefreshTab() end end)
end

-------------------------------------------------------------------------------
-- Tabs
-------------------------------------------------------------------------------

function UI:SelectTab(key)
  local frame = self.frame
  local index = TabIndex(key)
  self.current = self.tabs[index].key
  NS.Data.db.ui.tab = self.current
  PanelTemplates_SetTab(frame, index)
  for i, t in ipairs(self.tabs) do t.pane:SetShown(i == index) end
  self:Refresh()
end

-------------------------------------------------------------------------------
-- Build
-------------------------------------------------------------------------------

local function Build()
  local L = UI.LAYOUT
  local frame = CreateFrame("Frame", FRAME_NAME, UIParent, "PortraitFrameTemplate")
  frame:SetSize(L.width, L.height)
  frame:SetToplevel(true)
  frame:EnableMouse(true)
  frame:Hide()
  if frame.SetTitle then frame:SetTitle(NS.Config.TITLE) end
  if frame.SetPortraitToAsset then frame:SetPortraitToAsset(NS.Config.ICON) end

  -- A normal left-side panel: pushes over for other panels, Esc closes it.
  UIPanelWindows[FRAME_NAME] = { area = "left", pushable = 1, whileDead = 1, width = L.width }

  frame.status = W:Label(frame, "GameFontHighlightSmall")
  frame.status:SetPoint("BOTTOMLEFT", 14, 9)

  local options = W:Button(frame, SETTINGS or "Options", 96, 22)
  options:SetPoint("BOTTOMRIGHT", -6, 4)
  options:SetScript("OnClick", function() NS.Options:Open() end)

  -- Panes and bottom tabs
  local tabs = {}
  for i, t in ipairs(UI.tabs) do
    local pane = CreateFrame("Frame", nil, frame)
    pane:SetAllPoints()
    pane:Hide()
    t.pane = pane
    t.module:Build(pane)

    local tab = CreateFrame("Button", FRAME_NAME .. "Tab" .. i, frame, "PanelTabButtonTemplate")
    tab:SetID(i)
    tab:SetText(t.title)
    if i == 1 then
      tab:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 12, 2)
    else
      tab:SetPoint("LEFT", tabs[i - 1], "RIGHT", 3, 0)
    end
    tab:SetScript("OnClick", function(self)
      PlaySound(SOUNDKIT and SOUNDKIT.IG_CHARACTER_INFO_TAB or 841)
      UI:SelectTab(UI.tabs[self:GetID()].key)
    end)
    if PanelTemplates_TabResize then PanelTemplates_TabResize(tab, 0) end
    tabs[i] = tab
  end
  frame.Tabs = tabs
  PanelTemplates_SetNumTabs(frame, #tabs)

  frame:HookScript("OnShow", function()
    PlaySound(SOUNDKIT and SOUNDKIT.IG_CHARACTER_INFO_OPEN or 839)
    UI:SelectTab(NS.Data.db.ui.tab)
  end)
  frame:HookScript("OnHide", function()
    PlaySound(SOUNDKIT and SOUNDKIT.IG_CHARACTER_INFO_CLOSE or 840)
  end)
  return frame
end

function UI:Open(tabKey)
  if not self.frame then self.frame = Build() end
  if tabKey then NS.Data.db.ui.tab = tabKey end
  if self.frame:IsShown() then
    if tabKey then self:SelectTab(tabKey) end
  else
    ShowUIPanel(self.frame)
  end
end

function UI:Toggle(tabKey)
  if self:IsShown() and (not tabKey or tabKey == self.current) then
    HideUIPanel(self.frame)
  else
    self:Open(tabKey)
  end
end
