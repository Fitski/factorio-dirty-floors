-- Footprint decoratives, built at load time.
--
-- Sweepbot cleans any decorative on a paved tile, so each footprint is an
-- `optimized-decorative` (DecorativePrototype, doc-html/prototype-api.json). Decoratives cannot be rotated
-- when placed, so every direction is its own prototype, and so is every shade and colour.
--
-- A mark with a sprite sheet (graphics/footprints/<mark>.png, laid out in prototypes/footprint-sheets.lua) draws
-- every print from it: grey art with its own alpha per shade, tinted per planet colour, so the colours share one
-- picture. A mark with feet (dirt_names.FEET) has a print per foot, each drawn from its foot's rows.
--
-- PLACEHOLDER ART for a mark with no sheet yet: the game's orange hint arrows (`__core__/graphics/arrows/`),
-- tinted per colour; a diagonal is two arrows on top of each other. Each kind of mark has its own arrow size, as
-- the tint already carries the planet colour.

local dirt_names = require("shared.dirt-names")
local sheets = require("prototypes.footprint-sheets")

local footprints = {}

local SHEETS = "__dirty-floors__/graphics/footprints/"
-- A sheet holds 64 pixels to a tile and is drawn at half size, as the game's own high-resolution art.
local SHEET_SCALE = 0.5
-- A mark drawn from another mark's sheet: the small and big stomper's footprint from the medium one's.
local SHEET_OF = { smallheavyfoot = "heavyfoot", bigheavyfoot = "heavyfoot" }
-- A mark drawn bigger or smaller than its sheet, by this factor: a biter's claw, about 0.4 tile on the sheet, would be a speck at play
-- zoom, and at twice that it crowds the trail; a small and a big stomper's footprint keep the size Space Age draws them at against the medium one (0.9, 1.2
-- and 1.6, data/space-age/prototypes/entity/enemies.lua:6424).
local DRAWN_AT = { biter = 1.7, smallheavyfoot = 0.9 / 1.2, bigheavyfoot = 1.6 / 1.2 }

local ARROWS = "__core__/graphics/arrows/hint-orange-arrow-"
-- Pixel sizes of the arrow files in the installed game (2.1.24).
local ARROW_SIZE = { up = { 62, 37 }, down = { 71, 35 }, left = { 43, 73 }, right = { 38, 73 } }
-- The arrows that draw each direction.
local DIRECTION_ARROWS = {
  north = { "up" }, northeast = { "up", "right" }, east = { "right" }, southeast = { "down", "right" },
  south = { "down" }, southwest = { "down", "left" }, west = { "left" }, northwest = { "up", "left" },
}
-- The colour of each planet's dirt (dirt_names.COLOURS). Snow is a blue-grey slush, dark enough to show on Aquilo's
-- white frozen floor; Fulgora's is the rusty mauve of its sand.
local TINTS = {
  brown = { r = 0.45, g = 0.3, b = 0.15 },
  ash = { r = 0.12, g = 0.11, b = 0.1 },
  snow = { r = 0.38, g = 0.46, b = 0.58 },
  fulgora = { r = 0.4, g = 0.22, b = 0.36 },
}
-- Arrow size per kind of mark (dirt_names.MARKS), so the kinds tell apart in game; a mark drawn from another's sheet
-- (SHEET_OF) takes that one's.
local SCALE = {
  player = 0.3, tyre = 0.45, tank = 0.6, spider = 0.2, biter = 0.38, pentapod = 0.5, heavyfoot = 0.55, demolisher = 0.7,
}
-- How opaque the print is per shade, faintest first. The game blends with premultiplied alpha, so the colour is
-- multiplied by the opacity too.
local OPACITY = { 0.3, 0.5, 0.75, 1 }
-- How much of its planet's colour every print keeps at every shade; the rest goes to black, so the prints stand out
-- on a grey floor.
local KEPT = 0.75
-- How much of that a kind of mark keeps on top: the demolisher's track is a little darker still, light enough that its
-- cracks show.
local DARKNESS = { demolisher = 0.9 }
-- How opaque a kind of mark is drawn, where less than its art: a stomper's footprint, in each size, is see-through, so
-- it sits lighter on the floor than its solid shape would.
local OPAQUE = { smallheavyfoot = 0.65, heavyfoot = 0.65, bigheavyfoot = 0.65 }

