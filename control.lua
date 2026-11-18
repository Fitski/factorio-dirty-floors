-- The running mod: wires the game's events to the modules in script/. No rules live here.

local paved = require("script.paved-floors")
local feet = require("script.dirty-feet")
local footprints = require("script.footprints")
local budget = require("script.budget")
local cost = require("script.cost-check")

-- Startup: read the paved floor list the load stage wrote.
paved.load()

-- A new save, or the mod added to an old one: make room in `storage`.
local function init()
  feet.init()
  budget.init()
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

script.on_event(defines.events.on_tick, function()
  cost.measure(budget.run)
  cost.tick()
end)

commands.add_command(cost.COMMAND, { "dirty-floors.cost-help" }, cost.command)
