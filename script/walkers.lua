-- Which things in the game leave footprints, and which way they go.
-- For now: players. Vehicles and enemies come later.

local dirt_names = require("shared.dirt-names")

local walkers = {}

-- The body a player walks with, or nil when this player leaves no footprints now:
-- - not walking a character: the editor, god mode, remote view (the map) or waiting to respawn
--   (`LuaPlayer.controller_type`, defines.controllers);
-- - sitting in a vehicle: the vehicle leaves its own marks (comes later);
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

return walkers
