-------------------------------------------------------------------------------
-- teams.lua — Saved battle teams, and loading them when you target an NPC
--
-- A team (PetJournalPlusDB.teams[i]):
--   { id = n, name = "Squirt",
--     pets = { { petID = "BattlePet-0-...", speciesID = n, abilities = { a, b, c } }, x3 },
--     npcs = { [npcID] = "NPC name" } }
--
-- Each slot keeps the exact pet and its species. If that pet is gone (caged,
-- released), loading uses your best pet of the same species instead.
-- An NPC belongs to at most one team, so targeting it is never ambiguous.
-------------------------------------------------------------------------------
local _, NS = ...

NS.Teams = {}

local T = NS.Teams

local ipairs        = ipairs
local pairs         = pairs
local pcall         = pcall
local string_format = string.format
local string_lower  = string.lower
local table_remove  = table.remove
local table_sort    = table.sort

local POPUP = "PETJOURNALPLUS_LOAD_TEAM"
local SLOTS = 3

T.snoozed = {} -- npcID -> time until which we won't ask again

local function DB() return NS.Data.db end

-------------------------------------------------------------------------------
-- Records
-------------------------------------------------------------------------------

function T:All()
  local list = {}
  for _, team in ipairs(DB().teams) do list[#list + 1] = team end
  table_sort(list, function(a, b)
    local la, lb = string_lower(a.name), string_lower(b.name)
    if la ~= lb then return la < lb end
    return a.id < b.id
  end)
  return list
end

function T:Get(id)
  for _, team in ipairs(DB().teams) do
    if team.id == id then return team end
  end
  return nil
end

--- Case-insensitive lookup by name, for slash commands.
function T:Find(name)
  if not name or name == "" then return nil end
  name = string_lower(name)
  for _, team in ipairs(DB().teams) do
    if string_lower(team.name) == name then return team end
  end
  return nil
end

--- The pets and abilities in your battle slots right now.
function T:ReadLoadout()
  local pets = {}
  for slot = 1, SLOTS do
    local petID, a1, a2, a3 = C_PetJournal.GetPetLoadOutInfo(slot)
    if petID then
      local speciesID = C_PetJournal.GetPetInfoByPetID(petID)
      pets[slot] = { petID = petID, speciesID = speciesID, abilities = { a1, a2, a3 } }
    else
      pets[slot] = {}
    end
  end
  return pets
end

function T:SaveCurrent(name)
  local db = DB()
  local team = {
    id = db.nextTeamID,
    name = (name and name ~= "") and name or ("Team " .. db.nextTeamID),
    pets = self:ReadLoadout(),
    npcs = {},
  }
  db.nextTeamID = db.nextTeamID + 1
  db.teams[#db.teams + 1] = team
  NS.Signals:Fire("TEAMS_CHANGED", team.id)
  return team
end

function T:UpdateFromLoadout(id)
  local team = self:Get(id)
  if not team then return nil end
  team.pets = self:ReadLoadout()
  NS.Signals:Fire("TEAMS_CHANGED", id)
  return team
end

function T:Rename(id, name)
  local team = self:Get(id)
  if not team or not name or name == "" then return nil end
  team.name = name
  NS.Signals:Fire("TEAMS_CHANGED", id)
  return team
end

function T:Delete(id)
  local teams = DB().teams
  for i, team in ipairs(teams) do
    if team.id == id then
      table_remove(teams, i)
      NS.Signals:Fire("TEAMS_CHANGED")
      return true
    end
  end
  return false
end

-------------------------------------------------------------------------------
-- NPCs
-------------------------------------------------------------------------------

function T:ForNpc(npcID)
  if not npcID then return nil end
  for _, team in ipairs(DB().teams) do
    if team.npcs[npcID] then return team end
  end
  return nil
end

--- Ties an NPC to a team, taking it off any other team first.
function T:Assign(id, npcID, npcName)
  local team = self:Get(id)
  if not team or not npcID then return nil end
  for _, other in ipairs(DB().teams) do other.npcs[npcID] = nil end
  team.npcs[npcID] = npcName or ("NPC " .. npcID)
  NS.Signals:Fire("TEAMS_CHANGED", id)
  return team
end

function T:Unassign(id, npcID)
  local team = self:Get(id)
  if not team then return end
  team.npcs[npcID] = nil
  NS.Signals:Fire("TEAMS_CHANGED", id)
end

--- Sorted { npcID, name } list for display.
function T:NpcList(team)
  local list = {}
  for npcID, name in pairs(team.npcs) do list[#list + 1] = { npcID = npcID, name = name } end
  table_sort(list, function(a, b) return a.name < b.name end)
  return list
end

-------------------------------------------------------------------------------
-- Loading
-------------------------------------------------------------------------------

--- Which pet each slot will use. Returns { [slot] = petID or false }, plus a
--- list of slots whose species you no longer own.
function T:Resolve(team)
  local chosen, missing, used = {}, {}, {}
  for slot = 1, SLOTS do
    local s = team.pets[slot] or {}
    local petID = false
    if s.petID and not used[s.petID] and NS.Collection:IsOwned(s.petID) then
      petID = s.petID
    elseif s.speciesID then
      local best = NS.Collection:BestOfSpecies(s.speciesID, used)
      if best then petID = best.petID else missing[#missing + 1] = slot end
    end
    if petID then used[petID] = true end
    chosen[slot] = petID
  end
  return chosen, missing
end

--- True when your battle slots already hold this team's pets and abilities.
function T:IsLoaded(team)
  local chosen = self:Resolve(team)
  for slot = 1, SLOTS do
    local petID, a1, a2, a3 = C_PetJournal.GetPetLoadOutInfo(slot)
    local want = chosen[slot]
    if want and petID ~= want then return false end
    local abilities = (team.pets[slot] or {}).abilities
    if want and abilities and want == (team.pets[slot] or {}).petID then
      local have = { a1, a2, a3 }
      for i = 1, SLOTS do
        if abilities[i] and abilities[i] ~= have[i] then return false end
      end
    end
  end
  return true
end

--- Puts the team in your battle slots. Returns ok, message.
function T:Load(id)
  local team = self:Get(id)
  if not team then return false, "That team no longer exists." end
  local can, why = NS.Utils:CanChangeLoadout()
  if not can then return false, "Can't change pets " .. why .. "." end

  local chosen, missing = self:Resolve(team)
  for slot = 1, SLOTS do
    local petID = chosen[slot]
    if petID then
      pcall(C_PetJournal.SetPetLoadOutInfo, slot, petID)
      local s = team.pets[slot]
      -- Abilities only carry over to the exact pet they were saved with;
      -- a stand-in of the same species may not have learned them yet.
      if s.abilities and petID == s.petID then
        for i = 1, SLOTS do
          if s.abilities[i] then pcall(C_PetJournal.SetAbility, slot, i, s.abilities[i]) end
        end
      end
    end
  end
  NS.Signals:Fire("LOADOUT_CHANGED")

  if #missing > 0 then
    return true, string_format("Loaded %s, but you no longer own the pet for slot %s.",
      team.name, table.concat(missing, ", "))
  end
  return true, "Loaded " .. team.name .. "."
end

--- Loads and reports in chat.
function T:LoadAndReport(id)
  local ok, msg = self:Load(id)
  if ok then NS.Utils:PrintSuccess(msg) else NS.Utils:PrintError(msg) end
  return ok
end

-------------------------------------------------------------------------------
-- Targeting
-------------------------------------------------------------------------------

function T:RegisterPopup()
  StaticPopupDialogs[POPUP] = {
    text = "Load your team |cffffd200%s|r for %s?",
    button1 = "Load",
    button2 = "Not now",
    OnAccept = function(_, data) T:LoadAndReport(data and data.teamID) end,
    OnCancel = function(_, data, reason)
      if reason == "clicked" and data then
        T.snoozed[data.npcID] = GetTime() + NS.Config.PROMPT_SNOOZE
      end
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
  }
end

function T:OnTargetChanged()
  local mode = DB().teamLoadMode
  if mode == "off" then return end
  local npcID, npcName = NS.Utils:TargetNpc()
  local team = self:ForNpc(npcID)
  if not team then
    if StaticPopup_Hide then StaticPopup_Hide(POPUP) end
    return
  end
  if not NS.Utils:CanChangeLoadout() then return end
  if self:IsLoaded(team) then return end
  if (self.snoozed[npcID] or 0) > GetTime() then return end

  if mode == "auto" then
    self:LoadAndReport(team.id)
  else
    StaticPopup_Show(POPUP, team.name, npcName or team.npcs[npcID], { teamID = team.id, npcID = npcID })
  end
end
