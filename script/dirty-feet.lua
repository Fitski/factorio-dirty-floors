-- How dirty each walker's feet are, kept in `storage` so it survives a save.
--
-- Feet get dirty step by step: a counter per
-- walker. A step on natural ground adds DIRT_PER_STEP, up to the footprint distance. A step on a paved
-- floor takes 1 off and leaves one print (a caller may skip some: step returns how many paved steps the feet
-- made since they last got dirty, so a walker can print every second one). A step onto a tile that already
-- holds a print takes nothing off: the dirt there keeps the feet dirty, so the trail runs on. At 0 the feet are
-- clean and the entry goes, so a missing entry means clean feet and `storage` holds only the walkers that are
-- dirty right now.
--
-- The feet take the colour of the ground they last got dirty on, and their prints keep it until they get
-- dirty somewhere else.
--
-- storage.dirty_feet[kind][key] = { dirt = number, colour = footprint colour, paved_steps = number or nil }.
-- The kind keeps the keys apart: a player is keyed by its player_index, later walkers (cars, biters) by their
-- unit_number, and both count from 1.
--
-- storage.last_foot[kind][key] = the foot of the walker's last print, for a mark whose prints alternate feet
-- (dirt_names.FEET). Kept apart from the dirt, so a walker whose feet ran clean goes on with the other foot.

local dirt_names = require("shared.dirt-names")

local feet = {}

-- Dirt picked up per step on natural ground: at the default footprint distance (32), 16 steps on natural ground
-- make the feet as dirty as they get.
feet.DIRT_PER_STEP = 2

-- Creates the table in `storage`. Called on a new save and when the mod is added to an old one.
function feet.init()
  storage.dirty_feet = storage.dirty_feet or {}
  storage.last_foot = storage.last_foot or {}
end

-- The walkers of one kind; with `create`, made when missing.
local function walkers_of(kind, create)
  local all = storage.dirty_feet
  if create and not all[kind] then all[kind] = {} end
  return all[kind]
end

-- A walker's entry, or nil when its feet are clean. A save made before colours holds only the dirt, a
-- number: it reads as the default colour.
local function entry_of(walkers, key)
  local entry = walkers[key]
  if type(entry) == "number" then
    entry = { dirt = entry, colour = dirt_names.DEFAULT_COLOUR }
    walkers[key] = entry
  end
  return entry
end

-- One step of one walker. `paved` is true on a paved floor; `distance` is the footprint distance setting;
-- `colour` is the footprint colour of the ground stepped on, used only on natural ground. `pickup` is the dirt a
-- natural-ground step adds (DIRT_PER_STEP when not given). `on_print` is true for a paved tile that already holds
-- a print: the step takes no dirt off.
-- Returns the shade of the print this step leaves (1 faintest .. dirt_names.SHADES darkest), its colour and how
-- many paved steps the feet made since they last got dirty, or nil when the feet are clean or on natural ground.
function feet.step(kind, key, paved, distance, colour, pickup, on_print)
  local walkers = walkers_of(kind, true)
  local entry = entry_of(walkers, key)
  -- Capped to the current distance each step, so a lowered setting takes hold at once.
  local dirt = math.min(entry and entry.dirt or 0, distance)

  if not paved then
    dirt = math.min(dirt + (pickup or feet.DIRT_PER_STEP), distance)
    if entry then
      entry.dirt, entry.colour, entry.paved_steps = dirt, colour, nil
    else
      walkers[key] = { dirt = dirt, colour = colour }
    end
    return nil
  end

  if dirt <= 0 then
    walkers[key] = nil
    return nil
  end
  -- The shade shows how dirty the feet are before this step: full feet give the darkest print.
  local shade = math.ceil(dirt / distance * dirt_names.SHADES)
  local paved_steps = (entry.paved_steps or 0) + 1
  if not on_print then dirt = dirt - 1 end
  if dirt > 0 then
    entry.dirt, entry.paved_steps = dirt, paved_steps
  else
    walkers[key] = nil
  end
  return shade, entry.colour, paved_steps
end

-- The shade and colour of a print the walker's feet leave now, without a step, or nil when they are clean. For a
-- legged walker whose body's steps keep its dirt (footprints.leg_landed). `distance` as in feet.step.
-- Reads only, as feet.dirt: an entry from before colours stays a number and reads as the default colour.
function feet.shade(kind, key, distance)
  local dirt = math.min(feet.dirt(kind, key), distance)
  if dirt <= 0 then return nil end
  local entry = walkers_of(kind)[key]
  return math.ceil(dirt / distance * dirt_names.SHADES), type(entry) == "table" and entry.colour or dirt_names.DEFAULT_COLOUR
end

-- The foot that leaves a walker's next print, for a mark whose prints alternate between the feet in `order`
-- (dirt_names.FEET): the one after the foot of its last print, the first one at its first print. Each call is a print.
-- The list is made when missing, as a save made before feet has none.
function feet.next_foot(kind, key, order)
  storage.last_foot = storage.last_foot or {}
  local walkers = storage.last_foot[kind]
  if not walkers then
    walkers = {}
    storage.last_foot[kind] = walkers
  end
  local last, foot = walkers[key], order[1]
  for i, f in ipairs(order) do
    if f == last then foot = order[i % #order + 1] end
  end
  walkers[key] = foot
  return foot
end

-- The walker is gone from the game: drop its entry and its last foot.
function feet.forget(kind, key)
  local walkers = walkers_of(kind)
  if walkers then walkers[key] = nil end
  local feet_of = storage.last_foot and storage.last_foot[kind]
  if feet_of then feet_of[key] = nil end
end

-- How dirty a walker's feet are now; 0 when clean. Reads only: an entry from before colours stays a number.
function feet.dirt(kind, key)
  local walkers = walkers_of(kind)
  local entry = walkers and walkers[key]
  if type(entry) == "number" then return entry end
  return entry and entry.dirt or 0
end

return feet
