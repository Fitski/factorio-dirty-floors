-- Pollution tint decoratives, built at load time: one `optimized-decorative` per tint and shade
-- (DecorativePrototype, doc-html/prototype-api.json). Sweepbot cleans any decorative on a paved tile, and one
-- tile holds one tint decorative, so one scrub clears a tile's whole tint.
--
-- PLACEHOLDER ART: the game's soft round light (`__core__/graphics/light-small.png`, 150 x 150 pixels, grey with
-- alpha) scaled to BLOT_TILES tiles wide and tinted; the real tint art comes later. The game draws every decorative
-- a little off its tile, up to about half a tile, each tile its own way; a tile-sized square would show that as
-- squares off the grid, a soft blot wider than a tile turns it into an uneven soot film.

local dirt_names = require("shared.dirt-names")

local tints = {}

local BLOT = "__core__/graphics/light-small.png"
local BLOT_SIZE = 150
local BLOT_TILES = 3
-- A tile is 32 pixels at scale 1.
local BLOT_SCALE = BLOT_TILES * 32 / BLOT_SIZE

-- Each tint's colour at its faintest and at its darkest shade; the shades between blend the two. Plain pollution
-- goes from dark brown to near-black, spores from an olive green to a dark green.
local COLOURS = {
  pollution = { faint = { r = 0.19, g = 0.14, b = 0.08 }, dark = { r = 0.08, g = 0.06, b = 0.04 } },
  spores = { faint = { r = 0.26, g = 0.35, b = 0.095 }, dark = { r = 0.12, g = 0.2, b = 0.04 } },
}
-- How opaque each shade is, faintest first. Even the faintest is plainly visible, because Sweepbot scrubs every
-- shade and a scrub of dirt nobody can see looks like a bot cleaning nothing. Neighbouring blots overlap and stack,
-- so on a fully tinted floor the darkest shade's 0.3 shows about as dark as one layer at 0.6: very dark, never
-- pitch black, and the floor still shows through.
local OPACITY = { 0.175, 0.235, 0.3 }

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
      pictures = { { filename = BLOT, width = BLOT_SIZE, height = BLOT_SIZE, scale = BLOT_SCALE, tint = tint } },
    }
  end
  return list
end

return tints
