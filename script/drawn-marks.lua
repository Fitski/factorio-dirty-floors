-- Marks the mod draws itself: car tyre marks and the tank's tracks (dirt_names.DRAWN).
--
-- A decorative sits on a whole tile, and the game draws each one shifted inside its tile, so a straight track of
-- decoratives breaks into steps and lies off the vehicle. These marks are drawn instead (LuaRendering.draw_sprite)
-- at the vehicle's real position and turned the way it points, so they lie under its wheels or tracks. Each still
-- puts an invisible decorative on its tile: that is what Sweepbot finds and scrubs. The decorative's trigger effect
-- plays as Sweepbot's scrub explosion, and its script effect (on_script_trigger_effect) takes the drawing away.
--
-- A drawing goes with its tile's print in every other way too: a new print on the tile replaces it, a mined floor
-- takes it (footprints.lua), and a look over the drawings, a few each tick, takes away any whose decorative is gone
-- by another way (a building placed over it, another mod, the map editor).
--
-- storage.drawn_marks = { ["surface,x,y"] = { id = render object id, surface = surface index, x, y } }, one per tile;
-- storage.drawn_cursor = the key the look reached.

local names = require("shared.names")
local dirt_names = require("shared.dirt-names")
local dirt_colours = require("shared.dirt-colours")
local sheets = require("prototypes.footprint-sheets")

local drawn = {}

-- Drawings looked at per tick for a decorative that is gone.
drawn.LOOK_PER_TICK = 2

-- Whether marks of `kind` are drawn by the mod: a mark of dirt_names.DRAWN that has a sheet to draw from (the load
-- stage makes its sprites from the sheet, footprints.drawn_sprites).
function drawn.draws(kind)
  return dirt_names.DRAWN[kind] == true and sheets[kind] ~= nil
end

-- Every decorative name of a drawn mark.
local DRAWN_NAMES = {}
for _, kind in ipairs(dirt_names.MARKS) do
  if drawn.draws(kind) then
    for name in pairs(dirt_names.shades(kind)) do DRAWN_NAMES[name] = true end
  end
end

local function key_of(surface_index, x, y)
  return surface_index .. "," .. x .. "," .. y
end

local function marks()
  local list = storage.drawn_marks
  if not list then
    list = {}
    storage.drawn_marks = list
  end
  return list
end

local function destroy(seen)
  local object = rendering.get_object_by_id(seen.id)
  if object then object.destroy() end
end

-- Takes away the drawing on tile (x, y) of the surface with this index, if there is one.
function drawn.erase(surface_index, x, y)
  local list = storage.drawn_marks
  if not list then return end
  local key = key_of(surface_index, x, y)
  local seen = list[key]
  if not seen then return end
  destroy(seen)
  list[key] = nil
end

-- Draws a mark of `kind` for tile (x, y) of `surface`, in the planet colour `colour` at `shade`, centred on `at` (a
-- position) and turned to `orientation` (0 north, clockwise), in place of any drawing the tile had. The variation
-- follows from the tile, so a trail does not repeat one picture.
function drawn.draw(surface, x, y, kind, colour, shade, at, orientation)
  drawn.erase(surface.index, x, y)
  local variation = (x * 7 + y * 13) % sheets[kind].variations + 1
  local colour_tint = dirt_colours.TINTS[colour] or dirt_colours.TINTS[dirt_names.DEFAULT_COLOUR]
  local kept = dirt_colours.KEPT
  local object = rendering.draw_sprite({
    sprite = dirt_names.drawn_sprite(kind, shade, variation),
    surface = surface,
    target = at,
    orientation = orientation,
    -- The game blends with premultiplied alpha; the art carries the shade in its own alpha.
    tint = { r = colour_tint.r * kept, g = colour_tint.g * kept, b = colour_tint.b * kept, a = 1 },
    -- Where decoratives are drawn: above the floor, below belts and buildings.
    render_layer = "decorative",
  })
  marks()[key_of(surface.index, x, y)] = { id = object.id, surface = surface.index, x = x, y = y }
end

-- A script trigger effect played (on_script_trigger_effect): Sweepbot scrubbed a drawn mark's decorative off its
-- tile, and plays its scrub explosion in the tile's middle.
function drawn.scrubbed(event)
  if event.effect_id ~= names.scrubbed_effect then return end
  local position = event.target_position or event.source_position
  if not position then return end
  drawn.erase(event.surface_index, math.floor(position.x), math.floor(position.y))
end

local function holds_drawn_mark(surface, x, y)
  for _, found in ipairs(surface.find_decoratives_filtered({ position = { x = x, y = y } })) do
    if DRAWN_NAMES[found.decorative.name] then return true end
  end
  return false
end

-- Each tick: looks at the next few drawings and takes away any whose decorative is gone, or whose surface is.
function drawn.look()
  local list = storage.drawn_marks
  if not list then return end
  local key = storage.drawn_cursor
  if key ~= nil and list[key] == nil then key = nil end
  for _ = 1, drawn.LOOK_PER_TICK do
    key = next(list, key)
    if key == nil then break end
    local seen = list[key]
    local surface = game.surfaces[seen.surface]
    if not (surface and surface.valid and holds_drawn_mark(surface, seen.x, seen.y)) then
      destroy(seen)
      -- Clearing a field while going through the table with next is allowed (Lua 5.2 manual, `next`).
      list[key] = nil
    end
  end
  storage.drawn_cursor = key
end

return drawn
