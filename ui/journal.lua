-------------------------------------------------------------------------------
-- ui/journal.lua — A "Journal Plus" button on Blizzard's Pet Journal
-- The Collections window loads on demand, so the button is added when
-- Blizzard_Collections loads (or at login if something loaded it already).
-------------------------------------------------------------------------------
local _, NS = ...

NS.Journal = {}

local J = NS.Journal
J.button = nil

function J:Attach()
  if self.button or not _G.PetJournal then return end
  local b = CreateFrame("Button", "PetJournalPlusJournalButton", _G.PetJournal, "UIPanelButtonTemplate")
  b:SetSize(130, 22)
  b:SetText("Journal Plus")
  -- Next to "Find Battle" when it's where we expect; otherwise bottom right.
  local anchor = _G.PetJournalFindBattle
  if anchor then
    b:SetPoint("RIGHT", anchor, "LEFT", -4, 0)
  else
    b:SetPoint("BOTTOMRIGHT", _G.PetJournal, "BOTTOMRIGHT", -150, 4)
  end
  b:SetScript("OnClick", function() NS.UI:Toggle() end)
  NS.Widgets:Tooltip(b, NS.Config.TITLE, "Missing pets, saved teams and collection stats.")
  self.button = b
  self:Update()
end

function J:Update()
  if self.button then self.button:SetShown(NS.Data.db.journalButton) end
end

function J:OnAddonLoaded(name)
  if name == "Blizzard_Collections" then self:Attach() end
end
