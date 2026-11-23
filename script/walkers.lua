-- Which things in the game leave footprints, and which way they go: players, vehicles and enemies.

local dirt_names = require("shared.dirt-names")

local walkers = {}

-- The body a player walks with, or nil when this player leaves no footprints now:
-- - not walking a character: the editor, god mode, remote view (the map) or waiting to respawn
--   (`LuaPlayer.controller_type`, defines.controllers);
-- - sitting in a vehicle: the vehicle leaves its own marks (walkers.vehicle_mark);
-- - flying: only walkers touching the ground leave prints. A flying character (mech armor) switches to its
--   prototype's `flying_collision_mask`, which has no `player` layer (`character/flying`,
--   data/core/lualib/collision-mask-defaults.lua), while `prototype.collision_mask` stays the walking one,
--   so `is_flying` is the check (LuaControl). The mask check catches a modded character that never
--   touches the ground.
function walkers.player_body(player)
  if player.controller_type ~= defines.controllers.character then return nil end
  local character = player.character
  if not (character and character.valid) then return nil end
  if player.vehicle then return nil end
  if character.is_flying then return nil end
  if not character.prototype.collision_mask.layers["player"] then return nil end
  return character
end

-- defines.direction has 16 directions, clockwise from north. Each maps to one of the 8 footprint
-- directions; an in-between one (north-north-east) takes the one before it. Built from the names, so it
-- does not depend on the numbers behind them.
local SIXTEEN = {
  "north", "northnortheast", "northeast", "eastnortheast", "east", "eastsoutheast", "southeast", "southsoutheast",
  "south", "southsouthwest", "southwest", "westsouthwest", "west", "westnorthwest", "northwest", "northnorthwest",
}
local TO_EIGHT = {}
for i, name in ipairs(SIXTEEN) do
  TO_EIGHT[defines.direction[name]] = dirt_names.DIRECTIONS[math.floor((i - 1) / 2) + 1]
end

-- The way a player went, as one of dirt_names.DIRECTIONS. While the player walks, that is
-- `walking_state.direction` ("Direction where the player is walking", LuaControl); the character may face
-- elsewhere, toward what it shoots. Otherwise (carried by a belt) the way the character faces.
function walkers.heading(player, body)
  local state = player.walking_state
  local direction = (state and state.walking) and state.direction or body.direction
  return TO_EIGHT[direction] or "north"
end

-- The way a step went, from tile (0, 0) to tile (dx, dy), as one of dirt_names.DIRECTIONS. The map's y grows
-- southward. A vehicle's marks point the way it moved, so a car driving backward leaves marks pointing back.
function walkers.step_heading(dx, dy)
  local turn = math.atan2(dx, -dy) / (2 * math.pi) -- 0 north, 0.25 east, clockwise
  local sector = math.floor(turn * 8 + 0.5) % 8
  return dirt_names.DIRECTIONS[sector + 1]
end

-- The entity types whose vehicles leave marks, and the mark each leaves. Any mod's vehicle of these types
-- counts, with no list of mods: a car-like vehicle leaves tyre marks, a spidertron-like one leg marks.
-- Rolling stock (locomotives and wagons) runs on rails and is not listed, so trains leave nothing.
walkers.VEHICLE_TYPES = { "car", "spider-vehicle" }
local MARK_OF_TYPE = { ["car"] = "tyre", ["spider-vehicle"] = "spider" }

-- Whether a prototype's collision mask has the `player` layer: the sign of something that touches the ground.
local function grounded(prototype)
  return prototype.collision_mask.layers["player"] == true
end

-- The marks a vehicle leaves ("tyre", "tank" or "spider"), or nil when it leaves none. The tank is a `car`
-- too, so its name picks its tracks. A car counts when its own collision mask has the `player` layer. A
-- spidertron's body only takes hits (`spider-vehicle` in data/core/lualib/collision-mask-defaults.lua); its
-- legs touch the ground, so it counts when one of its legs has the layer. A modded vehicle that flies
-- (no `player` layer) leaves nothing.
function walkers.vehicle_mark(entity)
  local mark = MARK_OF_TYPE[entity.type]
  if not mark then return nil end
  if mark == "tyre" then
    if not grounded(entity.prototype) then return nil end
    return entity.name == "tank" and "tank" or "tyre"
  end
  for _, leg in ipairs(entity.get_spider_legs()) do
    if grounded(leg.prototype) then return mark end
  end
  return nil
end

-- The enemies that leave prints, by entity type and the mod that created their prototype: the base game's
-- units (its biters and spitters) leave biter prints; Space Age's units (Gleba's wrigglers) pentapod prints, its
-- spider-units (the stompers and strafers) heavy footprints under each foot, and its segmented units (Vulcanus'
-- demolishers) the demolisher track.
-- Another mod's enemies leave nothing for now, with no list of mods: the game names each prototype's creator
-- (`prototypes.get_history`, PrototypeHistory).
local ENEMY_MARKS = {
  ["unit"] = { ["base"] = "biter", ["space-age"] = "pentapod" },
  ["spider-unit"] = { ["space-age"] = "heavyfoot" },
  ["segmented-unit"] = { ["space-age"] = "demolisher" },
}
local enemy_marks = {} -- prototype name -> its mark, or false; read once per name, as prototypes stay fixed
-- Space Age's stompers and strafers come in three sizes, named small-, medium- and big- (data/space-age/prototypes/
-- entity/enemies.lua:6424); a small or big one leaves its own size of heavy footprint, a medium one the plain one.
local SIZED = { small = "smallheavyfoot", big = "bigheavyfoot" }

-- Whether an enemy touches the ground. A unit or a demolisher by its own collision mask, as the game's defaults
-- for both have the `player` layer (data/core/lualib/collision-mask-defaults.lua). A spider-unit's body only
-- takes hits; its legs touch the ground, so it counts when one of its legs has the layer (each leg's prototype is
-- named in `spider_engine.legs`).
local function enemy_grounded(prototype)
  if prototype.type ~= "spider-unit" then return grounded(prototype) end
  for _, leg in ipairs(prototype.spider_engine.legs) do
    if grounded(prototypes.entity[leg.leg]) then return true end
  end
  return false
end

-- The prints an enemy leaves ("biter", "pentapod", a heavy footprint by size or "demolisher"), or nil when it leaves
-- none. `enemy` is a LuaEntity (a unit or spider-unit) or a LuaSegmentedUnit; both name their prototype. A flyer or a
-- swimmer from another mod has no `player` layer and leaves nothing.
function walkers.enemy_mark(enemy)
  local prototype = enemy.prototype
  local name = prototype.name
  local mark = enemy_marks[name]
  if mark == nil then
    local by_creator = ENEMY_MARKS[prototype.type]
    mark = by_creator and by_creator[prototypes.get_history(prototype.type, name).created] or false
    if mark and not enemy_grounded(prototype) then mark = false end
    if mark == "heavyfoot" then mark = SIZED[name:match("^(%a+)%-")] or mark end
    enemy_marks[name] = mark
  end
  return mark or nil
end

return walkers
