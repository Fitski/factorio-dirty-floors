-- The paved floor lookup in the running mod.
--
-- Reads the list the load stage wrote into the mod-data prototype (`prototypes.mod_data`, LuaModData
-- `data`, doc-html). The list lives in a local table, never in `storage`: prototypes are the same for
-- the whole session, so there is nothing to save.

local names = require("shared.names")

local paved = {}

local floors -- set of paved floor names, filled by paved.load() at startup

local function read_list()
  local mod_data = prototypes.mod_data[names.paved_floors_mod_data]
  assert(mod_data, "dirty-floors: the paved floor list (mod-data " .. names.paved_floors_mod_data
    .. ") is missing; another mod may have removed it")
  local list = mod_data.data.floors
  local set = {}
  for _, name in ipairs(list) do
    set[name] = true
  end
  return set, #list
end

-- Reads the list at startup and logs its size, so the log shows what the running mod knows.
function paved.load()
  local count
  floors, count = read_list()
  log("dirty-floors: running mod read " .. count .. " paved floors")
end

-- True when the named tile is a paved floor. Needs paved.load() first; control.lua calls it at startup.
function paved.is_paved(tile_name)
  return floors[tile_name] == true
end

return paved
