-- The paved floor list, built at load time.
--
-- A paved floor is a tile the player builds: it can be mined, and it sits
-- in the game's `ground-artificial` layer group. A tile with no `minable` cannot be mined, and a tile
-- with no `layer_group` gets the game's default, `ground-natural` (TilePrototype, doc-html).

local paved_floors = {}

-- Takes the game's tile prototypes (`data.raw.tile`), returns the sorted names of the paved floors.
function paved_floors.from_tiles(tiles)
  local names = {}
  for name, tile in pairs(tiles) do
    if tile.minable and tile.layer_group == "ground-artificial" then
      names[#names + 1] = name
    end
  end
  table.sort(names)
  return names
end

return paved_floors
