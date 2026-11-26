-- The running mod: wires the game's events to the modules in script/. No rules live here.

local paved = require("script.paved-floors")
local feet = require("script.dirty-feet")
local footprints = require("script.footprints")
local budget = require("script.budget")
local vehicles = require("script.vehicles")
local enemies = require("script.enemies")
local demolishers = require("script.demolishers")
local paved_areas = require("script.paved-areas")
local tint = require("script.tint")
local regrowth = require("script.regrowth")
local walkers = require("script.walkers")
local cost = require("script.cost-check")
local mod_settings = require("script.mod-settings")
local drawn = require("script.drawn-marks")

-- Startup: read the paved floor list the load stage wrote.
paved.load()

-- A new save, or the mod added to an old one: make room in `storage`.
local function init()
  feet.init()
  budget.init()
  vehicles.init()
  enemies.init()
  demolishers.init()
  paved_areas.init()
  tint.init()
  regrowth.init()
end
script.on_init(init)
-- A mod added, removed or updated (this one included) may change the paved floor list, so chunks are counted
-- again, and what marks a vehicle or enemy leaves, so those are read again. Dirt still waiting from an older
-- version of this mod is fitted to the decoratives this one has when it is placed (footprints.place, tint.place).
-- No on_load: the mod keeps no metatables, registers every event unconditionally, and keeps no local copies of
-- `storage`.
-- The refreshes come before init(), so a list that is missing is searched for once; the dirt counters come
-- first, as a refresh forgets the dirt of what leaves its list.
script.on_configuration_changed(function()
  feet.init()
  vehicles.refresh()
  enemies.refresh()
  demolishers.refresh()
  init()
  paved_areas.reset()
  tint.recount()
  footprints.forget_planets()
end)

-- Every handler runs through cost.measure, so the cost check times all the mod's work.
script.on_event(defines.events.on_player_changed_position, function(event)
  cost.measure(footprints.player_moved, game.get_player(event.player_index))
end)

script.on_event(defines.events.on_runtime_mod_setting_changed, mod_settings.changed)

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

-- An enemy that joins a unit group (an attack or an expansion party) joins the list of enemies.
script.on_event(defines.events.on_unit_added_to_group, function(event)
  cost.measure(enemies.unit_added, event)
end)
-- A party's spider-units join no such event: they join the list when their group sets off.
script.on_event(defines.events.on_unit_group_finished_gathering, function(event)
  cost.measure(enemies.group_gathered, event)
end)

-- Every demolisher is followed from when it is created: by the map generator, a script or a clone.
script.on_event(defines.events.on_segmented_unit_created, function(event)
  cost.measure(demolishers.created, event)
end)

-- A mined floor takes its prints and tint with it, and so does a tile placed over it that is not a paved floor. A
-- paved floor placed marks its chunk as one that holds paved floor, and adds it to the chunks the tint visits.
for _, id in ipairs({ defines.events.on_player_mined_tile, defines.events.on_robot_mined_tile }) do
  script.on_event(id, function(event) cost.measure(footprints.floor_mined, event) end)
end
for _, id in ipairs({
  defines.events.on_player_built_tile,
  defines.events.on_robot_built_tile,
  defines.events.on_space_platform_built_tile,
  defines.events.script_raised_set_tiles,
}) do
  script.on_event(id, function(event)
    cost.measure(function()
      footprints.tiles_placed(event)
      paved_areas.tiles_placed(event)
      tint.tiles_placed(event)
    end)
  end)
end
for _, id in ipairs({ defines.events.on_surface_deleted, defines.events.on_surface_cleared }) do
  script.on_event(id, function(event)
    cost.measure(function()
      paved_areas.surface_gone(event)
      tint.surface_gone(event)
      footprints.forget_planets()
    end)
  end)
end
script.on_event(defines.events.on_chunk_deleted, function(event)
  cost.measure(function()
    paved_areas.chunks_deleted(event)
    tint.chunks_deleted(event)
  end)
end)

-- Sweepbot scrubbed a car's or tank's mark: its drawing goes too.
script.on_event(defines.events.on_script_trigger_effect, function(event)
  cost.measure(drawn.scrubbed, event)
end)

-- Each tick: look at one group of vehicles and a share of the enemies, demolishers and paved chunks, then place
-- the waiting prints, tint and plants, theirs included.
local function tick_work(tick)
  vehicles.look(tick)
  enemies.look(tick)
  demolishers.look()
  regrowth.tick()
  tint.look(tick)
  drawn.look()
  budget.run()
end
script.on_event(defines.events.on_tick, function(event)
  mod_settings.tick(event.tick)
  footprints.tick(event.tick)
  cost.measure(tick_work, event.tick)
  cost.tick()
end)

commands.add_command(cost.COMMAND, { "dirty-floors.cost-help" }, cost.command)
