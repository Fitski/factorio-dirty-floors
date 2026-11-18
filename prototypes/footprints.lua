-- Footprint decoratives, built at load time.
--
-- Sweepbot cleans any decorative on a paved tile, so each footprint is an
-- `optimized-decorative` (DecorativePrototype, doc-html/prototype-api.json). Decoratives cannot be rotated
-- when placed, so every direction is its own prototype, and so is every darkness level and colour.
--
-- PLACEHOLDER ART: the game's orange hint arrows (`__core__/graphics/arrows/`), tinted per colour; a
-- diagonal is two arrows on top of each other. Each kind of mark has its own arrow size, as the tint
-- already carries the planet colour. The real footprint art comes later.

local dirt_names = require("shared.dirt-names")

local footprints = {}

local ARROWS = "__core__/graphics/arrows/hint-orange-arrow-"
-- Pixel sizes of the arrow files in the installed game (2.1.24).
local ARROW_SIZE = { up = { 62, 37 }, down = { 71, 35 }, left = { 43, 73 }, right = { 38, 73 } }
-- The arrows that draw each direction.
local DIRECTION_ARROWS = {
  north = { "up" }, northeast = { "up", "right" }, east = { "right" }, southeast = { "down", "right" },
  south = { "down" }, southwest = { "down", "left" }, west = { "left" }, northwest = { "up", "left" },
}
-- The colour of each planet's dirt (dirt_names.COLOURS). Fulgora's is a neutral grey placeholder.
local TINTS = {
  brown = { r = 0.45, g = 0.3, b = 0.15 },
  ash = { r = 0.12, g = 0.11, b = 0.1 },
  snow = { r = 0.92, g = 0.94, b = 1 },
  fulgora = { r = 0.4, g = 0.4, b = 0.42 },
}
-- Per darkness level, faintest first: how opaque the print is, and how much of its colour is kept (the
-- rest goes to black). The fade shades only grow more opaque; the worn levels darken the full print. The
-- game blends with premultiplied alpha, so the colour is multiplied by the opacity too.
-- Arrow size per kind of mark (dirt_names.MARKS), so the kinds tell apart in game.
local SCALE = { player = 0.3, tyre = 0.45, tank = 0.6, spider = 0.2, biter = 0.38, pentapod = 0.5, demolisher = 0.7 }
local OPACITY = { 0.3, 0.5, 0.75, 1, 1, 1, 1, 1 }
local BRIGHTNESS = { 1, 1, 1, 1, 0.8, 0.62, 0.46, 0.32 }
-- How much of its colour a kind of mark keeps at every level; the rest goes to black. The demolisher's track is
-- very dark.
local DARKNESS = { demolisher = 0.4 }

local function arrow(which, tint, level, scale, kept)
  local size = ARROW_SIZE[which]
  local opacity, keep = OPACITY[level], OPACITY[level] * BRIGHTNESS[level] * kept
  return {
    filename = ARROWS .. which .. ".png",
    width = size[1],
    height = size[2],
    scale = scale,
    tint = { r = tint.r * keep, g = tint.g * keep, b = tint.b * keep, a = opacity },
  }
end

-- The footprint decoratives of one kind of mark and colour: every darkness level in every direction.
function footprints.prototypes(kind, colour)
  assert(#OPACITY == dirt_names.LEVELS and #BRIGHTNESS == dirt_names.LEVELS, "one opacity and brightness per level")
  local tint = assert(TINTS[colour], "no tint for colour " .. tostring(colour))
  local scale = assert(SCALE[kind], "no arrow size for mark " .. tostring(kind))
  local kept = DARKNESS[kind] or 1
  local list = {}
  for level = 1, dirt_names.LEVELS do
    for _, direction in ipairs(dirt_names.DIRECTIONS) do
      local layers = {}
      for _, which in ipairs(DIRECTION_ARROWS[direction]) do
        layers[#layers + 1] = arrow(which, tint, level, scale, kept)
      end
      list[#list + 1] = {
        type = "optimized-decorative",
        name = dirt_names.name(kind, colour, level, direction),
        -- Above the ground and the floor's own decals, below belts (RenderLayer, doc-html).
        render_layer = "decorative",
        pictures = { { layers = layers } },
      }
    end
  end
  return list
end

return footprints
