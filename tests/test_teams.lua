-------------------------------------------------------------------------------
-- test_teams.lua — saving and loading teams, stand-ins, NPC targeting
-------------------------------------------------------------------------------
local H = dofile(TESTS_DIR .. "/wow_stub.lua")

local TAMER = 66352

-- Save the default loadout as a team, then put different pets in the slots.
local function savedTeam(opts)
  local ctx = H.newEnv(opts)
  local T = ctx.ns.Teams
  local team = T:SaveCurrent("Squirt")
  ctx.loadout = {
    { petID = "BattlePet-0-0004", abilities = { 501, 502, 503 } },
    { petID = "BattlePet-0-0002", abilities = { 401, 402, 403 } },
    { petID = "BattlePet-0-0004", abilities = { 501, 502, 503 } },
  }
  return ctx, T, team
end

local function removePet(ctx, petID)
  for i, p in ipairs(ctx.pets) do
    if p.petID == petID then table.remove(ctx.pets, i) break end
  end
  ctx.fire("PET_JOURNAL_PET_DELETED")
end

local function popupsOf(ctx, which)
  local n = 0
  for _, p in ipairs(ctx.popups) do if p.which == which then n = n + 1 end end
  return n
end

H.section("Saving")

H.try("a team records pets, species and abilities", function()
  local ctx = H.newEnv()
  local team = ctx.ns.Teams:SaveCurrent("Squirt")
  H.eq("name", team.name, "Squirt")
  H.eq("slot 2 pet", team.pets[2].petID, "BattlePet-0-0003")
  H.eq("slot 2 species", team.pets[2].speciesID, 40)
  H.eq("slot 2 ability 2", team.pets[2].abilities[2], 405)
  H.eq("stored", #ctx.db.teams, 1)
end)

H.try("teams get unique IDs and a default name", function()
  local ctx = H.newEnv()
  local a = ctx.ns.Teams:SaveCurrent()
  local b = ctx.ns.Teams:SaveCurrent()
  H.check("different ids", a.id ~= b.id)
  H.eq("default name", a.name, "Team 1")
end)

H.try("an empty battle slot is saved as empty", function()
  local ctx = H.newEnv({ loadout = { { petID = "BattlePet-0-0001", abilities = { 1, 2, 3 } }, {}, {} } })
  local team = ctx.ns.Teams:SaveCurrent("Solo")
  H.eq("slot 2 empty", team.pets[2].petID, nil)
end)

H.try("rename and delete", function()
  local ctx, T, team = savedTeam()
  T:Rename(team.id, "Big Fight")
  H.eq("renamed", T:Get(team.id).name, "Big Fight")
  H.check("blank name ignored", T:Rename(team.id, "") == nil)
  T:Delete(team.id)
  H.eq("gone", #ctx.db.teams, 0)
end)

H.section("Loading")

H.try("loading puts back the pets and their abilities", function()
  local ctx, T, team = savedTeam()
  local ok = T:Load(team.id)
  H.check("ok", ok)
  H.eq("slot 1", ctx.loadout[1].petID, "BattlePet-0-0001")
  H.eq("slot 2", ctx.loadout[2].petID, "BattlePet-0-0003")
  H.eq("slot 2 ability 2", ctx.loadout[2].abilities[2], 405)
  H.eq("slot 3 ability 3", ctx.loadout[3].abilities[3], 606)
  H.check("now loaded", T:IsLoaded(team))
end)

H.try("a missing pet is replaced by your best pet of the same species", function()
  local ctx, T, team = savedTeam()
  removePet(ctx, "BattlePet-0-0003")
  local ok, msg = T:Load(team.id)
  H.check("ok", ok)
  H.eq("stand-in", ctx.loadout[2].petID, "BattlePet-0-0002")
  H.eq("no complaint", msg, "Loaded Squirt.")
  -- Abilities only follow the exact pet, so the stand-in keeps its own.
  H.eq("stand-in ability 2", ctx.loadout[2].abilities[2], 402)
end)

H.try("a species you no longer own is reported, and its slot left alone", function()
  local ctx, T, team = savedTeam()
  removePet(ctx, "BattlePet-0-0005")
  local ok, msg = T:Load(team.id)
  H.check("ok", ok)
  H.check("message names slot 3", msg:find("slot 3", 1, true) ~= nil, msg)
  H.eq("slot 3 untouched", ctx.loadout[3].petID, "BattlePet-0-0004")
end)

H.try("the same pet is never used for two slots", function()
  local ctx = H.newEnv({ loadout = {
    { petID = "BattlePet-0-0002", abilities = { 401, 402, 403 } },
    { petID = "BattlePet-0-0003", abilities = { 401, 402, 403 } },
    { petID = "BattlePet-0-0001", abilities = { 391, 392, 393 } },
  } })
  local T = ctx.ns.Teams
  local team = T:SaveCurrent("Two cats")
  removePet(ctx, "BattlePet-0-0002")
  local chosen, missing = T:Resolve(team)
  H.eq("slot 1 gets the other cat", chosen[1], "BattlePet-0-0003")
  H.eq("slot 2 has no cat left", chosen[2], false)
  H.eq("missing slot", missing[1], 2)
end)

H.try("no loading in combat or in a pet battle", function()
  local ctx, T, team = savedTeam()
  ctx.combat = true
  local ok, msg = T:Load(team.id)
  H.check("refused in combat", not ok)
  H.check("says why", msg:find("combat", 1, true) ~= nil, msg)
  ctx.combat, ctx.inBattle = false, true
  H.check("refused in battle", not T:Load(team.id))
  H.eq("nothing changed", ctx.loadoutSets, 0)
end)

H.try("a deleted team can't be loaded", function()
  local _, T = savedTeam()
  local ok = T:Load(999)
  H.check("refused", not ok)
end)

H.section("NPCs")

H.try("an NPC moves to the last team it was assigned to", function()
  local ctx = H.newEnv()
  local T = ctx.ns.Teams
  local a, b = T:SaveCurrent("A"), T:SaveCurrent("B")
  T:Assign(a.id, TAMER, "Aki the Chosen")
  T:Assign(b.id, TAMER, "Aki the Chosen")
  H.eq("on B", T:ForNpc(TAMER).id, b.id)
  H.eq("off A", a.npcs[TAMER], nil)
  T:Unassign(b.id, TAMER)
  H.eq("on none", T:ForNpc(TAMER), nil)
end)

H.try("an NPC added by ID gets a placeholder name", function()
  local ctx = H.newEnv()
  local T = ctx.ns.Teams
  local team = T:SaveCurrent("A")
  T:Assign(team.id, 1234)
  H.eq("name", T:NpcList(team)[1].name, "NPC 1234")
end)

H.section("Targeting")

H.try("targeting a team's NPC asks to load it", function()
  local ctx, T, team = savedTeam()
  T:Assign(team.id, TAMER, "Aki the Chosen")
  ctx.setTarget(TAMER, "Aki the Chosen")
  H.eq("one prompt", popupsOf(ctx, "PETJOURNALPLUS_LOAD_TEAM"), 1)
  local p = ctx.popups[#ctx.popups]
  H.eq("team name", p.text1, "Squirt")
  H.eq("npc name", p.text2, "Aki the Chosen")
  H.eq("nothing loaded yet", ctx.loadoutSets, 0)
  StaticPopupDialogs.PETJOURNALPLUS_LOAD_TEAM.OnAccept(nil, p.data)
  H.eq("accepting loads", ctx.loadout[1].petID, "BattlePet-0-0001")
end)

H.try("auto mode loads straight away", function()
  local ctx, T, team = savedTeam({ db = { teamLoadMode = "auto" } })
  T:Assign(team.id, TAMER, "Aki")
  ctx.setTarget(TAMER, "Aki")
  H.eq("no prompt", popupsOf(ctx, "PETJOURNALPLUS_LOAD_TEAM"), 0)
  H.eq("loaded", ctx.loadout[2].petID, "BattlePet-0-0003")
  H.eq("told in chat", ctx.countPrinted("Loaded Squirt"), 1)
end)

H.try("off mode does nothing", function()
  local ctx, T, team = savedTeam({ db = { teamLoadMode = "off" } })
  T:Assign(team.id, TAMER, "Aki")
  ctx.setTarget(TAMER, "Aki")
  H.eq("no prompt", #ctx.popups, 0)
  H.eq("nothing loaded", ctx.loadoutSets, 0)
end)

H.try("no prompt when the team is already in your slots", function()
  local ctx = H.newEnv()
  local T = ctx.ns.Teams
  local team = T:SaveCurrent("Squirt")
  T:Assign(team.id, TAMER, "Aki")
  ctx.setTarget(TAMER, "Aki")
  H.eq("no prompt", #ctx.popups, 0)
end)

H.try("no prompt in combat", function()
  local ctx, T, team = savedTeam()
  T:Assign(team.id, TAMER, "Aki")
  ctx.combat = true
  ctx.setTarget(TAMER, "Aki")
  H.eq("no prompt", #ctx.popups, 0)
end)

H.try("Not now snoozes that NPC for a minute", function()
  local ctx, T, team = savedTeam()
  T:Assign(team.id, TAMER, "Aki")
  ctx.setTarget(TAMER, "Aki")
  StaticPopupDialogs.PETJOURNALPLUS_LOAD_TEAM.OnCancel(nil, ctx.popups[1].data, "clicked")
  ctx.setTarget(nil)
  ctx.setTarget(TAMER, "Aki")
  H.eq("still one prompt", popupsOf(ctx, "PETJOURNALPLUS_LOAD_TEAM"), 1)
  ctx.clock = ctx.clock + 61
  ctx.setTarget(TAMER, "Aki")
  H.eq("asks again later", popupsOf(ctx, "PETJOURNALPLUS_LOAD_TEAM"), 2)
end)

H.try("targeting something else closes a pending prompt", function()
  local ctx, T, team = savedTeam()
  T:Assign(team.id, TAMER, "Aki")
  ctx.setTarget(TAMER, "Aki")
  ctx.setTarget(99999, "Random NPC")
  H.check("popup hidden", #ctx.hiddenPopups > 0)
end)

H.try("a player target is ignored", function()
  local ctx, T, team = savedTeam()
  T:Assign(team.id, TAMER, "Aki")
  ctx.target = { guid = "Player-1-0ABCDEF", name = "Someone" }
  ctx.fire("PLAYER_TARGET_CHANGED")
  H.eq("no prompt", #ctx.popups, 0)
end)

H.report()
