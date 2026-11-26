-------------------------------------------------------------------------------
-- utils.lua — Shared helpers: chat output, secret values, colours, NPC IDs
-------------------------------------------------------------------------------
local _, NS = ...

NS.Utils = {}

local tonumber = tonumber
local tostring = tostring

-------------------------------------------------------------------------------
-- Chat output
-------------------------------------------------------------------------------
local function ColorText(hex, text)
  return "|cff" .. hex .. tostring(text) .. "|r"
end
NS.Utils.ColorText = function(_, hex, text) return ColorText(hex, text) end

local function GetAddonTag()
  return ColorText(NS.Config:GetColor("TAG"), NS.Config.TITLE .. ":") .. " "
end

function NS.Utils:Print(hex, text)
  if hex then
    print(GetAddonTag() .. ColorText(hex, text))
  else
    print(GetAddonTag() .. tostring(text))
  end
end

function NS.Utils:PrintInfo(text)    self:Print(NS.Config:GetColor("INFO"), text) end
function NS.Utils:PrintSuccess(text) self:Print(NS.Config:GetColor("GOOD"), text) end
function NS.Utils:PrintWarning(text) self:Print(NS.Config:GetColor("WARN"), text) end
function NS.Utils:PrintError(text)   self:Print(NS.Config:GetColor("BAD"),  text) end

-------------------------------------------------------------------------------
-- Secret values (Midnight)
-------------------------------------------------------------------------------

-- issecretvalue only exists on 12.x clients; treat everything as readable elsewhere.
local IsSecret = issecretvalue or function() return false end

--- Returns v only when it is a plain, readable value.
function NS.Utils:Readable(v)
  if v ~= nil and not IsSecret(v) then return v end
  return nil
end

-------------------------------------------------------------------------------
-- Text
-------------------------------------------------------------------------------

--- Removes colour codes, texture tags and hyperlinks, keeping the visible text.
function NS.Utils:StripCodes(s)
  if type(s) ~= "string" then return "" end
  s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
  s = s:gsub("|T.-|t", ""):gsub("|A.-|a", "")
  s = s:gsub("|H.-|h(.-)|h", "%1")
  s = s:gsub("|n", "\n")
  return s
end

function NS.Utils:Trim(s)
  return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

function NS.Utils:RarityColor(rarity)
  return NS.Config.RARITY_COLORS[rarity or 2] or NS.Config.RARITY_COLORS[2]
end

--- r, g, b (0..1) for a rarity, for SetVertexColor / SetStatusBarColor.
function NS.Utils:RarityRGB(rarity)
  local hex = self:RarityColor(rarity)
  return tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255
end

function NS.Utils:RarityText(rarity, text)
  return ColorText(self:RarityColor(rarity), text)
end

--- Localised family name ("Beast", "Magic", ...) for a pet type 1..10.
function NS.Utils:FamilyName(petType)
  return (petType and _G["BATTLE_PET_NAME_" .. petType]) or ("Family " .. tostring(petType))
end

function NS.Utils:FamilyIcon(petType)
  local suffix = PET_TYPE_SUFFIX and petType and PET_TYPE_SUFFIX[petType]
  if suffix then return "Interface\\Icons\\Icon_PetFamily_" .. suffix end
  return "Interface\\Icons\\INV_Misc_QuestionMark"
end

-------------------------------------------------------------------------------
-- Units
-------------------------------------------------------------------------------

--- NPC ID from a creature GUID ("Creature-0-1-2-3-<npcID>-<spawn>"), or nil
--- for players, pets, secret values and anything else.
function NS.Utils:NpcIDFromGUID(guid)
  guid = self:Readable(guid)
  if type(guid) ~= "string" then return nil end
  local kind, _, _, _, _, id = strsplit("-", guid)
  if kind ~= "Creature" and kind ~= "Vehicle" then return nil end
  return tonumber(id)
end

--- NPC ID and name of the current target, or nil.
function NS.Utils:TargetNpc()
  if not UnitExists("target") then return nil end
  local id = self:NpcIDFromGUID(UnitGUID("target"))
  if not id then return nil end
  return id, self:Readable(UnitName("target"))
end

-------------------------------------------------------------------------------
-- Game state
-------------------------------------------------------------------------------

function NS.Utils:IsAddOnLoaded(name)
  local isLoaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
  return isLoaded and isLoaded(name) and true or false
end

--- True when the pet loadout can be changed right now.
function NS.Utils:CanChangeLoadout()
  if InCombatLockdown and InCombatLockdown() then return false, "in combat" end
  if C_PetBattles and C_PetBattles.IsInBattle and C_PetBattles.IsInBattle() then
    return false, "in a pet battle"
  end
  return true
end

function NS.Utils:Clamp(v, lo, hi)
  if v < lo then return lo end
  if v > hi then return hi end
  return v
end

-------------------------------------------------------------------------------
-- Signals: tiny in-addon callbacks so data modules don't need to know the UI
-------------------------------------------------------------------------------
NS.Signals = { handlers = {} }

function NS.Signals:On(name, fn)
  local list = self.handlers[name]
  if not list then list = {}; self.handlers[name] = list end
  list[#list + 1] = fn
end

function NS.Signals:Fire(name, ...)
  local list = self.handlers[name]
  if not list then return end
  for i = 1, #list do list[i](...) end
end
