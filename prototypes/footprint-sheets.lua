-- The layout of each mark's sprite sheet, graphics/footprints/<mark>.png, written together with the sheet.
-- A sheet has one row per shade, faintest first. A row holds the 8 directions, clockwise from north, each as
-- `variations` cells side by side: the pictures the game picks from for one print. A cell is `width` x `height`
-- pixels, 64 pixels to a tile. A mark not listed here has no sheet yet.
return {
  player = { width = 40, height = 40, variations = 4 },
}
