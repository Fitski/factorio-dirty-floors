-- Pollution tint decoratives, built at load time: one `optimized-decorative` per tint and shade
-- (DecorativePrototype, doc-html/prototype-api.json). Sweepbot cleans any decorative on a paved tile, and one
-- tile holds one tint decorative, so one scrub clears a tile's whole tint.
--
-- PLACEHOLDER ART: the game's white square (`__core__/graphics/white-square.png`, 10 x 10 pixels) stretched over
-- one tile and tinted; the real tint art comes later.

local dirt_names = require("shared.dirt-names")

local tints = {}

local SQUARE = "__core__/graphics/white-square.png"
local SQUARE_SIZE = 10
-- A tile is 32 pixels at scale 1.
local TILE_SCALE = 32 / SQUARE_SIZE

-- Each tint's colour at its faintest and at its darkest shade; the shades between blend the two. Plain pollution
-- goes from brown to near-black, spores from a yellowish green to a dark green.
local COLOURS = {
  pollution = { faint = { r = 0.3, g = 0.22, b = 0.12 }, dark = { r = 0.08, g = 0.06, b = 0.04 } },
  spores = { faint = { r = 0.4, g = 0.5, b = 0.15 }, dark = { r = 0.12, g = 0.2, b = 0.04 } },
}
-- How opaque each shade is, faintest first. The darkest stops at 0.6: very dark, never pitch black, and the
-- floor still shows through.
local OPACITY = { 0.15, 0.25, 0.35, 0.47, 0.6 }

local function blend(a, b, t)
  return a + (b - a) * t
end

-- The decoratives of one tint: every shade.
function tints.prototypes(kind)
  assert(#OPACITY == dirt_names.TINT_SHADES, "one opacity per tint shade")
  local colours = assert(COLOURS[kind], "no colours for tint " .. tostring(kind))
  local list = {}
  for shade = 1, dirt_names.TINT_SHADES do
    local t = (shade - 1) / (dirt_names.TINT_SHADES - 1)
    local a = OPACITY[shade]
    -- The game blends with premultiplied alpha, so the colour is multiplied by the opacity.
    local tint = {
      r = blend(colours.faint.r, colours.dark.r, t) * a,
      g = blend(colours.faint.g, colours.dark.g, t) * a,
      b = blend(colours.faint.b, colours.dark.b, t) * a,
      a = a,
    }
    list[#list + 1] = {
      type = "optimized-decorative",
      name = dirt_names.tint_name(kind, shade),
      -- Right above the floor, under the footprints (render layer "decorative") and everything built on it
      -- (RenderLayer, doc-html).
      render_layer = "above-tiles",
      pictures = { { filename = SQUARE, width = SQUARE_SIZE, height = SQUARE_SIZE, scale = TILE_SCALE, tint = tint } },
    }
  end
  return list
end

return tints
