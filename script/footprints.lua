-- Footprints on paved floors: one step of a walker in, a print on the floor out.
--
-- Footprints come from dirty feet and point the way the walker went. For now: players, brown placeholder
-- prints.

local names = require("shared.names")
local dirt_names = require("shared.dirt-names")
local paved_floors = require("script.paved-floors")
local feet = require("script.dirty-feet")
local walkers = require("script.walkers")

local footprints = {}

local COLOUR = "brown" -- Nauvis; a colour per planet comes later
local PLAYER_PRINTS = dirt_names.all("player", COLOUR)

-- A building, belt, rail or other `object`-layer entity overlaps the tile: a print would be hidden under
-- it, where Sweepbot cannot reach. The area sits a little inside the tile, so a neighbour whose box only
-- touches the tile's edge does not count.
local function covered(surface, x, y)
  return surface.count_entities_filtered({
    area = { { x + 0.1, y + 0.1 }, { x + 0.9, y + 0.9 } },
    collision_mask = "object",
    limit = 1,
  }) > 0
end

-- The tile already holds a footprint. create_decoratives would merge a second one of the same name into
-- it ("merge decoratives of the same type that already exist", LuaSurface, doc-html), so the tile keeps
-- the print it has; worn trails come later.
local function has_print(surface, x, y)
  return #surface.find_decoratives_filtered({ position = { x = x, y = y }, name = PLAYER_PRINTS, limit = 1 }) > 0
end

-- A player stepped onto a new tile (on_player_changed_position).
function footprints.player_moved(player)
  if not settings.global[names.setting_player_footprints].value then return end
  local body = walkers.player_body(player)
  if not body then return end

  local surface = body.surface
  local x, y = math.floor(body.position.x), math.floor(body.position.y)
  local paved = paved_floors.is_paved(surface.get_tile(x, y).name)
  local distance = settings.global[names.setting_footprint_distance].value

  -- The feet touch the floor whether or not the print can land, so the step always counts.
  local shade = feet.step("player", player.index, paved, distance)
  if not shade or covered(surface, x, y) or has_print(surface, x, y) then return end

  surface.create_decoratives({
    check_collision = false,
    decoratives = {
      { name = dirt_names.name("player", COLOUR, shade, walkers.heading(player, body)), position = { x = x, y = y }, amount = 1 },
    },
  })
end

return footprints
