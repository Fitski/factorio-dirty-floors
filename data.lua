-- Runs in the load's first round. The dirt decoratives go here, not in final fixes, so Sweepbot's own
-- final fixes see them and give them a scrub effect.

local footprints = require("prototypes.footprints")
local dirt_names = require("shared.dirt-names")

-- The player's footprints in every planet's colour.
for _, colour in ipairs(dirt_names.COLOURS) do
  data:extend(footprints.prototypes("player", colour))
end
