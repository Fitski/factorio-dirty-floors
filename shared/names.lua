-- Names both stages share: the load stage writes under them, the running mod reads them back.
return {
  -- The mod-data prototype that carries the paved floor list from the load stage to the running mod.
  paved_floors_mod_data = "dirty-floors-paved-floors",

  -- The script trigger effect a drawn mark's decorative plays when Sweepbot scrubs it (script/drawn-marks.lua).
  scrubbed_effect = "dirty-floors-scrubbed",

  -- Mod settings (settings.lua), read by the running mod through `settings.global`.
  setting_player_footprints = "dirty-floors-player-footprints",
  setting_vehicle_marks = "dirty-floors-vehicle-marks",
  setting_enemy_prints = "dirty-floors-enemy-prints",
  setting_footprint_distance = "dirty-floors-footprint-distance",
  setting_tint_speed = "dirty-floors-tint-speed",
  setting_regrowth_speed = "dirty-floors-regrowth-speed",
}
