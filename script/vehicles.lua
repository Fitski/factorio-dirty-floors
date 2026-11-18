-- Vehicles on the ground leave marks: cars tyre marks, the tank its tracks, spidertrons leg marks.
--
-- The game raises no event when a vehicle moves, and a spidertron on autopilot has no player in it, so the
-- mod keeps its own list of vehicles and looks at each one on a rhythm. A vehicle joins the list when it is
-- built (vehicles.add, from the build events) and leaves it when it is gone (mined, destroyed or removed by a
-- script: the next look finds it no longer valid). Vehicles already in a save when the mod is added are found
-- once by a search.
--
-- At each look the vehicle's position is rounded down to its tile and compared with the tile written down at
-- the last look. A new tile is a step. A fast vehicle crosses several tiles between two looks: the tiles on
-- the straight line from the old tile to the new one are filled in, each its own step, so the trail has no
-- gaps and fades step by step. A straight line cuts corners, so the looks come often enough that a cut stays
-- small.
--
-- storage.vehicles = { [1 .. LOOK_EVERY] = { [unit_number] = { entity, mark, surface_index, x, y } } }: the
-- vehicles split into LOOK_EVERY groups by unit_number, and each tick looks at one group, so each vehicle is
-- looked at every LOOK_EVERY ticks and the work is spread evenly.

local names = require("shared.names")
local walkers = require("script.walkers")
local feet = require("script.dirty-feet")
local footprints = require("script.footprints")

local vehicles = {}

-- Ticks between two looks at one vehicle. At 100 km/h (about 0.46 tiles per tick) a car crosses about
-- 2 tiles between looks. To be tuned in play tests.
vehicles.LOOK_EVERY = 5
-- The most tiles filled in between two looks. A longer jump is a teleport (by another mod's script): the
-- new tile is written down and nothing is filled in, so no trail is drawn across the map.
vehicles.MAX_FILL = 32

local function group_of(unit_number)
  return unit_number % vehicles.LOOK_EVERY + 1
end

local function tile_of(entity)
  local position = entity.position
  return math.floor(position.x), math.floor(position.y)
end

-- Writes a vehicle into the list when it leaves marks.
local function put(groups, entity)
  local mark = walkers.vehicle_mark(entity)
  if not mark then return end
  local x, y = tile_of(entity)
  groups[group_of(entity.unit_number)][entity.unit_number] = {
    entity = entity,
    mark = mark,
    surface_index = entity.surface.index,
    x = x,
    y = y,
  }
end

-- The list, made when missing or when LOOK_EVERY changed since it was made (the groups no longer match): every
-- vehicle on every surface is then found by a search. A save that had this mod before vehicles came gets no
-- on_configuration_changed when the version stays, so the list is made at the first look too.
local function groups()
  local list = storage.vehicles
  if list and #list == vehicles.LOOK_EVERY then return list end
  list = {}
  for i = 1, vehicles.LOOK_EVERY do list[i] = {} end
  storage.vehicles = list
  local listed = {}
  for _, surface in pairs(game.surfaces) do
    for _, entity in pairs(surface.find_entities_filtered({ type = walkers.VEHICLE_TYPES })) do
      put(list, entity)
      listed[entity.unit_number] = true
    end
  end
  -- A vehicle gone since the old list was last looked at would keep its dirt for good: drop it.
  local dirty = storage.dirty_feet and storage.dirty_feet.vehicle
  for unit_number in pairs(dirty or {}) do
    if not listed[unit_number] then dirty[unit_number] = nil end
  end
  return list
end

-- Makes the list. Called on a new save and when the mod is added to an old one.
function vehicles.init()
  groups()
end

-- A vehicle was built (or cloned, or revived by a script).
function vehicles.add(entity)
  if not (entity and entity.valid) then return end
  put(groups(), entity)
end

-- The steps of a vehicle that went from tile (x0, y0) to tile (x1, y1) since the last look: every tile on the
-- straight line, the new tile last. All point the way the line goes.
local function fill(seen, surface, x0, y0, x1, y1)
  local dx, dy = x1 - x0, y1 - y0
  local count = math.max(math.abs(dx), math.abs(dy))
  if count > vehicles.MAX_FILL then return end
  local direction = walkers.step_heading(dx, dy)
  local unit_number = seen.entity.unit_number
  for i = 1, count do
    local x = x0 + math.floor(i * dx / count + 0.5)
    local y = y0 + math.floor(i * dy / count + 0.5)
    footprints.vehicle_stepped(unit_number, seen.mark, surface, x, y, direction)
  end
end

-- One tick's look at one group of vehicles (on_tick).
function vehicles.look(tick)
  local group = groups()[tick % vehicles.LOOK_EVERY + 1]
  local on = settings.global[names.setting_vehicle_marks].value
  for unit_number, seen in pairs(group) do
    local entity = seen.entity
    if not entity.valid then
      group[unit_number] = nil
      feet.forget("vehicle", unit_number)
    else
      local surface = entity.surface
      local x, y = tile_of(entity)
      -- On another surface (moved by a script) the old tile means nothing there: only the new one is
      -- written down. With the setting off the tile is still written down, so turning it on draws no
      -- trail from where the vehicle stood back then.
      if on and surface.index == seen.surface_index and (x ~= seen.x or y ~= seen.y) then
        fill(seen, surface, seen.x, seen.y, x, y)
      end
      seen.surface_index, seen.x, seen.y = surface.index, x, y
    end
  end
end

return vehicles
