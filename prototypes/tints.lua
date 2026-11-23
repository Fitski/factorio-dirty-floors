-- Pollution tint decoratives, built at load time: one `optimized-decorative` per tint and shade
-- (DecorativePrototype, doc-html/prototype-api.json). Sweepbot cleans any decorative on a paved tile, and one
-- tile holds one tint decorative, so one scrub clears a tile's whole tint.
--
-- Each tint draws from its own sheet, graphics/tints/<tint>.png: grey art with alpha, a film BLOT_TILES tiles wide
-- in VARIATIONS cells side by side (pollution a speckled, mottled soot film, spores a powdery algae film), tinted per
-- shade. The game draws every decorative a little off its tile, up to about half a tile, each tile its own way; a
-- tile-sized square would show that as squares off the grid, a soft film wider than a tile merges with its
-- neighbours into one uneven film.

local dirt_names = require("shared.dirt-names")

local tints = {}

local SHEETS = "__dirty-floors__/graphics/tints/"
local BLOT_TILES = 3
-- A sheet holds 64 pixels to a tile and is drawn at half size, as the game's own high-resolution art.
local SHEET_SCALE = 0.5
local CELL = BLOT_TILES * 64
local VARIATIONS = 4

-- Each tint's colour at its faintest and at its darkest shade; the shades between blend the two. Plain pollution
-- goes from dark brown to near-black, spores from a bright moss green to a deep green, bright enough to show on a
-- grey floor.
local COLOURS = {
  pollution = { faint = { r = 0.19, g = 0.14, b = 0.08 }, dark = { r = 0.08, g = 0.06, b = 0.04 } },
  spores = { faint = { r = 0.36, g = 0.6, b = 0.12 }, dark = { r = 0.18, g = 0.38, b = 0.06 } },
}
-- How opaque each shade is, faintest first: about 0.8 of the first tint's 0.175, 0.235 and 0.3, as the play test
-- asked for a lighter tint. Even the faintest stays visible, because Sweepbot scrubs every shade and a scrub of dirt
-- nobody can see looks like a bot cleaning nothing. Neighbouring films overlap and stack, so a fully tinted floor
-- shows darker than one layer, and the floor still shows through.
local OPACITY = { 0.14, 0.19, 0.24 }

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
      pictures = {
        sheet = {
          filename = SHEETS .. kind .. ".png",
          width = CELL,
          height = CELL,
          variation_count = VARIATIONS,
          line_length = VARIATIONS,
          scale = SHEET_SCALE,
          tint = tint,
        },
      },
    }
  end
  return list
end

return tints
