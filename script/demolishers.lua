-- Demolishers leave a dark track where their body crosses a paved floor.
--
-- A demolisher is a segmented unit: a head followed by segments that move along the path the head made
-- (LuaSegmentedUnit::get_body_nodes). It patrols its territory and joins no unit group, so the mod follows every
-- one: a demolisher joins the list when it is created (on_segmented_unit_created), and when the list is made a
-- search of every surface finds those already there (a save the mod is added to). It leaves the list when it is
-- no longer valid: dead or destroyed.
--
-- The list is looked at on a rhythm (script/followed.lua). A look at a sleeping demolisher (nobody near, so it
-- does not move) reads only its activity mode. Otherwise it reads the head's tile; a new tile moves the track
-- (footprints.body_moved), a band as wide as the body's widest part. With the setting off a look reads nothing
-- and forgets the tile, so the track starts where the demolisher is when the setting comes back on.
--
-- storage.demolishers is a followed list (script/followed.lua) of entries { unit = LuaSegmentedUnit,
-- unit_number, mark, width, x, y }; x and y are nil until the head has a position. A segmented unit has no way
-- to another surface (a clone is a new unit), so the entry keeps none.

local names = require("shared.names")
local mod_settings = require("script.mod-settings")
local walkers = require("script.walkers")
local footprints = require("script.footprints")
local followed = require("script.followed")

local demolishers = {}

-- Ticks between two looks at one demolisher while the list is short. The fastest, a big demolisher enraged,
-- moves 10 * 0.65 / 60 tiles per tick (`enraged_speed` in data/space-age/prototypes/entity/enemies.lua), so
-- about 2 tiles between looks.
demolishers.LOOK_EVERY = 20
-- The most looks in one tick; a longer list is looked at less often.
demolishers.LOOKS_PER_TICK = 5
-- The most band tiles stamped in one look. A look walks at most MAX_TILES / (2 x width) tiles of the head's path
-- (see footprints.clip), as a diagonal tile stamps up to 2 x width new tiles: 16 for the small demolisher, 8 for
-- the big one, a few times what it crawls between two looks while the list is short.
demolishers.MAX_TILES = 160

-- The head of each demolisher, by unit_number: a LuaSegment, kept in a local and fetched again after a load.
local heads = {}

-- The track's width in tiles: the widest collision box across the head and its segments, read once per
-- prototype name. A segment's box is wide across the body and short along it, so the larger side counts.
local widths = {}
local function box_side(box)
  return math.max(box.right_bottom.x - box.left_top.x, box.right_bottom.y - box.left_top.y)
end
local function width_of(prototype)
  local width = widths[prototype.name]
  if not width then
    local widest = box_side(prototype.collision_box)
    for _, spec in ipairs(prototype.segment_engine.segments) do
      widest = math.max(widest, box_side(spec.segment.collision_box))
    end
    width = math.max(1, math.floor(widest + 0.5))
    widths[prototype.name] = width
  end
  return width
end

local add

-- The list; made when missing, with a search of every surface for the demolishers already there (a new save, the
-- mod added to an old one, or a save that had this mod before demolishers).
local function state()
  local s = storage.demolishers
  if not s then
    s = followed.new()
    storage.demolishers = s
    for _, surface in pairs(game.surfaces) do
      for _, unit in ipairs(surface.get_segmented_units()) do add(s, unit) end
    end
  end
  return s
end

-- Puts one demolisher on the list, when it leaves a track.
add = function(s, unit)
  if not (unit and unit.valid) then return end
  local unit_number = unit.unit_number
  if followed.has(s, unit_number) then return end
  local mark = walkers.enemy_mark(unit)
  if not mark then return end
  followed.add(s, {
    unit = unit,
    unit_number = unit_number,
    mark = mark,
    width = width_of(unit.prototype),
  })
end

-- Creates the list. Called on a new save and when the mod is added to an old one.
function demolishers.init()
  state()
end

-- A segmented unit was created (on_segmented_unit_created): by the map generator, a script or a clone.
function demolishers.created(event)
  add(state(), event.segmented_unit)
end

-- The tile the head stands on, or nil when it has no position yet. The mod follows the first of the unit's
-- segments. The docs do not say whether that is the head or the first segment behind it; as the body follows the
-- head's path, either traces the same track.
local function head_tile(entry)
  local head = heads[entry.unit_number]
  if not (head and head.valid) then
    head = entry.unit.segments[1]
    heads[entry.unit_number] = head
  end
  local position = head and head.position
  if not position then return nil end
  return math.floor(position.x), math.floor(position.y)
end

-- One look at one demolisher. Returns false when it leaves the list.
local function look_at(entry, on, asleep)
  local unit = entry.unit
  if not unit.valid then return false end
  -- With the setting off nothing is read: the tile is forgotten, and the first look after the setting comes back
  -- on writes it down, as for a demolisher just found.
  if not on then
    entry.x, entry.y = nil, nil
    return true
  end
  if unit.activity_mode == asleep then return true end
  local x, y = head_tile(entry)
  if not x or (x == entry.x and y == entry.y) then return true end
  if entry.x then
    local fill = math.max(1, math.floor(demolishers.MAX_TILES / (2 * entry.width)))
    local x0, y0 = footprints.clip(entry.x, entry.y, x, y, fill)
    footprints.body_moved(entry.mark, unit.surface, x0, y0, x, y, entry.width)
  end
  entry.x, entry.y = x, y
  return true
end

local function gone(entry)
  heads[entry.unit_number] = nil
end

-- Reads every demolisher again (on_configuration_changed): a mod added, removed or updated may change its body or
-- whether it leaves a track. The list is made anew by a search, as for a save the mod is added to, so a demolisher
-- that leaves a track only now joins it too.
function demolishers.refresh()
  storage.demolishers = nil
  for unit_number in pairs(heads) do heads[unit_number] = nil end
  state()
end

-- One tick's looks (on_tick).
function demolishers.look()
  local s = state()
  if #s.list == 0 then return end
  local on = mod_settings.get(names.setting_enemy_prints)
  followed.look(s, demolishers.LOOK_EVERY, demolishers.LOOKS_PER_TICK, look_at, gone, on,
    defines.segmented_unit_activity_mode.asleep)
end

return demolishers
