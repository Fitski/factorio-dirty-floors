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
-- A spidertron's body steps make its feet dirty and clean as a car's wheels, but its marks land under its legs: while
-- its feet are dirty, each look reads its legs (script/legs.lua), and each foot that landed on a new tile leaves a
-- mark there at the feet's shade.
--
-- A car's tyre marks and a tank's tracks are drawn where the vehicle drove (script/drawn-marks.lua): each filled-in
-- tile's mark lies its share of the way between the vehicle's real positions at the two looks, turned between its
-- two orientations.
--
-- storage.vehicles = { [1 .. LOOK_EVERY] = { [unit_number] = { entity, mark, surface_index, x, y } } }: the
-- vehicles split into LOOK_EVERY groups by unit_number, and each tick looks at one group, so each vehicle is
-- looked at every LOOK_EVERY ticks and the work is spread evenly. An entry also keeps { fx, fy, fo = its position
-- and orientation at the last look }, and a spidertron's { heading = the way it last went, legs = what is seen of
-- its legs (script/legs.lua) }.

local names = require("shared.names")
local mod_settings = require("script.mod-settings")
local walkers = require("script.walkers")
local feet = require("script.dirty-feet")
local footprints = require("script.footprints")
local legs = require("script.legs")

local vehicles = {}

-- Ticks between two looks at one vehicle. At 100 km/h (about 0.46 tiles per tick) a car crosses about
-- 2 tiles between looks. To be tuned in play tests.
vehicles.LOOK_EVERY = 5
-- The most tiles filled in between two looks. A longer jump is a teleport (by another mod's script): the
-- new tile is written down and nothing is filled in, so no trail is drawn across the map.
vehicles.MAX_FILL = 32

-- The mark of the vehicles that walk on legs: spidertrons.
local LEGGED = "spider"

-- A body that moved less than this between two looks (in tiles, each way) stood: its heading stays the way it last
-- went.
local STOOD = 0.05

local function group_of(unit_number)
  return unit_number % vehicles.LOOK_EVERY + 1
end

local function tile_of(entity)
  local position = entity.position
  return math.floor(position.x), math.floor(position.y)
end

-- Writes a vehicle into the list when it leaves marks; returns whether it does.
local function put(groups, entity)
  local mark = walkers.vehicle_mark(entity)
  if not mark then return false end
  local x, y = tile_of(entity)
  groups[group_of(entity.unit_number)][entity.unit_number] = {
    entity = entity,
    mark = mark,
    surface_index = entity.surface.index,
    x = x,
    y = y,
  }
  return true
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
      if put(list, entity) then listed[entity.unit_number] = true end
    end
  end
  -- A vehicle gone since the old list was last looked at, or one that no longer leaves marks, would keep its dirt
  -- for good: drop it.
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

-- Reads every vehicle's marks again (on_configuration_changed): a mod added, removed or updated may change what
-- marks a vehicle leaves, or whether it leaves any. The list is made anew by a search, as for a save the mod is
-- added to.
function vehicles.refresh()
  storage.vehicles = nil
  groups()
end

-- A vehicle was built (or cloned, or revived by a script).
function vehicles.add(entity)
  if not (entity and entity.valid) then return end
  put(groups(), entity)
end

-- The steps of a vehicle that went from tile (x0, y0) to tile (x1, y1) since the last look: every tile on the
-- straight line (footprints.vehicle_moved), unless the jump is a teleport. A spidertron's steps leave no mark: its
-- marks land under its legs (feet_look). `path` holds the real positions and orientations at both looks, when the
-- last look saw them.
local function fill(seen, surface, x0, y0, x1, y1, path)
  if math.max(math.abs(x1 - x0), math.abs(y1 - y0)) > vehicles.MAX_FILL then return end
  local mark = seen.mark ~= LEGGED and seen.mark or nil
  footprints.vehicle_moved(seen.entity.unit_number, mark, surface, x0, y0, x1, y1, path)
end

-- One look at a spidertron's feet while they are dirty: each foot that landed on a new tile leaves a mark there,
-- pointing the way the body last went (a foot lands a look after the body moved it there); before the body has gone
-- anywhere, the way the foot stepped. Clean feet leave nothing, so their legs are not read.
local function feet_look(seen, surface, tick)
  local unit_number = seen.entity.unit_number
  if feet.dirt("vehicle", unit_number) <= 0 then return end
  seen.legs = seen.legs or {}
  legs.look(seen.legs, seen.entity.get_spider_legs(), tick, function(x, y, from_x, from_y)
    footprints.leg_landed(unit_number, seen.mark, surface, x, y,
      seen.heading or walkers.step_heading(x - from_x, y - from_y))
  end)
end

-- One tick's look at one group of vehicles (on_tick).
function vehicles.look(tick)
  local group = groups()[tick % vehicles.LOOK_EVERY + 1]
  local on = mod_settings.get(names.setting_vehicle_marks)
  for unit_number, seen in pairs(group) do
    local entity = seen.entity
    if not entity.valid then
      group[unit_number] = nil
      feet.forget("vehicle", unit_number)
    else
      local surface = entity.surface
      local position = entity.position
      local x, y = math.floor(position.x), math.floor(position.y)
      -- On another surface (moved by a script) the old tile means nothing there: only the new one is
      -- written down. With the setting off the tile is still written down, so turning it on draws no
      -- trail from where the vehicle stood back then.
      local same_surface = surface.index == seen.surface_index
      local orientation = entity.orientation
      if on and same_surface and (x ~= seen.x or y ~= seen.y) then
        local path = seen.fx and seen.fo and orientation and
          { x0 = seen.fx, y0 = seen.fy, o0 = seen.fo, x1 = position.x, y1 = position.y, o1 = orientation } or nil
        fill(seen, surface, seen.x, seen.y, x, y, path)
      end
      if seen.mark == LEGGED then
        if same_surface and seen.fx then
          local dx, dy = position.x - seen.fx, position.y - seen.fy
          if math.abs(dx) >= STOOD or math.abs(dy) >= STOOD then seen.heading = walkers.step_heading(dx, dy) end
        end
        if on then feet_look(seen, surface, tick) end
      end
      seen.fx, seen.fy, seen.fo = position.x, position.y, orientation
      seen.surface_index, seen.x, seen.y = surface.index, x, y
    end
  end
end

return vehicles
