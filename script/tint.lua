-- The pollution tint: heavy pollution darkens paved floor over time, chunk by chunk.
--
-- Pollution is stored per chunk of 32 x 32 tiles (LuaSurface.get_pollution), so the tint builds per chunk. The
-- surface's pollutant picks the tint (plain pollution brown to black, Gleba's spores green, any other none). A
-- chunk heavier than the map's full-red mark (`expected_max_per_chunk` in the map's pollution settings) tints;
-- the heavier it is, the faster the tint builds and the darker its darkest shade, which it reaches at DARKEST
-- times that mark. A tile holds one tint decorative, one shade darker at each darkening, so one Sweepbot scrub
-- clears it, and the tint builds again while the pollution stays.
--
-- The mod keeps a list of the chunks that hold paved floor and visits them in turn (script/followed.lua): about
-- every LOOK_EVERY ticks while the list is short, at most LOOKS_PER_TICK in one tick. A visit reads the chunk's
-- pollution and owes darkenings for the time since its last visit; each is a random tile of the chunk, written
-- on the work budget and placed later, after a fresh look at the tile. All chunks share an allowance of PER_TICK
-- darkenings per tick, so a map with very many heavy chunks tints slower instead of costing more per tick.
--
-- The list is made once when the mod is added to a save or the mod list changes: every generated chunk is counted
-- in turn, COUNT_PER_TICK per tick. A paved floor built later adds its chunk. A chunk whose floor was mined stays on
-- the list: its darkenings land on no floor and go back to the allowance.
--
-- storage.tint = { chunks = a followed list of { key, surface, x, y, owed, last }, allowance = darkenings saved
-- up, to_count = { { surface_index, cx, cy }, ... } or nil, counted = how many of to_count are done }.

local names = require("shared.names")
local mod_settings = require("script.mod-settings")
local dirt_names = require("shared.dirt-names")
local paved_floors = require("script.paved-floors")
local footprints = require("script.footprints")
local followed = require("script.followed")
local budget = require("script.budget")
local regrowth = require("script.regrowth")

local tint = {}

local CHUNK = 32
local SHADES = dirt_names.TINT_SHADES

-- The pollution range, in times the map's `expected_max_per_chunk` (150 by default): heavier than START tints,
-- and the darkest shade comes at DARKEST.
tint.START = 1
tint.DARKEST = 10
-- At the darkest pollution and speed 100%, a fully paved chunk gets CHUNK x CHUNK x SHADES darkenings in this many
-- ticks: about two hours to its darkest.
tint.FULL_TICKS = 2 * 60 * 60 * 60
-- Ticks between two visits to one chunk while the list is short (20 seconds). The first game calls in a tick cost
-- the most, so a visit and its batch of darkenings cost about the same for one darkening as for twenty: rare visits
-- with the darkenings owed since the last cost less. The most visits in one tick.
tint.LOOK_EVERY = 1200
tint.LOOKS_PER_TICK = 2
-- Darkenings the whole map gains per tick, and the most it saves up: enough for what a chunk owes between two visits.
-- A visit's darkenings wait on the work budget, which does at most budget.PER_TICK jobs a tick, so a big visit is
-- spread over a few ticks and the prints written after it wait that long.
tint.PER_TICK = 4
tint.SAVED_MAX = 128
-- The most darkenings one chunk owes; more are dropped.
tint.MAX_OWED = 128
-- Chunks counted per tick while the list is made.
tint.COUNT_PER_TICK = 4

local JOB = "tint"
local RATE = CHUNK * CHUNK * SHADES / tint.FULL_TICKS -- darkenings per tick at the darkest pollution, speed 100%
local TINT_LEVELS = dirt_names.tint_levels() -- every tint name -> its shade

-- Every generated chunk of every surface, to be counted in turn.
local function count_all(s)
  local list = {}
  for _, surface in pairs(game.surfaces) do
    for chunk in surface.get_chunks() do
      if surface.is_chunk_generated(chunk) then list[#list + 1] = { surface.index, chunk.x, chunk.y } end
    end
  end
  s.to_count = list
  s.counted = 0
end

-- The tint's state; made when missing (a new save, the mod added to one, or a save that had this mod before the
-- tint), with every chunk queued to be counted.
local function state()
  local s = storage.tint
  if s then return s end
  s = { chunks = followed.new(), allowance = 0, counted = 0 }
  storage.tint = s
  count_all(s)
  return s
end

-- Creates the tint's state in `storage`. Called on a new save and when the mod is added to an old one.
function tint.init()
  state()
end

-- Counts every chunk again (on_configuration_changed: the paved floor list may have changed). Chunks already on
-- the list stay. A count queued in this same load and not yet begun (the mod just added: on_init runs first) is
-- not queued twice.
function tint.recount()
  local s = state()
  if s.to_count and s.counted == 0 then return end
  count_all(s)
