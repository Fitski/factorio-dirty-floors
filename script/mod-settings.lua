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

-- The map's full-red pollution mark (`expected_max_per_chunk` in the map's pollution settings), as of the last read.
function mod_settings.pollution_mark(tick)
  local kept = storage.pollution_mark
  if kept and tick - kept.tick < mod_settings.READ_AGAIN and tick >= kept.tick then return kept.value end
  kept = { value = game.map_settings.pollution.expected_max_per_chunk, tick = tick }
  storage.pollution_mark = kept
  return kept.value
end

-- Every READ_AGAIN ticks (from on_tick) the kept settings are dropped.
function mod_settings.tick(tick)
  if tick % mod_settings.READ_AGAIN == 0 then values = {} end
end

return mod_settings
