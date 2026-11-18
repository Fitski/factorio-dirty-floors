-- The naming rule for this mod's dirt decoratives, shared by both stages: the load
-- stage makes one prototype per name, the running mod places them by name.

local dirt_names = {}

-- Footprints point the way the walker went, in eight directions. Clockwise from north, the order of
-- `defines.direction`.
dirt_names.DIRECTIONS = { "north", "northeast", "east", "southeast", "south", "southwest", "west", "northwest" }

-- Fade shades of a footprint: 1 is the faintest, SHADES the darkest.
dirt_names.SHADES = 4

-- The decorative for one footprint, e.g. "dirty-floors-footprint-player-brown-4-north".
function dirt_names.name(kind, colour, shade, direction)
  return "dirty-floors-footprint-" .. kind .. "-" .. colour .. "-" .. shade .. "-" .. direction
end

-- Every footprint name of one walker kind and colour: all shades in all directions.
function dirt_names.all(kind, colour)
  local list = {}
  for shade = 1, dirt_names.SHADES do
    for _, direction in ipairs(dirt_names.DIRECTIONS) do
      list[#list + 1] = dirt_names.name(kind, colour, shade, direction)
    end
  end
  return list
end

return dirt_names
