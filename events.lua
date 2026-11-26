-------------------------------------------------------------------------------
-- events.lua — Central event hub
-- Registers WoW events in one place and routes them to the right module.
-- Everything starts on PLAYER_LOGIN, once SavedVariables are available.
-------------------------------------------------------------------------------
local _, NS = ...

NS.Events = {}

local eventFrame = CreateFrame("Frame")

local handlers = {}

function NS.Events:Register()
  eventFrame:RegisterEvent("PLAYER_LOGIN")
  eventFrame:SetScript("OnEvent", function(_, event, ...)
    local fn = handlers[event]
    if fn then fn(...) end
  end)
end

-------------------------------------------------------------------------------
-- PLAYER_LOGIN — one-time init
-------------------------------------------------------------------------------

handlers.PLAYER_LOGIN = function()
  eventFrame:UnregisterEvent("PLAYER_LOGIN")

  NS.Data:Initialize()
  NS.Teams:RegisterPopup()
  NS.UI:RegisterSignals()
  NS.Options:Register()
  NS.Journal:Attach() -- no-op unless Blizzard_Collections is already loaded

  for _, e in ipairs({
    "ADDON_LOADED", "PLAYER_TARGET_CHANGED",
    "PET_JOURNAL_LIST_UPDATE", "NEW_PET_ADDED", "PET_JOURNAL_PET_DELETED",
    "PET_BATTLE_CLOSE",
  }) do
    eventFrame:RegisterEvent(e)
  end
end

-------------------------------------------------------------------------------
-- Runtime
-------------------------------------------------------------------------------

handlers.ADDON_LOADED = function(name)
  NS.Journal:OnAddonLoaded(name)
end

handlers.PLAYER_TARGET_CHANGED = function()
  NS.Teams:OnTargetChanged()
  -- The Teams tab's "Assign my target" button follows the target.
  if NS.UI.current == "teams" then NS.UI:RefreshTab() end
end

-- Our own scans change the journal's filters, which also fires this; the
-- collection ignores those (see Collection:MarkDirty).
handlers.PET_JOURNAL_LIST_UPDATE = function() NS.Collection:MarkDirty(true) end

-- These are always real changes.
handlers.NEW_PET_ADDED           = function() NS.Collection:MarkDirty(false) end
handlers.PET_JOURNAL_PET_DELETED = function() NS.Collection:MarkDirty(false) end
handlers.PET_BATTLE_CLOSE        = function() NS.Collection:MarkDirty(false) end -- XP, levels, captures
