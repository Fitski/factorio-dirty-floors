-- How dirty each walker's feet are, kept in `storage` so it survives a save.
--
-- Feet get dirty step by step: a counter per
-- walker. A step on natural ground adds DIRT_PER_STEP, up to the footprint distance. A step on a paved
-- floor leaves one print and takes 1 off. At 0 the feet are clean and the entry goes, so a missing entry
-- means clean feet and `storage` holds only the walkers that are dirty right now.
--
-- storage.dirty_feet[kind][key] = dirt. The kind keeps the keys apart: a player is keyed by its
-- player_index, later walkers (cars, biters) by their unit_number, and both count from 1.

local dirt_names = require("shared.dirt-names")

local feet = {}

-- Dirt picked up per step on natural ground. To be tuned in play tests.
feet.DIRT_PER_STEP = 0.5

-- Creates the table in `storage`. Called on a new save and when the mod is added to an old one.
function feet.init()
  storage.dirty_feet = storage.dirty_feet or {}
end

-- The walkers of one kind; with `create`, made when missing.
local function walkers_of(kind, create)
  local all = storage.dirty_feet
  if create and not all[kind] then all[kind] = {} end
  return all[kind]
end

-- One step of one walker. `paved` is true on a paved floor; `distance` is the footprint distance setting.
-- Returns the shade of the print this step leaves (1 faintest .. dirt_names.SHADES darkest), or nil.
function feet.step(kind, key, paved, distance)
  local walkers = walkers_of(kind, true)
  -- Capped to the current distance each step, so a lowered setting takes hold at once.
  local dirt = math.min(walkers[key] or 0, distance)

  if not paved then
    walkers[key] = math.min(dirt + feet.DIRT_PER_STEP, distance)
    return nil
  end

  if dirt <= 0 then
    walkers[key] = nil
    return nil
  end
  -- The shade shows how dirty the feet are before this step: full feet give the darkest print.
  local shade = math.ceil(dirt / distance * dirt_names.SHADES)
  dirt = dirt - 1
  walkers[key] = dirt > 0 and dirt or nil
  return shade
end

-- The walker is gone from the game: drop its entry.
function feet.forget(kind, key)
  local walkers = walkers_of(kind)
  if walkers then walkers[key] = nil end
end

-- How dirty a walker's feet are now; 0 when clean.
function feet.dirt(kind, key)
  local walkers = walkers_of(kind)
  return walkers and walkers[key] or 0
end

return feet
