-- Regrowth: the natural ground's own plants grow back on paved floor, so Sweepbot always has something to sweep.
--
-- Regrowth rides the pollution tint's chunk visits (script/tint.lua): a visit to a chunk that holds paved floor owes
-- sprout tries for the time since its last visit. A try picks a tile of the chunk and a tile of ground up to REACH
-- tiles from it in one of the eight directions. When that ground is natural ground a walker can stand on (not a
-- paved floor, not water or lava) and holds a plant, the floor tile gets the same plant, as the game draws it. So
-- tiles near natural ground sprout first, and the kinds are those of the ground beside the floor. A plant is any of
-- the game's decoratives that draws over a floor: a decal is drawn among the tiles, under paving, and never comes back.
--
-- How full: each tile of a chunk has a fixed lot, its rank in a shuffled order of the chunk's tiles (the same shuffle
-- in every chunk, shifted per chunk). A tile may take a plant only while its lot lies under the share of the ground
-- beside that holds a plant (the density, counted from the tries' own reads of the ground), scaled by how near that
-- ground is: ground next to the tile lets it fill to the full density, ground REACH tiles away to a REACH-th of it.
-- So an unswept edge fills to about as thick as the ground beside and thins toward the middle. A small share of the
-- tries are middle tries: a floor tile whose lot lies under MIDDLE_SHARE of the density takes a plant the chunk, or
-- else its surface, has read lately, so the middle of a big floor gets a few plants. A tile holds one plant at most.
--
-- Pollution that damages trees slows regrowth from the map's `min_pollution_to_damage_trees` and stops it at
-- `pollution_with_max_forest_damage`; a pollutant that damages no trees (Gleba's spores) lets plants grow.
--
-- A try that needs game calls waits on the work budget (script/budget.lua). All chunks share an allowance of
-- PER_TICK such tries per tick, so a large base grows back slower instead of costing more per tick. A chunk paved
-- in full holds no natural ground: a visit that owes tries counts its paved tiles once, and an edge try whose
-- ground lies in such a chunk (its own or a neighbour on the list, as counted at its last visit) is dropped before
-- it costs the allowance, so the inside of a big floor leaves nearly all the allowance to the chunks at its edges;
-- only its few middle tries still cost it.
--
-- storage.regrowth = { allowance = tries saved up, chunks = { [chunk key] = record }, surfaces = { [surface index] =
-- record } }. A record holds `hits` (reads of natural ground that found a plant), `samples` (reads of natural
-- ground), `plants` (names of plants read lately, a ring of PLANTS_KEPT with its next slot in `next`), and for a
-- chunk `owed` (tries owed) and `solid` (paved in full at its last visit that owed tries).

local names = require("shared.names")
local mod_settings = require("script.mod-settings")
local dirt_names = require("shared.dirt-names")
local paved_floors = require("script.paved-floors")
local footprints = require("script.footprints")
local budget = require("script.budget")

local regrowth = {}

local CHUNK = 32
local TILES = CHUNK * CHUNK

-- How far a floor tile looks for natural ground, in tiles.
regrowth.REACH = 3
-- At speed 100% and no smog, an unswept edge is at its fullest after about this many ticks: two hours.
regrowth.FULL_TICKS = 2 * 60 * 60 * 60
-- Tries per chunk per tick at speed 100% and no smog. The last tile to fill on a straight edge is one next to the
-- ground whose lot lies just under the density d: a try reaches it when it picks that tile (1 in d x TILES), the
-- distance 1 (1 in REACH) and a direction toward the ground (3 in 8), and the ground holds a plant (d). At this rate
-- that tile gets one sprout in FULL_TICKS on average, whatever the density.
regrowth.TRIES_PER_TICK = 8 * TILES * regrowth.REACH / (3 * regrowth.FULL_TICKS)
-- The share of tries that are middle tries, and the share of the density a tile far from the ground fills to.
regrowth.MIDDLE_CHANCE = 1 / 32
regrowth.MIDDLE_SHARE = 0.1
-- Tries with game calls the whole map gains per tick, and the most it saves up: enough for what one chunk owes
-- between two visits at the fastest speed (about 230 tries in 20 seconds at 1000%). A visit's tries wait on the work
-- budget, which spreads a big visit over a few ticks.
regrowth.PER_TICK = 2
regrowth.SAVED_MAX = 256
-- The most tries one chunk owes; more are dropped.
regrowth.MAX_OWED = 256
-- A density is trusted from SAMPLES_MIN reads on; at SAMPLES_MAX reads, hits and reads are halved, so the density
-- follows a ground that changes.
regrowth.SAMPLES_MIN = 8
regrowth.SAMPLES_MAX = 64
-- Plant names a record keeps.
regrowth.PLANTS_KEPT = 8

local JOB = "regrowth"
local PRINT_SHADES = dirt_names.all_shades()
local TINT_LEVELS = dirt_names.tint_levels()
local DIRECTIONS = { { 0, -1 }, { 1, -1 }, { 1, 0 }, { 1, 1 }, { 0, 1 }, { -1, 1 }, { -1, 0 }, { -1, -1 } }

-- The shuffled order of a chunk's tiles: ORDER[rank + 1] is the tile at that rank, x * CHUNK + y within the chunk.
-- Made by a fixed generator (Park-Miller), so every game and every load has the same order.
local ORDER = {}
do
  for i = 1, TILES do ORDER[i] = i - 1 end
  local seed = 20261123
  for i = TILES, 2, -1 do
    seed = seed * 16807 % 2147483647
    local j = seed % i + 1
    ORDER[i], ORDER[j] = ORDER[j], ORDER[i]
  end
end

-- The key of chunk (cx, cy) on a surface: the tint's key for its chunk entries (script/tint.lua).
local function chunk_key(surface_index, cx, cy)
  return surface_index .. "," .. cx .. "," .. cy
end

-- The tile of chunk (cx, cy) whose lot is `rank`. The shift per chunk keeps neighbouring chunks from sharing one
-- pattern.
local function tile_at(cx, cy, rank)
  local cell = ORDER[rank + 1]
  local sx, sy = (cx * 7 + cy * 13) % CHUNK, (cx * 11 + cy * 5) % CHUNK
  return cx * CHUNK + (math.floor(cell / CHUNK) + sx) % CHUNK, cy * CHUNK + (cell % CHUNK + sy) % CHUNK
end

-- Whether a decorative is a plant: one of the game's (not this mod's dirt) that draws over a floor. Read once per
-- name; a name with no prototype (a mod removed) is none.
local plants = {}
local function is_plant(name)
  local known = plants[name]
  if known == nil then
    local prototype = prototypes.decorative[name]
    known = prototype ~= nil and not prototype.decal and not PRINT_SHADES[name] and not TINT_LEVELS[name]
    plants[name] = known
  end
  return known
end

local function state()
  local s = storage.regrowth
  if s then return s end
  s = { allowance = 0, chunks = {}, surfaces = {} }
  storage.regrowth = s
  return s
end

-- Creates regrowth's state in `storage`. Called on a new save and when the mod is added to an old one.
function regrowth.init()
  state()
end

local function new_record()
  return { hits = 0, samples = 0, plants = {}, next = 1, owed = 0 }
end

local function surface_record(s, surface_index)
  local record = s.surfaces[surface_index]
  if not record then
    record = new_record()
    s.surfaces[surface_index] = record
  end
  return record
end

-- The share of the ground a record has read that holds a plant, or nil while it has read too little. One hit and
-- one miss more are counted than were read, so a bare ground's density stays a little above 0 and its chunk keeps
-- reading the ground.
local function density(record)
  if record and record.samples >= regrowth.SAMPLES_MIN then return (record.hits + 1) / (record.samples + 2) end
end

-- A plant a record has read lately, or nil. A name whose decorative no longer exists (a mod removed) leaves the ring.
local function remembered(record)
  local list = record and record.plants
  while list and #list > 0 do
    local i = math.random(1, #list)
    if is_plant(list[i]) then return list[i] end
    table.remove(list, i)
    record.next = #list + 1
  end
end

-- A read of natural ground, with the plant it held or nil.
local function note(record, plant)
  record.samples = record.samples + 1
  if plant then
    record.hits = record.hits + 1
    record.plants[record.next] = plant
    record.next = record.next % regrowth.PLANTS_KEPT + 1
  end
  if record.samples >= regrowth.SAMPLES_MAX then
    record.hits, record.samples = record.hits / 2, record.samples / 2
  end
end

-- One tick (from on_tick): the allowance grows.
function regrowth.tick()
  local s = state()
  s.allowance = math.min(s.allowance + regrowth.PER_TICK, regrowth.SAVED_MAX)
end

-- How fast plants grow under this much pollution, 0 to 1: a pollutant that damages trees slows them from the
-- map's tree damage mark and stops them where the damage is greatest. `amount` is the chunk's pollution when the
-- caller has read it, or nil.
local function smog_factor(surface, center, amount, tick)
  local pollutant = surface.pollutant_type
  if not (pollutant and pollutant.damages_trees) then return 1 end
  local from, to = mod_settings.tree_damage(tick)
  amount = amount or surface.get_pollution(center)
  if amount >= to then return 0 end
  if amount <= from then return 1 end
  return (to - amount) / (to - from)
end

-- One visit to a chunk (from the tint's visit): the tries it owes since its last visit, each written on the work
-- budget while the allowance lasts. `entry` is the tint's chunk entry { key, surface, x, y }; `amount` the chunk's
-- pollution when the tint has read it, or nil.
function regrowth.visit(entry, elapsed, tick, amount)
  local speed = mod_settings.get(names.setting_regrowth_speed)
  if speed <= 0 then return end
  local surface = entry.surface
  -- A space platform has no natural ground: its foundation is walkable and not a paved floor, but the decoratives
  -- on it belong to the platform.
  if surface.platform then return end
  local s = state()
  local cx, cy = entry.x, entry.y
  local factor = smog_factor(surface, { x = cx * CHUNK + CHUNK / 2, y = cy * CHUNK + CHUNK / 2 }, amount, tick)
  local record = s.chunks[entry.key]
  if not record then
    record = new_record()
    s.chunks[entry.key] = record
  end
  local owed = math.min(record.owed + speed / 100 * regrowth.TRIES_PER_TICK * factor * elapsed, regrowth.MAX_OWED)
  local tries = math.floor(owed)
  record.owed = owed - tries
  if tries == 0 then return end
  -- The box stops a quarter tile inside the chunk's edges, so it holds the chunk's own tiles and no neighbour's.
  local left, top = cx * CHUNK, cy * CHUNK
  record.solid = surface.count_tiles_filtered({
    area = { { left + 0.25, top + 0.25 }, { left + CHUNK - 0.25, top + CHUNK - 0.25 } },
    name = paved_floors.names(),
  }) == TILES
  local ground = s.surfaces[surface.index]
  local random, floor = math.random, math.floor
  for done = 1, tries do
    if s.allowance < 1 then
      -- The allowance is spent: the tries left wait for the next visit.
      record.owed = math.min(record.owed + tries - done + 1, regrowth.MAX_OWED)
      return
    end
    if random() < regrowth.MIDDLE_CHANCE then
      -- A middle try: a plant read lately, on a tile far down the lots.
      local d = density(record) or density(ground)
      local n = d and math.floor(d * TILES) or 0
      if n > 0 then
        local rank = random(0, n - 1)
        local plant = rank < n * regrowth.MIDDLE_SHARE and (remembered(record) or remembered(ground))
        if plant then
          local x, y = tile_at(cx, cy, rank)
          budget.add({ kind = JOB, surface = surface, x = x, y = y, plant = plant })
          s.allowance = s.allowance - 1
        end
      end
    else
      -- An edge try: a tile whose lot lies under the density, scaled by how far the ground it reads lies. Before the
      -- chunk has read enough ground, every tile may try.
      local n = math.floor((density(record) or 1) * TILES)
      local rank = random(0, n - 1)
      local distance = random(1, regrowth.REACH)
      if rank < n * (regrowth.REACH - distance + 1) / regrowth.REACH then
        local x, y = tile_at(cx, cy, rank)
        local way = DIRECTIONS[random(1, 8)]
        local ground_x, ground_y = x + way[1] * distance, y + way[2] * distance
        local gx, gy = floor(ground_x / CHUNK), floor(ground_y / CHUNK)
        local home = (gx == cx and gy == cy) and record or s.chunks[chunk_key(surface.index, gx, gy)]
        if not (home and home.solid) then
          budget.add({
            kind = JOB, surface = surface, x = x, y = y, chunk = entry.key, ground_x = ground_x, ground_y = ground_y,
          })
          s.allowance = s.allowance - 1
        end
      end
    end
  end
end

-- The plants on tile (x, y): a list of names.
local function plants_on(surface, x, y)
  local found = {}
  for _, d in ipairs(surface.find_decoratives_filtered({ position = { x = x, y = y } })) do
    if is_plant(d.decorative.name) then found[#found + 1] = d.decorative.name end
  end
  return found
end

-- Reads the ground an edge try names: when it is natural ground, the read counts for the chunk's and the surface's
-- density, and a plant on it is returned.
local function read_ground(s, job)
  local surface = job.surface
  local record = job.chunk and s.chunks[job.chunk]
  if not paved_floors.is_natural_ground(surface.get_tile(job.ground_x, job.ground_y).name) then return nil end
  local found = plants_on(surface, job.ground_x, job.ground_y)
  local plant = #found > 0 and found[math.random(1, #found)] or nil
  if record then note(record, plant) end
  note(surface_record(s, surface.index), plant)
  return plant
end

-- Places a batch of tries (the work budget's handler), one create_decoratives call per surface. A plant lands on a
-- paved floor with no building on it and no plant yet; a try whose plant no longer exists (a mod removed) lands
-- nothing.
function regrowth.place(jobs)
  local s = state()
  local by_surface = {} -- surface index -> { surface = LuaSurface, decoratives = { ... } }
  local placing = {} -- "surface:x,y" -> true: a tile this batch puts a plant on
  for _, job in ipairs(jobs) do
    local surface = job.surface
    if surface.valid then
      local plant = job.plant or (job.ground_x and read_ground(s, job))
      local key = surface.index .. ":" .. job.x .. "," .. job.y
      if plant and is_plant(plant) and not placing[key] and footprints.can_land(surface, job.x, job.y)
        and #plants_on(surface, job.x, job.y) == 0 then
        placing[key] = true
        local group = by_surface[surface.index]
        if not group then
          group = { surface = surface, decoratives = {} }
          by_surface[surface.index] = group
        end
        group.decoratives[#group.decoratives + 1] = { name = plant, position = { x = job.x, y = job.y }, amount = 1 }
      end
    end
  end
  for _, group in pairs(by_surface) do
    group.surface.create_decoratives({ check_collision = false, decoratives = group.decoratives })
  end
end

-- A chunk left the tint's list: its record goes.
function regrowth.forget_chunk(key)
  local s = state()
  s.chunks[key] = nil
end

-- A surface was deleted or cleared: what it read goes. Surface indexes are reused after a surface is deleted.
function regrowth.surface_gone(surface_index)
  local s = state()
  s.surfaces[surface_index] = nil
end

budget.handle(JOB, regrowth.place)

return regrowth
