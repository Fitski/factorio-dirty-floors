-- The layout of each mark's sprite sheet, graphics/footprints/<mark>.png, written together with the sheet.
-- A sheet has one row per shade, faintest first. A row holds the 8 directions, clockwise from north, each as
-- `variations` cells side by side: the pictures the game picks from for one print. A cell is `width` x `height`
-- pixels, 64 pixels to a tile. A mark with feet (dirt_names.FEET) has a block of shade rows per foot, the first
-- foot's on top. A mark not listed here has no sheet yet.
return {
  biter = { width = 38, height = 38, variations = 4 },
  demolisher = { width = 126, height = 126, variations = 4 },
  heavyfoot = { width = 124, height = 124, variations = 4 },
  pentapod = { width = 32, height = 32, variations = 4 },
  player = { width = 44, height = 44, variations = 4 },
  spider = { width = 38, height = 38, variations = 4 },
  tank = { width = 156, height = 156, variations = 3 },
  tyre = { width = 168, height = 168, variations = 3 },
}
