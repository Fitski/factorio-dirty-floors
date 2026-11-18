-- Runs in the load's last round (final fixes), after every mod's data.lua and data-updates.lua, which is
-- where mods add their tiles. A floor another mod adds in its own final fixes, when that mod runs after
-- this one, is missed (doc-html/auxiliary/data-lifecycle.html: mod order is dependency depth, then name).

local names = require("shared.names")
local paved_floors = require("prototypes.paved-floors")

local floors = paved_floors.from_tiles(data.raw.tile)

-- The running mod cannot read tile groups, so the list travels to it in a mod-data prototype.
data:extend({
  {
    type = "mod-data",
    name = names.paved_floors_mod_data,
    data = { floors = floors },
  },
})

log("dirty-floors: " .. #floors .. " paved floors: " .. table.concat(floors, ", "))
