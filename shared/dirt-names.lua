-- The naming rule for this mod's dirt decoratives, shared by both stages: the load
-- stage makes one prototype per name, the running mod places them by name.

local dirt_names = {}

-- Footprints point the way the walker went, in eight directions. Clockwise from north, the order of
-- `defines.direction`.
dirt_names.DIRECTIONS = { "north", "northeast", "east", "southeast", "south", "southwest", "west", "northwest" }

-- The kinds of marks, each with its own look: the player's footprints, car tyre marks, the tank's tracks,
-- spidertron leg marks, the prints of biters and spitters, of Gleba's pentapods, and the demolishers' track.
dirt_names.MARKS = { "player", "tyre", "tank", "spider", "biter", "pentapod", "demolisher" }

-- Darkness levels of a footprint, 1 the faintest. Levels 1 to SHADES are the fade of a dirty walker's
-- trail; the WORN levels above them come only from more passes over the same tile.
dirt_names.SHADES = 4
dirt_names.WORN = 4
dirt_names.LEVELS = dirt_names.SHADES + dirt_names.WORN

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

-- The decorative for one footprint, e.g. "dirty-floors-footprint-player-brown-4-north". `kind` is one of MARKS.
function dirt_names.name(kind, colour, level, direction)
  return "dirty-floors-footprint-" .. kind .. "-" .. colour .. "-" .. level .. "-" .. direction
end

-- Every footprint of one mark kind, in all colours: name -> its darkness level.
function dirt_names.levels(kind)
  local levels = {}
  for _, colour in ipairs(dirt_names.COLOURS) do
    for level = 1, dirt_names.LEVELS do
      for _, direction in ipairs(dirt_names.DIRECTIONS) do
        levels[dirt_names.name(kind, colour, level, direction)] = level
      end
    end
  end
  return levels
end

-- Every footprint of every mark kind: name -> its darkness level.
function dirt_names.all_levels()
  local all = {}
  for _, kind in ipairs(dirt_names.MARKS) do
    for name, level in pairs(dirt_names.levels(kind)) do all[name] = level end
  end
  return all
end

return dirt_names
