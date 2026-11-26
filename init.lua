-------------------------------------------------------------------------------
-- init.lua — Bootstrap (loaded last in the TOC)
-- Registers slash commands, hooks up the event frame, and exposes the
-- global handlers required by the Blizzard Addon Compartment API.
-- Everything else happens on PLAYER_LOGIN inside events.lua.
-------------------------------------------------------------------------------
local ADDON_NAME, NS = ...
NS.name = ADDON_NAME

if NS.Commands then NS.Commands:Register() end
if NS.Events   then NS.Events:Register()   end

-------------------------------------------------------------------------------
-- Addon Compartment handlers (must be global — looked up by name in _G)
-------------------------------------------------------------------------------

function PetJournalPlus_OnAddonCompartmentClick(_, button)
  if button == "RightButton" then
    NS.Options:Open()
  else
    NS.UI:Toggle()
  end
end

function PetJournalPlus_OnAddonCompartmentEnter(addonFrame)
  GameTooltip:SetOwner(addonFrame, "ANCHOR_NONE")
  GameTooltip:SetPoint("TOPRIGHT", addonFrame, "BOTTOMRIGHT", 0, 0)
  GameTooltip:AddLine(NS.Config.TITLE)
  GameTooltip:AddLine("Click: Open the window", 1, 1, 1)
  GameTooltip:AddLine("Right-click: Options", 1, 1, 1)
  GameTooltip:Show()
end

function PetJournalPlus_OnAddonCompartmentLeave()
  GameTooltip:Hide()
end