end

local function chunk_key(surface_index, cx, cy)
  return surface_index .. "," .. cx .. "," .. cy
end

local function tile_key(surface_index, x, y)
  return surface_index .. ":" .. x .. "," .. y
end

-- A chunk joins the list at `tick`: its first visit owes the darkenings since then.
local function add_chunk(s, surface, cx, cy, tick)
  local key = chunk_key(surface.index, cx, cy)
  if followed.has(s.chunks, key) then return end
  followed.add(s.chunks, { key = key, surface = surface, x = cx, y = cy, owed = 0, last = tick })
end

-- Counts up to COUNT_PER_TICK of the chunks still to count; one that holds paved floor joins the list.
local function count_some(s, tick)
  local list = s.to_count
  for _ = 1, tint.COUNT_PER_TICK do
    local c = list[s.counted + 1]
    if not c then
      s.to_count = nil
      return
    end
    s.counted = s.counted + 1
    local surface = game.surfaces[c[1]]
    if surface and surface.valid then
      local left, top = c[2] * CHUNK, c[3] * CHUNK
      -- Counted here, not through paved_areas, so the count leaves no answer in storage for every chunk of the map.
      local paved = surface.count_tiles_filtered({
        area = { { left, top }, { left + CHUNK, top + CHUNK } },
        name = paved_floors.names(),
        limit = 1,
      }) > 0
      if paved then add_chunk(s, surface, c[2], c[3], tick) end
    end
  end
end

-- The darkest shade a chunk with this much pollution reaches: 1 just past `start`, SHADES from `darkest` on.
local function darkest_shade(amount, start, darkest)
  return math.max(1, math.min(SHADES, math.ceil(SHADES * (amount - start) / (darkest - start))))
end

-- One visit to a chunk: the darkenings it owes since its last visit go on the work budget, each on a random tile
-- of the chunk, as far as the allowance reaches, and regrowth's tries ride along (script/regrowth.lua). Returns
-- false when the chunk's surface is gone.
local function visit(entry, tick, s, speed, start, darkest)
  local surface = entry.surface
  if not surface.valid then return false end
  local elapsed = entry.last and tick - entry.last or 0
  entry.last = tick
  local pollutant = surface.pollutant_type
  local kind = pollutant and dirt_names.tint_of_pollutant(pollutant.name)
  local left, top = entry.x * CHUNK, entry.y * CHUNK
  -- The pollution is read once and handed to regrowth, which reads it itself when the tint has not.
  local read = kind and speed > 0 and surface.get_pollution({ x = left + CHUNK / 2, y = top + CHUNK / 2 }) or nil
  regrowth.visit(entry, elapsed, tick, read)
  local amount = read or 0
  if amount <= start then
    entry.owed = 0
    return true
  end
  -- The heavier, the faster, up to the darkest pollution.
  local owed = entry.owed + speed / 100 * RATE * math.min(amount / darkest, 1) * elapsed
  local count = math.min(math.floor(owed), math.floor(s.allowance))
  s.allowance = s.allowance - count
  entry.owed = math.min(owed - count, tint.MAX_OWED)
  local shade = darkest_shade(amount, start, darkest)
  for _ = 1, count do
    budget.add({
      kind = JOB,
      surface = surface,
      x = left + math.random(0, CHUNK - 1),
      y = top + math.random(0, CHUNK - 1),
      tint = kind,
      shade = shade,
    })
  end
  return true
end

-- A chunk left the list: regrowth forgets it too.
local function gone(entry)
  regrowth.forget_chunk(entry.key)
end

-- Takes out every chunk for which `leaves(entry)` is true.
local function remove_chunks(s, leaves)
  followed.remove_if(s.chunks, function(entry)
    if not leaves(entry) then return false end
    gone(entry)
    return true
  end)
end

-- One tick of the tint (from on_tick): the allowance grows, a few chunks are counted while the list is made, and
-- a share of the list is visited.
function tint.look(tick)
  local s = state()
  s.allowance = math.min(s.allowance + tint.PER_TICK, tint.SAVED_MAX)
  if s.to_count then count_some(s, tick) end
  if #s.chunks.list == 0 then return end
  local speed = mod_settings.get(names.setting_tint_speed)
  local mark = mod_settings.pollution_mark(tick)
  followed.look(s.chunks, tint.LOOK_EVERY, tint.LOOKS_PER_TICK, visit, gone, tick, s, speed, mark * tint.START,
    mark * tint.DARKEST)
end

