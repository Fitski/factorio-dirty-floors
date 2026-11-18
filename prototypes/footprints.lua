-- Footprint decoratives, built at load time.
--
-- Sweepbot cleans any decorative on a paved tile, so each footprint is an
-- `optimized-decorative` (DecorativePrototype, doc-html/prototype-api.json). Decoratives cannot be rotated
-- when placed, so every direction is its own prototype, and so is every fade shade.
--
-- PLACEHOLDER ART: the game's orange hint arrows (`__core__/graphics/arrows/`), tinted brown; a diagonal is
-- two arrows on top of each other. The real footprint art comes later.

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
-- Brown, for Nauvis. The footprint colour follows the planet.
local BROWN = { r = 0.45, g = 0.3, b = 0.15 }
-- Opacity per shade, faintest first. The game blends with premultiplied alpha, so the colour is
-- multiplied by the opacity too.
local OPACITY = { 0.3, 0.5, 0.75, 1 }

local function arrow(which, opacity)
  local size = ARROW_SIZE[which]
  return {
    filename = ARROWS .. which .. ".png",
    width = size[1],
    height = size[2],
    scale = 0.3,
    tint = { r = BROWN.r * opacity, g = BROWN.g * opacity, b = BROWN.b * opacity, a = opacity },
  }
end

-- The footprint decoratives of one walker kind and colour: every shade in every direction.
function footprints.prototypes(kind, colour)
  assert(#OPACITY == dirt_names.SHADES, "one opacity per shade")
  local list = {}
  for shade = 1, dirt_names.SHADES do
    for _, direction in ipairs(dirt_names.DIRECTIONS) do
      local layers = {}
      for _, which in ipairs(DIRECTION_ARROWS[direction]) do
        layers[#layers + 1] = arrow(which, OPACITY[shade])
      end
      list[#list + 1] = {
        type = "optimized-decorative",
        name = dirt_names.name(kind, colour, shade, direction),
        -- Above the ground and the floor's own decals, below belts (RenderLayer, doc-html).
        render_layer = "decorative",
        pictures = { { layers = layers } },
      }
    end
  end
  return list
end

return footprints
