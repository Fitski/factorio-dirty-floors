-- Footprints on paved floors: one step of a walker in, a print on the floor out.
--
-- Footprints come from dirty feet and point the way the walker went. For now: players, brown placeholder
-- prints.
--
-- A step and its print happen apart. The step runs in the move event: the dirt counter steps at once, in
-- walk order, and the print to make is written on the work budget's waiting list with where (surface, x, y)
-- and what (shade, direction), since the walker has moved on by the time it is placed. The print is placed
-- a few ticks later, oldest first, after a fresh look at the tile.

local names = require("shared.names")
local dirt_names = require("shared.dirt-names")
local paved_floors = require("script.paved-floors")
local feet = require("script.dirty-feet")
local walkers = require("script.walkers")
local budget = require("script.budget")

local footprints = {}

local COLOUR = "brown" -- Nauvis; a colour per planet comes later
local PLAYER_PRINT = "player-footprint" -- the work budget's job kind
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
  if not shade then return end

  budget.add({
    kind = PLAYER_PRINT,
    surface = surface,
    x = x,
    y = y,
    shade = shade,
    direction = walkers.heading(player, body),
  })
end

-- Whether a waiting print can still land: the tile may have changed since the step. The surface may be
-- gone, the floor mined, a building placed on it, or another print made there.
local function can_land(surface, x, y)
  return surface.valid
    and paved_floors.is_paved(surface.get_tile(x, y).name)
    and not covered(surface, x, y)
    and not has_print(surface, x, y)
end

-- Places a batch of waiting player prints, oldest first, with one create_decoratives call per surface.
-- has_print sees only what is already on the floor, so a tile stepped on twice in one batch is marked
-- here and keeps the older print.
function footprints.place(prints)
  local by_surface = {} -- surface index -> { surface = LuaSurface, decoratives = { ... } }
  local taken = {}
  for _, p in ipairs(prints) do
    if can_land(p.surface, p.x, p.y) then
      local index = p.surface.index
      local tile = index .. "," .. p.x .. "," .. p.y
      if not taken[tile] then
        taken[tile] = true
        local group = by_surface[index]
        if not group then
          group = { surface = p.surface, decoratives = {} }
          by_surface[index] = group
        end
        group.decoratives[#group.decoratives + 1] = {
          name = dirt_names.name("player", COLOUR, p.shade, p.direction),
          position = { x = p.x, y = p.y },
          amount = 1,
        }
      end
    end
  end
  for _, group in pairs(by_surface) do
    group.surface.create_decoratives({ check_collision = false, decoratives = group.decoratives })
  end
end

budget.handle(PLAYER_PRINT, footprints.place)

return footprints
