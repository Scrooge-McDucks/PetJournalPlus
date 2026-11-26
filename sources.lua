-------------------------------------------------------------------------------
-- sources.lua — Where a pet comes from
-- Blizzard describes each species' source as display text, e.g.
--   "|cFFFFD200Drop: |rBel'ghast\n|cFFFFD200Zone: |rSuramar"
--   "|cFFFFD200Pet Battle: |rElwynn Forest, Westfall"
-- This turns that into a source type ("Drop", "Pet Battle", ...) and a list
-- of zones. The labels come from the game, so they are already in the
-- player's language; the current-zone check also falls back to a plain text
-- search so it works even when a label isn't recognised.
-------------------------------------------------------------------------------
local _, NS = ...

NS.Sources = {}

local ipairs  = ipairs
local type    = type
local table_sort = table.sort

-- Labels whose value is a list of zones. "Zone" is the usual one; wild pets
-- list the zones you can battle them in under "Pet Battle".
local function ZoneLabels()
  local labels = { ["Zone"] = true, ["Pet Battle"] = true }
  if BATTLE_PET_SOURCE_5 then labels[BATTLE_PET_SOURCE_5] = true end -- Pet Battle, localised
  if ZONE then labels[ZONE] = true end                               -- "Zone", localised
  return labels
end

--- Parses a species' source text.
--- Returns { type = "Drop", lines = { {label, value}, ... }, zones = { ... }, text = plain }
function NS.Sources:Parse(sourceText)
  local plain = NS.Utils:StripCodes(sourceText)
  local result = { type = nil, lines = {}, zones = {}, text = plain }
  local zoneLabels = ZoneLabels()
  local seen = {}
  for line in plain:gmatch("[^\r\n]+") do
    local label, value = line:match("^%s*([^:]+):%s*(.-)%s*$")
    if label then
      label = NS.Utils:Trim(label)
      result.lines[#result.lines + 1] = { label = label, value = value }
      if not result.type then result.type = label end
      if zoneLabels[label] then
        for part in value:gmatch("[^,]+") do
          local zone = NS.Utils:Trim(part)
          if zone ~= "" and not seen[zone] then
            seen[zone] = true
            result.zones[#result.zones + 1] = zone
          end
        end
      end
    else
      local bare = NS.Utils:Trim(line)
      if bare ~= "" then
        result.lines[#result.lines + 1] = { value = bare }
        -- A bare line such as "Promotional" or "Pet Store" is its own source type.
        if not result.type then result.type = bare end
      end
    end
  end
  result.type = result.type or "Unknown"
  return result
end

--- Name of the zone the player is in, or nil.
function NS.Sources:CurrentZone()
  local name = GetRealZoneText and GetRealZoneText()
  if (not name or name == "") and C_Map and C_Map.GetBestMapForUnit then
    local mapID = C_Map.GetBestMapForUnit("player")
    local info = mapID and C_Map.GetMapInfo(mapID)
    name = info and info.name
  end
  if name == "" then return nil end
  return name
end

--- True when this species can be found in the named zone.
function NS.Sources:InZone(source, zone)
  if not source or not zone then return false end
  for _, z in ipairs(source.zones) do
    if z == zone then return true end
  end
  -- Fallback for labels we don't parse: the zone named anywhere in the text.
  return source.text:find(zone, 1, true) ~= nil
end

--- Every source type seen in a list of species, sorted, for the menu.
function NS.Sources:Types(speciesList)
  local seen, out = {}, {}
  for _, sp in ipairs(speciesList) do
    local t = sp.source and sp.source.type
    if type(t) == "string" and not seen[t] then
      seen[t] = true
      out[#out + 1] = t
    end
  end
  table_sort(out)
  return out
end
