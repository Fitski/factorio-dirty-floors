-- The naming rule for this mod's dirt decoratives, shared by both stages: the load
-- stage makes one prototype per name, the running mod places them by name.

local dirt_names = {}

-- Footprints point the way the walker went, in eight directions. Clockwise from north, the order of
-- `defines.direction`.
dirt_names.DIRECTIONS = { "north", "northeast", "east", "southeast", "south", "southwest", "west", "northwest" }

-- The kinds of marks, each with its own look: the player's footprints, car tyre marks, the tank's tracks,
-- spidertron leg marks, the prints of biters and spitters, the wriggler's pentapod print, the heavy foot of the
-- legged pentapods (stompers and strafers) in three sizes, as they come (heavyfoot the medium one), and the
-- demolishers' track.
dirt_names.MARKS = {
  "player", "tyre", "tank", "spider", "biter", "pentapod", "smallheavyfoot", "heavyfoot", "bigheavyfoot", "demolisher",
}

-- Marks the running mod draws itself (script/drawn-marks.lua), at the vehicle's real position and turn: car tyre marks
-- and the tank's tracks. The game draws a decorative shifted inside its tile, which breaks a straight track into
-- steps; their decoratives are invisible and only tell Sweepbot where to scrub.
dirt_names.DRAWN = { tyre = true, tank = true }

-- The sprite a drawn mark is drawn from, e.g. "dirty-floors-drawn-tank-4-2": one per shade and variation.
function dirt_names.drawn_sprite(kind, shade, variation)
  return "dirty-floors-drawn-" .. kind .. "-" .. shade .. "-" .. variation
end

-- Shades of a footprint, 1 the faintest: the fade of a dirty walker's trail.
dirt_names.SHADES = 4

-- Heavy footprints come from a walker's weight, not from dirty feet: they land at the full shade and never fade,
-- so a heavy mark has only that one shade.
dirt_names.HEAVY = { smallheavyfoot = true, heavyfoot = true, bigheavyfoot = true, demolisher = true }

-- The faintest shade a kind of mark has: 1, or SHADES for a heavy mark.
function dirt_names.faintest(kind)
  return dirt_names.HEAVY[kind] and dirt_names.SHADES or 1
end

-- A shade fitted to the shades a kind of mark has.
function dirt_names.fit_shade(kind, shade)
  return math.max(dirt_names.faintest(kind), math.min(shade, dirt_names.SHADES))
end

-- The feet a kind of mark alternates between, in the order a trail starts with: each print is one foot's, the next
-- print the other's. Only the engineer's prints have feet, a left and a right boot; a mark not listed here has one
-- print for every step.
dirt_names.FEET = { player = { "left", "right" } }

-- Footprint colours. Each planet's dirt has its own; a planet not listed here gets DEFAULT_COLOUR.
dirt_names.COLOURS = { "brown", "ash", "snow", "fulgora" }
dirt_names.DEFAULT_COLOUR = "brown"
local PLANET_COLOURS = {
  nauvis = "brown",
  gleba = "brown",
  vulcanus = "ash",
  aquilo = "snow",
  fulgora = "fulgora",
}
-- A planet colour with no decoratives would fail when placed, in the middle of a game: stop at load instead.
for planet, colour in pairs(PLANET_COLOURS) do
  local known = false
  for _, c in ipairs(dirt_names.COLOURS) do known = known or c == colour end
  assert(known, "planet " .. planet .. " has colour " .. colour .. ", which is not in COLOURS")
end

-- The footprint colour of dirt picked up on a planet, by the planet's name; nil (no planet) gives the default.
function dirt_names.colour_of_planet(planet_name)
  return PLANET_COLOURS[planet_name] or dirt_names.DEFAULT_COLOUR
end

-- The decorative for one footprint, e.g. "dirty-floors-footprint-tyre-brown-4-north", or with a foot (a mark in FEET)
-- "dirty-floors-footprint-player-left-brown-4-north". `kind` is one of MARKS.
function dirt_names.name(kind, colour, shade, direction, foot)
  if foot then kind = kind .. "-" .. foot end
  return "dirty-floors-footprint-" .. kind .. "-" .. colour .. "-" .. shade .. "-" .. direction
end

-- Every footprint of one mark kind, in all colours and, for a mark with feet, both feet: name -> its shade.
function dirt_names.shades(kind)
  local shades = {}
  for _, foot in ipairs(dirt_names.FEET[kind] or { false }) do
    for _, colour in ipairs(dirt_names.COLOURS) do
      for shade = dirt_names.faintest(kind), dirt_names.SHADES do
        for _, direction in ipairs(dirt_names.DIRECTIONS) do
          shades[dirt_names.name(kind, colour, shade, direction, foot or nil)] = shade
        end
      end
    end
  end
  return shades
end

-- Every footprint of every mark kind: name -> its shade.
function dirt_names.all_shades()
  local all = {}
  for _, kind in ipairs(dirt_names.MARKS) do
    for name, shade in pairs(dirt_names.shades(kind)) do all[name] = shade end
  end
  return all
end

-- The tints heavy pollution leaves on paved floor, named after the pollutant that makes them
-- (AirbornePollutantPrototype names): plain pollution's brown to black, and Gleba's spores' green. Another
-- pollutant leaves no tint.
dirt_names.TINTS = { "pollution", "spores" }
-- Shades of a tint, 1 the faintest. Sweepbot scrubs every one, so even the faintest is plainly visible.
dirt_names.TINT_SHADES = 3

local TINT_OF_POLLUTANT = {}
for _, kind in ipairs(dirt_names.TINTS) do TINT_OF_POLLUTANT[kind] = kind end

-- The tint a pollutant leaves, by the pollutant's name, or nil when it leaves none.
function dirt_names.tint_of_pollutant(pollutant_name)
  return TINT_OF_POLLUTANT[pollutant_name]
end

-- The decorative for one shade of a tint, e.g. "dirty-floors-tint-pollution-3".
function dirt_names.tint_name(kind, shade)
  return "dirty-floors-tint-" .. kind .. "-" .. shade
end

-- Every tint decorative: name -> its shade.
function dirt_names.tint_levels()
  local all = {}
  for _, kind in ipairs(dirt_names.TINTS) do
    for shade = 1, dirt_names.TINT_SHADES do all[dirt_names.tint_name(kind, shade)] = shade end
  end
  return all
end

return dirt_names
