-- Mod settings. Map-wide ("runtime-global"): one value for the whole save, changeable while playing.

local names = require("shared.names")

data:extend({
  {
    type = "bool-setting",
    name = names.setting_player_footprints,
    setting_type = "runtime-global",
    default_value = true,
    order = "a-a",
  },
  {
    type = "bool-setting",
    name = names.setting_vehicle_marks,
    setting_type = "runtime-global",
    default_value = true,
    order = "a-b",
  },
  {
    type = "bool-setting",
    name = names.setting_enemy_prints,
    setting_type = "runtime-global",
    default_value = true,
    order = "a-c",
  },
  {
    -- How many paved tiles a walker (a player, a vehicle or an enemy) with the dirtiest feet leaves footprints on. 32 by
    -- default, set in play tests; up to 64.
    type = "int-setting",
    name = names.setting_footprint_distance,
    setting_type = "runtime-global",
    default_value = 32,
    minimum_value = 1,
    maximum_value = 64,
    order = "b-a",
  },
  {
    -- How fast heavy pollution tints paved floor, in percent; 0 turns the tint off.
    type = "int-setting",
    name = names.setting_tint_speed,
    setting_type = "runtime-global",
    default_value = 100,
    minimum_value = 0,
    maximum_value = 1000,
    order = "b-b",
  },
  {
    -- How fast the natural ground's plants grow back on paved floors, in percent; 0 turns regrowth off.
    type = "int-setting",
    name = names.setting_regrowth_speed,
    setting_type = "runtime-global",
    default_value = 100,
    minimum_value = 0,
    maximum_value = 1000,
    order = "b-c",
  },
})
