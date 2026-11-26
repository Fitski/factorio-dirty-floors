-- The colour of each planet's dirt (dirt_names.COLOURS), shared by both stages: the load stage tints the
-- decoratives with it, the running mod the marks it draws itself (script/drawn-marks.lua). Snow is a blue-grey
-- slush, dark enough to show on Aquilo's white frozen floor; Fulgora's is the rusty mauve of its sand.
local dirt_colours = {}

dirt_colours.TINTS = {
  brown = { r = 0.45, g = 0.3, b = 0.15 },
  ash = { r = 0.12, g = 0.11, b = 0.1 },
  snow = { r = 0.38, g = 0.46, b = 0.58 },
  fulgora = { r = 0.4, g = 0.22, b = 0.36 },
}

-- How much of its planet's colour every print keeps at every shade; the rest goes to black, so the prints stand out
-- on a grey floor.
dirt_colours.KEPT = 0.75

return dirt_colours
