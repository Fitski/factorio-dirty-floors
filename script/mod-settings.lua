-- The mod's runtime settings and the map's pollution scale, read from the game rarely.
--
-- Reading `settings.global` or `game.map_settings` builds a table each time, which costs more script time than the
-- rest of a quiet tick together. So a setting is read once and kept until on_runtime_mod_setting_changed names it,
-- and every READ_AGAIN ticks all are dropped and read again (a change the event does not report).
--
-- The values kept are always the game's current ones, so a player who joins and reads them fresh gets the same
-- values as everyone else. The pollution scale is the exception, as no event reports its change: it is kept in
-- `storage`, which every player shares, and read again every READ_AGAIN ticks.

local mod_settings = {}

mod_settings.READ_AGAIN = 3600 -- one minute

local values = {} -- setting name -> value

-- The value of a runtime-global setting of this mod.
function mod_settings.get(name)
  local value = values[name]
  if value == nil then
    value = settings.global[name].value
    values[name] = value
  end
  return value
end

-- A setting changed (on_runtime_mod_setting_changed): it is read again when next asked for.
function mod_settings.changed(event)
  values[event.setting] = nil
end

-- The map's pollution settings the mod uses, as of the last read. A kept copy from a save made before the tree
-- damage was kept is read again.
local function pollution_settings(tick)
  local kept = storage.pollution_mark
  if kept and kept.trees_from and tick - kept.tick < mod_settings.READ_AGAIN and tick >= kept.tick then return kept end
  local pollution = game.map_settings.pollution
  kept = {
    value = pollution.expected_max_per_chunk,
    trees_from = pollution.min_pollution_to_damage_trees,
    trees_to = pollution.pollution_with_max_forest_damage,
    tick = tick,
  }
  storage.pollution_mark = kept
  return kept
end

-- The map's full-red pollution mark (`expected_max_per_chunk` in the map's pollution settings), as of the last read.
function mod_settings.pollution_mark(tick)
  return pollution_settings(tick).value
end

-- The pollution per chunk at which the pollutant starts to damage trees and at which the damage is greatest
-- (`min_pollution_to_damage_trees` and `pollution_with_max_forest_damage` in the map's pollution settings), as of
-- the last read.
function mod_settings.tree_damage(tick)
  local kept = pollution_settings(tick)
  return kept.trees_from, kept.trees_to
end

-- Every READ_AGAIN ticks (from on_tick) the kept settings are dropped.
function mod_settings.tick(tick)
  if tick % mod_settings.READ_AGAIN == 0 then values = {} end
end

return mod_settings
