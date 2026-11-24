-- The paved floor lookup in the running mod.
--
-- Reads the list the load stage wrote into the mod-data prototype (`prototypes.mod_data`, LuaModData
-- `data`, doc-html). The list lives in a local table, never in `storage`: prototypes are the same for
-- the whole session, so there is nothing to save.

local names = require("shared.names")

local paved = {}

local floors -- set of paved floor names, filled by paved.load() at startup
local list -- the same names as a list, for API calls that filter tiles by name

local function read_list()
  local mod_data = prototypes.mod_data[names.paved_floors_mod_data]
  assert(mod_data, "dirty-floors: the paved floor list (mod-data " .. names.paved_floors_mod_data
    .. ") is missing; another mod may have removed it")
  local names_list = mod_data.data.floors
  local set = {}
  for _, name in ipairs(names_list) do
    set[name] = true
  end
  return set, names_list
end

-- Reads the list at startup and logs its size, so the log shows what the running mod knows.
function paved.load()
  floors, list = read_list()
  log("dirty-floors: running mod read " .. #list .. " paved floors")
end

-- True when the named tile is a paved floor. Needs paved.load() first; control.lua calls it at startup.
function paved.is_paved(tile_name)
  return floors[tile_name] == true
end

-- The names of every paved floor, as a list. Callers must not change it.
function paved.names()
  return list
end

-- Whether a walker can stand on the named tile: water, lava and oil ocean have the `player` layer in their
-- collision mask, so no feet or wheels touch them. Read once per tile name.
local standable = {}
function paved.can_stand(tile_name)
  local known = standable[tile_name]
  if known == nil then
    known = not prototypes.tile[tile_name].collision_mask.layers["player"]
    standable[tile_name] = known
  end
  return known
end

-- Whether the named tile is natural ground a walker can stand on: not a paved floor, not water or lava.
function paved.is_natural_ground(tile_name)
  return not floors[tile_name] and paved.can_stand(tile_name)
end

return paved
