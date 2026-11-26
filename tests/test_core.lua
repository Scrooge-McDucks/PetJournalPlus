-------------------------------------------------------------------------------
-- test_core.lua — saved variables, helpers, source parsing, stat maths,
-- slash commands
-------------------------------------------------------------------------------
local H = dofile(TESTS_DIR .. "/wow_stub.lua")

H.section("Saved variables")

H.try("fresh saved variables get the defaults", function()
  local ctx = H.newEnv()
  H.eq("load mode", ctx.db.teamLoadMode, "prompt")
  H.eq("journal button", ctx.db.journalButton, true)
  H.eq("ui tab", ctx.db.ui.tab, "collection")
  H.eq("sort", ctx.db.ui.sortKey, "level")
end)

H.try("existing values are kept and new nested defaults are filled in", function()
  local ctx = H.newEnv({ db = { teamLoadMode = "auto", ui = { tab = "teams" } } })
  H.eq("load mode kept", ctx.db.teamLoadMode, "auto")
  H.eq("tab kept", ctx.db.ui.tab, "teams")
  H.eq("missing ui key filled", ctx.db.ui.sortKey, "level")
  H.check("filters table created", type(ctx.db.ui.filters) == "table")
end)

H.try("defaults are copied, not shared", function()
  local ctx = H.newEnv()
  ctx.db.hidden[5] = true
  H.eq("default untouched", ctx.ns.Config.DEFAULTS.hidden[5], nil)
end)

H.section("Helpers")

H.try("NPC IDs come from creature GUIDs only", function()
  local U = H.newEnv().ns.Utils
  H.eq("creature", U:NpcIDFromGUID("Creature-0-1-2-3-66352-0000ABCD"), 66352)
  H.eq("vehicle", U:NpcIDFromGUID("Vehicle-0-1-2-3-1234-0"), 1234)
  H.eq("player", U:NpcIDFromGUID("Player-1-0ABCDEF"), nil)
  H.eq("secret", U:NpcIDFromGUID(H.secret("Creature-0-1-2-3-5-0")), nil)
  H.eq("nil", U:NpcIDFromGUID(nil), nil)
end)

H.try("StripCodes keeps only visible text", function()
  local U = H.newEnv().ns.Utils
  H.eq("colour", U:StripCodes("|cFFFFD200Drop: |rBoss"), "Drop: Boss")
  H.eq("texture", U:StripCodes("|TInterface\\x:0|tGold"), "Gold")
  H.eq("link", U:StripCodes("|Hitem:1|h[Thing]|h"), "[Thing]")
end)

H.try("rarity colours convert to 0..1 RGB", function()
  local r, g, b = H.newEnv().ns.Utils:RarityRGB(4)
  H.check("rare is blue", r == 0 and b > 0.8 and g > 0.4, string.format("%.2f %.2f %.2f", r, g, b))
end)

H.section("Sources")

