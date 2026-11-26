-- Runs in the load's first round. The dirt decoratives go here, not in final fixes, so Sweepbot's own
-- final fixes see them and give them a scrub effect.

local footprints = require("prototypes.footprints")
local tints = require("prototypes.tints")
local dirt_names = require("shared.dirt-names")

-- Every kind of mark (the player's footprints, the vehicles' marks and the enemies' prints) in every planet's
-- colour.
for _, kind in ipairs(dirt_names.MARKS) do
  for _, colour in ipairs(dirt_names.COLOURS) do
    data:extend(footprints.prototypes(kind, colour))
  end
end

-- The sprites of the marks the running mod draws itself.
for _, kind in ipairs(dirt_names.MARKS) do
  if dirt_names.DRAWN[kind] then data:extend(footprints.drawn_sprites(kind)) end
end

-- The pollution tints, one decorative per shade.
for _, kind in ipairs(dirt_names.TINTS) do
  data:extend(tints.prototypes(kind))
end
