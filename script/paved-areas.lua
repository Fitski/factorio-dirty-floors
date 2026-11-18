-- Which parts of the map may hold paved floor, so a walker far from any floor costs no tile reads.
--
-- The map is split into chunks of 32 x 32 tiles. The first time a walker's steps reach a chunk, the mod counts
-- the paved floor in it once (LuaSurface.count_tiles_filtered, stopping at the first tile found) and writes the
-- answer down. A paved floor built later marks its chunk (the tile build events). A mined floor leaves the
-- mark: a chunk marked by mistake costs only tile reads, while a chunk missed by mistake would lose prints. A
-- floor set by another mod's script that raises no event is not seen in a chunk already counted.
--
-- storage.paved_chunks[surface_index][chunk_x][chunk_y] = true or false. A deleted or cleared surface drops its
-- answers: surface indexes are reused after a surface is deleted (LuaSurface.index). A deleted chunk drops its
-- answer, as it may come back with other tiles. A change in the mod list drops them all, as the paved floor
-- list may have changed with it.

local paved_floors = require("script.paved-floors")

local areas = {}

local CHUNK = 32

-- Creates the table in `storage`. Called on a new save and when the mod is added to an old one.
function areas.init()
  storage.paved_chunks = storage.paved_chunks or {}
end

-- Drops every answer (on_configuration_changed): a mod added, removed or updated may add or take away paved
-- floors, so a chunk counted without floor may hold one now. Each chunk is counted again at its next step.
function areas.reset()
  storage.paved_chunks = {}
end

-- The answers for one surface; made when missing (a save that had this mod before them gets no
-- on_configuration_changed when the version stays).
local function chunks_of(surface_index)
  local all = storage.paved_chunks
  if not all then
    all = {}
    storage.paved_chunks = all
  end
  local chunks = all[surface_index]
  if not chunks then
    chunks = {}
    all[surface_index] = chunks
  end
  return chunks
end

-- One column of a surface's answers, made when missing.
local function column_of(chunks, cx)
  local column = chunks[cx]
  if not column then
    column = {}
    chunks[cx] = column
  end
  return column
end

-- Whether chunk (cx, cy) holds paved floor: counted the first time, read from storage after that.
local function holds(surface, chunks, cx, cy)
  local column = column_of(chunks, cx)
  local known = column[cy]
  if known == nil then
    local left, top = cx * CHUNK, cy * CHUNK
    known = surface.count_tiles_filtered({
      area = { { left, top }, { left + CHUNK, top + CHUNK } },
      name = paved_floors.names(),
      limit = 1,
    }) > 0
    column[cy] = known
  end
  return known
end

-- Whether any chunk under the box from tile (x0, y0) to tile (x1, y1) may hold paved floor. A straight line
-- between the two tiles stays inside that box.
function areas.may_hold(surface, x0, y0, x1, y1)
  local chunks = chunks_of(surface.index)
  local floor, min, max = math.floor, math.min, math.max
  for cx = floor(min(x0, x1) / CHUNK), floor(max(x0, x1) / CHUNK) do
    for cy = floor(min(y0, y1) / CHUNK), floor(max(y0, y1) / CHUNK) do
      if holds(surface, chunks, cx, cy) then return true end
    end
  end
  return false
end

-- Tiles were placed by a builder (one new tile, event.tile, for all positions) or by a script (each Tile names
-- its own): a paved floor marks its chunk. A surface with no answers yet is counted at its first step.
function areas.tiles_placed(event)
  local chunks = storage.paved_chunks and storage.paved_chunks[event.surface_index]
  if not chunks then return end
  local built = event.tile and event.tile.name
  for _, tile in ipairs(event.tiles) do
    if paved_floors.is_paved(built or tile.name) then
      local cx, cy = math.floor(tile.position.x / CHUNK), math.floor(tile.position.y / CHUNK)
      column_of(chunks, cx)[cy] = true
    end
  end
end

-- A surface was deleted or cleared (on_surface_deleted, on_surface_cleared): its answers no longer hold.
function areas.surface_gone(event)
  if storage.paved_chunks then storage.paved_chunks[event.surface_index] = nil end
end

-- Chunks were deleted (on_chunk_deleted): they may come back with other tiles, so their answers go.
function areas.chunks_deleted(event)
  local chunks = storage.paved_chunks and storage.paved_chunks[event.surface_index]
  if not chunks then return end
  for _, position in ipairs(event.positions) do
    local column = chunks[position.x]
    if column then column[position.y] = nil end
  end
end

return areas