H.try("zone lines are parsed", function()
  local s = H.newEnv().ns.Sources:Parse("|cFFFFD200Drop: |rBel'ghast\n|cFFFFD200Zone: |rSuramar")
  H.eq("type", s.type, "Drop")
  H.eq("zone", s.zones[1], "Suramar")
  H.eq("one zone", #s.zones, 1)
end)

H.try("wild pets list several battle zones", function()
  local s = H.newEnv().ns.Sources:Parse("|cFFFFD200Pet Battle: |rElwynn Forest, Westfall, Duskwood")
  H.eq("type", s.type, "Pet Battle")
  H.eq("zones", table.concat(s.zones, "|"), "Elwynn Forest|Westfall|Duskwood")
end)

H.try("a bare line is its own source type", function()
  local s = H.newEnv().ns.Sources:Parse("Pet Store")
  H.eq("type", s.type, "Pet Store")
  H.eq("no zones", #s.zones, 0)
end)

H.try("empty source text is Unknown", function()
  H.eq("type", H.newEnv().ns.Sources:Parse(nil).type, "Unknown")
end)

H.try("InZone falls back to a text search", function()
  local S = H.newEnv().ns.Sources
  local s = S:Parse("|cFFFFD200Quest: |rSomething in Westfall")
  H.check("text match", S:InZone(s, "Westfall"))
  H.check("no match", not S:InZone(s, "Duskwood"))
  H.check("nil zone", not S:InZone(s, nil))
end)

H.section("Stat maths")

H.try("level 25 rare prediction scales level and quality", function()
  local C = H.newEnv().ns.Collection
  local p = C:Predict(10, 3, 520, 120, 80)
  H.eq("health", p.health, 1238)
  H.eq("power", p.power, 325)
  H.eq("speed", p.speed, 217)
  H.eq("rarity", p.rarity, 4)
end)

H.try("an epic pet is predicted at epic, not rare", function()
  local p = H.newEnv().ns.Collection:Predict(25, 5, 1700, 300, 300)
  H.eq("stays epic", p.rarity, 5)
  H.eq("no change at 25", p.power, 300)
end)

H.try("prediction refuses nonsense", function()
  local C = H.newEnv().ns.Collection
  H.eq("level 0", C:Predict(0, 4, 100, 1, 1), nil)
  H.eq("bad rarity", C:Predict(5, 9, 100, 1, 1), nil)
end)

H.try("roles come from the strongest stat", function()
  local C = H.newEnv().ns.Collection
  H.eq("power", C:Role(520, 120, 80), "power")
  H.eq("speed", C:Role(1400, 260, 300), "speed")
  H.eq("health", C:Role(2100, 250, 250), "health")
  H.eq("balanced", C:Role(1546, 289, 289), "balance")
  H.eq("missing", C:Role(nil, 1, 1), nil)
end)

H.section("Slash commands")

H.try("/pjp help lists commands", function()
  local ctx = H.newEnv()
  SlashCmdList.PETJOURNALPLUS("help")
  H.check("help printed", ctx.countPrinted("/pjp save <name>") == 1)
end)

H.try("an unknown command says so", function()
  local ctx = H.newEnv()
  SlashCmdList.PETJOURNALPLUS("dance")
  H.eq("error", ctx.countPrinted("Unknown command: dance"), 1)
end)

H.try("/pjp save keeps the name's case and spaces", function()
  local ctx = H.newEnv()
  SlashCmdList.PETJOURNALPLUS("save Squirt Day")
  H.eq("one team", #ctx.db.teams, 1)
  H.eq("name", ctx.db.teams[1].name, "Squirt Day")
end)

H.try("/pjp save with an existing name updates that team", function()
  local ctx = H.newEnv()
  SlashCmdList.PETJOURNALPLUS("save Squirt")
  ctx.loadout[1] = { petID = "BattlePet-0-0002", abilities = { 401, 402, 403 } }
  SlashCmdList.PETJOURNALPLUS("save squirt")
  H.eq("still one team", #ctx.db.teams, 1)
  H.eq("slot 1 updated", ctx.db.teams[1].pets[1].petID, "BattlePet-0-0002")
end)

H.try("/pjp load finds a team by name, any case", function()
  local ctx = H.newEnv()
  SlashCmdList.PETJOURNALPLUS("save Squirt")
  ctx.loadout[1] = { petID = "BattlePet-0-0002", abilities = { 401, 402, 403 } }
  SlashCmdList.PETJOURNALPLUS("load SQUIRT")
  H.eq("slot 1 back", ctx.loadout[1].petID, "BattlePet-0-0001")
  H.eq("loaded message", ctx.countPrinted("Loaded Squirt"), 1)
end)

H.try("/pjp load of an unknown team says so", function()
  local ctx = H.newEnv()
  SlashCmdList.PETJOURNALPLUS("load Nope")
  H.eq("error", ctx.countPrinted("No team called Nope"), 1)
end)

H.try("/pjp list with no teams explains how to save one", function()
  local ctx = H.newEnv()
  SlashCmdList.PETJOURNALPLUS("list")
  H.eq("hint", ctx.countPrinted("/pjp save <name>"), 1)
end)

H.try("/pjp teams opens the Teams tab", function()
  local ctx = H.newEnv()
  SlashCmdList.PETJOURNALPLUS("teams")
  H.eq("tab", ctx.ns.UI.current, "teams")
  H.check("window shown", ctx.ns.UI:IsShown())
end)

H.report()
