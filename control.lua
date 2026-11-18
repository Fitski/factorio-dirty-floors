-- The running mod: wires the game's events to the modules in script/. No rules live here.

local paved = require("script.paved-floors")
local feet = require("script.dirty-feet")
local footprints = require("script.footprints")

-- Startup: read the paved floor list the load stage wrote.
paved.load()

-- A new save, or the mod added to an old one: make room in `storage`.
script.on_init(feet.init)
script.on_configuration_changed(feet.init)

script.on_event(defines.events.on_player_changed_position, function(event)
  footprints.player_moved(game.get_player(event.player_index))
end)

script.on_event(defines.events.on_player_removed, function(event)
  feet.forget("player", event.player_index)
end)
