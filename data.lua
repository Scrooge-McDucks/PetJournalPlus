-------------------------------------------------------------------------------
-- data.lua — SavedVariables (PetJournalPlusDB)
-------------------------------------------------------------------------------
local _, NS = ...

NS.Data = {}
NS.Data.db = nil

local pairs = pairs
local type  = type

-- Fill in missing keys, recursing into nested default tables so a new UI
-- setting reaches people who already have saved variables.
local function ApplyDefaults(db, defaults)
  for k, v in pairs(defaults) do
    if db[k] == nil then
      db[k] = (type(v) == "table") and CopyTable(v) or v
    elseif type(v) == "table" and type(db[k]) == "table" and next(v) ~= nil then
      ApplyDefaults(db[k], v)
    end
  end
end

function NS.Data:Initialize()
  PetJournalPlusDB = PetJournalPlusDB or {}
  ApplyDefaults(PetJournalPlusDB, NS.Config.DEFAULTS)
  self.db = PetJournalPlusDB
end

function NS.Data:IsHidden(speciesID)
  return self.db.hidden[speciesID] == true
end

function NS.Data:SetHidden(speciesID, hidden)
  self.db.hidden[speciesID] = hidden and true or nil
end
