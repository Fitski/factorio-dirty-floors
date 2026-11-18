-- The running mod: wires the game's events to the modules in script/. No rules live here.

local paved = require("script.paved-floors")
local feet = require("script.dirty-feet")
local footprints = require("script.footprints")
local budget = require("script.budget")
local vehicles = require("script.vehicles")
local walkers = require("script.walkers")
local cost = require("script.cost-check")

-- Startup: read the paved floor list the load stage wrote.
paved.load()

-- A new save, or the mod added to an old one: make room in `storage`.
local function init()
  feet.init()
  budget.init()
  vehicles.init()
end
script.on_init(init)
script.on_configuration_changed(init)

-- Every handler runs through cost.measure, so the cost check times all the mod's work.
script.on_event(defines.events.on_player_changed_position, function(event)
  cost.measure(footprints.player_moved, game.get_player(event.player_index))
end)

script.on_event(defines.events.on_player_removed, function(event)
  cost.measure(function() feet.forget("player", event.player_index) end)
end)

-- A vehicle joins the list when it is built: by a player, a robot, a space platform or a script, or cloned.
-- The filters let only vehicles that may leave marks through.
local vehicle_filters = {}
for _, type in ipairs(walkers.VEHICLE_TYPES) do
  vehicle_filters[#vehicle_filters + 1] = { filter = "type", type = type }
end
for _, id in ipairs({
  defines.events.on_built_entity,
  defines.events.on_robot_built_entity,
  defines.events.on_space_platform_built_entity,
  defines.events.script_raised_built,
  defines.events.script_raised_revive,
}) do
  script.on_event(id, function(event) cost.measure(vehicles.add, event.entity) end, vehicle_filters)
end
script.on_event(defines.events.on_entity_cloned, function(event)
  cost.measure(vehicles.add, event.destination)
end, vehicle_filters)

-- A mined floor takes its prints with it, and so does a tile placed over it that is not a paved floor.
for _, id in ipairs({ defines.events.on_player_mined_tile, defines.events.on_robot_mined_tile }) do
  script.on_event(id, function(event) cost.measure(footprints.floor_mined, event) end)
end
for _, id in ipairs({
  defines.events.on_player_built_tile,
  defines.events.on_robot_built_tile,
  defines.events.on_space_platform_built_tile,
  defines.events.script_raised_set_tiles,
}) do
  script.on_event(id, function(event) cost.measure(footprints.tiles_placed, event) end)
end

-- Each tick: look at one group of vehicles, then place the waiting prints, theirs included.
local function tick_work(tick)
  vehicles.look(tick)
  budget.run()
end
script.on_event(defines.events.on_tick, function(event)
  cost.measure(tick_work, event.tick)
  cost.tick()
end)

commands.add_command(cost.COMMAND, { "dirty-floors.cost-help" }, cost.command)
