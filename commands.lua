-------------------------------------------------------------------------------
-- commands.lua — Slash command registration and dispatch (/pjp)
-------------------------------------------------------------------------------
local _, NS = ...

NS.Commands = {}

local ipairs = ipairs

local TABS = { collection = true, missing = true, teams = true, stats = true }

function NS.Commands:Register()
  SLASH_PETJOURNALPLUS1 = "/petjournalplus"
  SLASH_PETJOURNALPLUS2 = "/pjp"

  SlashCmdList["PETJOURNALPLUS"] = function(msg)
    NS.Commands:HandleCommand(msg)
  end
end

function NS.Commands:HandleCommand(msg)
  msg = NS.Utils:Trim(msg or "")
  local cmd, rest = strsplit(" ", msg, 2)
  cmd = (cmd or ""):lower()
  rest = rest and NS.Utils:Trim(rest) or ""

  if cmd == "" then
    NS.UI:Toggle()
  elseif TABS[cmd] then
    NS.UI:Open(cmd)
  elseif cmd == "options" or cmd == "config" then
    NS.Options:Open()
  elseif cmd == "save" then
    self:HandleSave(rest)
  elseif cmd == "load" then
    self:HandleLoad(rest)
  elseif cmd == "list" then
    self:HandleList()
  elseif cmd == "help" then
    self:HandleHelp()
  else
    NS.Utils:PrintError("Unknown command: " .. cmd)
    NS.Utils:PrintInfo("Type /pjp help for available commands")
  end
end

function NS.Commands:HandleHelp()
  NS.Utils:PrintInfo("Available Commands:")
  NS.Utils:Print(nil, "  /pjp - Open or close the window")
  NS.Utils:Print(nil, "  /pjp collection | missing | teams | stats - Open a tab")
  NS.Utils:Print(nil, "  /pjp save <name> - Save your battle pets as a team")
  NS.Utils:Print(nil, "  /pjp load <name> - Load a saved team")
  NS.Utils:Print(nil, "  /pjp list - List your teams")
  NS.Utils:Print(nil, "  /pjp options - Open the options page")
  NS.Utils:Print(nil, "  /pjp help - Show this help")
end

function NS.Commands:HandleSave(name)
  if name == "" then
    NS.Utils:PrintError("Usage: /pjp save <team name>")
    return
  end
  local existing = NS.Teams:Find(name)
  if existing then
    NS.Teams:UpdateFromLoadout(existing.id)
    NS.Utils:PrintSuccess("Updated team " .. existing.name .. ".")
  else
    local team = NS.Teams:SaveCurrent(name)
    NS.Utils:PrintSuccess("Saved team " .. team.name .. ".")
  end
end

function NS.Commands:HandleLoad(name)
  local team = NS.Teams:Find(name)
  if not team then
    NS.Utils:PrintError(name == "" and "Usage: /pjp load <team name>" or ("No team called " .. name .. "."))
    return
  end
  NS.Teams:LoadAndReport(team.id)
end

function NS.Commands:HandleList()
  local teams = NS.Teams:All()
  if #teams == 0 then
    NS.Utils:PrintInfo("No teams yet. Set up your pets, then /pjp save <name>.")
    return
  end
  NS.Utils:PrintInfo("Your teams:")
  for _, team in ipairs(teams) do
    local npcs = NS.Teams:NpcList(team)
    local suffix = #npcs > 0 and ("  |cff888888(" .. npcs[1].name .. (#npcs > 1 and (" +" .. (#npcs - 1)) or "") .. ")|r") or ""
    NS.Utils:Print(nil, "  " .. team.name .. suffix)
  end
end