-- The tint on tile (x, y): its decorative's name and shade, or nil and 0. A second tint on the tile (none is ever
-- placed) is removed. The tile is searched without a name filter and the names looked up here: a filter costs
-- more than the few decoratives a tile holds.
local function tint_on(surface, x, y)
  local name, shade = nil, 0
  for _, found in ipairs(surface.find_decoratives_filtered({ position = { x = x, y = y } })) do
    local found_name = found.decorative.name
    local found_shade = TINT_LEVELS[found_name]
    if not found_shade then
      -- A print or the map's own decorative: not a tint.
    elseif found_shade > shade then
      if name then surface.destroy_decoratives({ position = { x = x, y = y }, name = name }) end
      name, shade = found_name, found_shade
    elseif found_name ~= name then
      surface.destroy_decoratives({ position = { x = x, y = y }, name = found_name })
    end
  end
  return name, shade
end

-- Darkens a batch of tiles (the work budget's handler), one create_decoratives call per surface. A tile that
-- cannot hold dirt (gone surface, mined floor, a building on it) or is at its chunk's darkest shade is left, and
-- its darkening goes back to the allowance, so the open floor tints at the speed set. A darkening swaps the
-- tile's tint for the next shade; a tile darkened twice in one batch goes two shades.
function tint.place(jobs)
  local unused = 0
  local by_surface = {} -- surface index -> { surface = LuaSurface, tiles = { tile entry, ... } }
  local placing = {} -- "surface,x,y" -> tile entry: the tint this batch puts on the tile
  for _, job in ipairs(jobs) do
    local surface, x, y = job.surface, job.x, job.y
    -- A darkening written down by an older version, still waiting in a save, may name a tint or shade that is
    -- gone: a shade above the darkest there is stops at the darkest, and a tint that is gone, or a darkening with no
    -- shade, is not placed.
    local known = type(job.shade) == "number" and TINT_LEVELS[dirt_names.tint_name(tostring(job.tint), 1)]
    if known then job.shade = math.min(job.shade, SHADES) end
    if known and footprints.can_land(surface, x, y) then
      local key = tile_key(surface.index, x, y)
      local entry = placing[key]
      if entry then
        if entry.shade < job.shade then
          entry.shade = entry.shade + 1
          entry.kind = job.tint
        else
          unused = unused + 1
        end
      else
        local name, shade = tint_on(surface, x, y)
        if shade < job.shade then
          if name then surface.destroy_decoratives({ position = { x = x, y = y }, name = name }) end
          entry = { x = x, y = y, shade = shade + 1, kind = job.tint }
          placing[key] = entry
          local group = by_surface[surface.index]
          if not group then
            group = { surface = surface, tiles = {} }
            by_surface[surface.index] = group
          end
          group.tiles[#group.tiles + 1] = entry
        else
          unused = unused + 1
        end
      end
    else
      unused = unused + 1
    end
  end
  local s = state()
  s.allowance = math.min(s.allowance + unused, tint.SAVED_MAX)
  for _, group in pairs(by_surface) do
    local decoratives = {}
    for i, entry in ipairs(group.tiles) do
      decoratives[i] = { name = dirt_names.tint_name(entry.kind, entry.shade), position = { x = entry.x, y = entry.y }, amount = 1 }
    end
    group.surface.create_decoratives({ check_collision = false, decoratives = decoratives })
  end
end

-- Tiles were placed (the tile build events: one new tile, event.tile, for all positions; or set by a script, each
-- Tile naming its own): a paved floor adds its chunk to the list.
function tint.tiles_placed(event)
  local surface = game.surfaces[event.surface_index]
  if not (surface and surface.valid) then return end
  local s = state()
  local built = event.tile and event.tile.name
  for _, tile in ipairs(event.tiles) do
    if paved_floors.is_paved(built or tile.name) then
      add_chunk(s, surface, math.floor(tile.position.x / CHUNK), math.floor(tile.position.y / CHUNK), event.tick)
    end
  end
end

-- A surface was deleted or cleared (on_surface_deleted, on_surface_cleared): its chunks leave the list. Surface
-- indexes are reused after a surface is deleted (LuaSurface.index).
function tint.surface_gone(event)
  local s = state()
  remove_chunks(s, function(entry)
    return not entry.surface.valid or entry.surface.index == event.surface_index
  end)
  regrowth.surface_gone(event.surface_index)
end

-- Chunks were deleted (on_chunk_deleted): they leave the list; a floor built there later adds them again.
function tint.chunks_deleted(event)
  local s = state()
  local gone_keys = {}
  for _, position in ipairs(event.positions) do gone_keys[chunk_key(event.surface_index, position.x, position.y)] = true end
  remove_chunks(s, function(entry) return gone_keys[entry.key] end)
end

budget.handle(JOB, tint.place)

return tint
