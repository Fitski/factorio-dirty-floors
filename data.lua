-- Runs in the load's first round. The dirt decoratives go here, not in final fixes, so Sweepbot's own
-- final fixes see them and give them a scrub effect.

local footprints = require("prototypes.footprints")

data:extend(footprints.prototypes("player", "brown"))
