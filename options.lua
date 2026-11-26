-------------------------------------------------------------------------------
-- options.lua — Settings in Options > AddOns > Pet Journal Plus
-- Built with Blizzard's own settings controls (checkboxes, dropdowns), so it
-- looks and behaves like every other page in the game's options.
-------------------------------------------------------------------------------
local _, NS = ...

NS.Options = {}
NS.Options.category = nil

local pcall = pcall

local function OnChanged(setting, fn)
  if setting.SetValueChangedCallback then
    setting:SetValueChangedCallback(fn)
  elseif Settings.SetOnValueChangedCallback then
    Settings.SetOnValueChangedCallback(setting:GetVariable(), fn)
  end
end

local function Register()
  local db = NS.Data.db
  local C = NS.Config
  local category, layout = Settings.RegisterVerticalLayoutCategory(C.TITLE)

  local mode = Settings.RegisterAddOnSetting(category, "PetJournalPlus_teamLoadMode", "teamLoadMode",
    db, Settings.VarType.String, "When I target a team's NPC", C.DEFAULTS.teamLoadMode)
  Settings.CreateDropdown(category, mode, function()
    local c = Settings.CreateControlTextContainer()
    for _, m in ipairs(C.LOAD_MODES) do c:Add(m.value, m.text) end
    return c:GetData()
  end, "Teams can be tied to NPCs on the Teams tab. Choose what happens when you target one of those NPCs.")

  local button = Settings.RegisterAddOnSetting(category, "PetJournalPlus_journalButton", "journalButton",
    db, Settings.VarType.Boolean, "Button on the Pet Journal", C.DEFAULTS.journalButton)
  Settings.CreateCheckbox(category, button, "Show a Journal Plus button on Blizzard's Pet Journal.")
  OnChanged(button, function() NS.Journal:Update() end)

  local breeds = Settings.RegisterAddOnSetting(category, "PetJournalPlus_showBreeds", "showBreeds",
    db, Settings.VarType.Boolean, "Show breeds", C.DEFAULTS.showBreeds)
  Settings.CreateCheckbox(category, breeds,
    "Show each pet's breed (such as P/P or S/S). Needs the Battle Pet BreedID addon.")
  OnChanged(breeds, function()
    NS.Collection.dirty = true
    NS.UI:Refresh()
  end)

  if layout and CreateSettingsButtonInitializer then
    layout:AddInitializer(CreateSettingsButtonInitializer("Hidden species", "Show all again", function()
      wipe(NS.Data.db.hidden)
      NS.UI:RefreshTab()
      NS.Utils:PrintSuccess("Hidden species are shown again.")
    end, "Species you hid with right-click > Hide this species.", true))
    layout:AddInitializer(CreateSettingsButtonInitializer("Window", "Open " .. C.TITLE, function()
      HideUIPanel(SettingsPanel)
      NS.UI:Open()
    end, nil, true))
  end

  Settings.RegisterAddOnCategory(category)
  return category
end

function NS.Options:Register()
  if not Settings or not Settings.RegisterVerticalLayoutCategory then return end
  local ok, category = pcall(Register)
  if ok then
    self.category = category
  else
    NS.Utils:PrintError("Couldn't add the options page: " .. tostring(category))
  end
end

function NS.Options:Open()
  if self.category and Settings.OpenToCategory then
    Settings.OpenToCategory(self.category:GetID())
  else
    NS.Utils:PrintWarning("The options page isn't available. Type /pjp help for commands.")
  end
end