local function arrow(which, tint, shade, scale, kept)
  local size = ARROW_SIZE[which]
  local opacity, keep = OPACITY[shade], OPACITY[shade] * kept
  return {
    filename = ARROWS .. which .. ".png",
    width = size[1],
    height = size[2],
    scale = scale,
    tint = { r = tint.r * keep, g = tint.g * keep, b = tint.b * keep, a = opacity },
  }
end

-- One print's pictures from its mark's sheet: the cells of its direction in the row of its shade, the mark's
-- faintest shade in the top row (a heavy mark's sheet has one row). A mark with feet has a block of shade rows per
-- foot, the first foot's on top (`foot_index`). Each cell is a variation the game picks from. The art carries the
-- shade in its own alpha, so the tint gives only the colour, and a mark that keeps less of its colour (`kept`) goes
-- that much darker.
local function sheet_pictures(kind, layout, tint, shade, direction_index, kept, foot_index)
  local faintest = dirt_names.faintest(kind)
  -- The game blends with premultiplied alpha, so the colour is multiplied by the opacity too.
  local opaque = OPAQUE[kind] or 1
  local row = (foot_index - 1) * (dirt_names.SHADES - faintest + 1) + shade - faintest
  return {
    sheet = {
      filename = SHEETS .. (SHEET_OF[kind] or kind) .. ".png",
      width = layout.width,
      height = layout.height,
      x = (direction_index - 1) * layout.variations * layout.width,
      y = row * layout.height,
      variation_count = layout.variations,
      line_length = layout.variations,
      scale = SHEET_SCALE * (DRAWN_AT[kind] or 1),
      tint = { r = tint.r * kept * opaque, g = tint.g * kept * opaque, b = tint.b * kept * opaque, a = opaque },
    },
  }
end

local function arrow_pictures(direction, tint, shade, scale, kept)
  local layers = {}
  for _, which in ipairs(DIRECTION_ARROWS[direction]) do
    layers[#layers + 1] = arrow(which, tint, shade, scale, kept)
  end
  return { { layers = layers } }
end

-- The footprint decoratives of one kind of mark and colour: every shade it has (a heavy mark only the full one) in
-- every direction, for each of its feet. A mark with feet and no sheet yet draws both feet with the same arrows.
function footprints.prototypes(kind, colour)
  assert(#OPACITY == dirt_names.SHADES, "one opacity per shade")
  local tint = assert(TINTS[colour], "no tint for colour " .. tostring(colour))
  local scale = assert(SCALE[SHEET_OF[kind] or kind], "no arrow size for mark " .. tostring(kind))
  local kept = KEPT * (DARKNESS[kind] or 1)
  local layout = sheets[SHEET_OF[kind] or kind]
  local list = {}
  for foot_index, foot in ipairs(dirt_names.FEET[kind] or { false }) do
    for shade = dirt_names.faintest(kind), dirt_names.SHADES do
      for index, direction in ipairs(dirt_names.DIRECTIONS) do
        list[#list + 1] = {
          type = "optimized-decorative",
          name = dirt_names.name(kind, colour, shade, direction, foot or nil),
          -- Above the ground and the floor's own decals, below belts (RenderLayer, doc-html).
          render_layer = "decorative",
          pictures = layout and sheet_pictures(kind, layout, tint, shade, index, kept, foot_index)
            or arrow_pictures(direction, tint, shade, scale, kept),
        }
      end
    end
  end
  return list
end

return footprints
