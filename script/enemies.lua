-- Enemies on the ground leave prints: biters and spitters (script/walkers.lua says which).
--
-- The game raises no event when a unit moves, and a map may hold thousands of biters that never come near a
-- floor, so searching the map for them would cost too much. The mod follows only the enemies that set out:
-- an attack or an expansion party is a unit group, and the game raises on_unit_added_to_group for each unit
-- that joins one. That unit joins the mod's list. It leaves the list when it dies, or when it has stood on one
-- tile for IDLE_TICKS outside any group with nothing to attack (its attack is over).
--
-- The list is looked at on a rhythm, like the vehicles: each tick looks at a share of it, so each enemy is
-- looked at every LOOK_EVERY ticks, and never more than LOOKS_PER_TICK in one tick: a large attack makes the
-- looks rarer, not the ticks heavier. A look rounds the position down to its tile; a new tile is a step, and
-- the tiles on the straight line from the last tile are filled in. Far from any paved floor those steps cost
-- no tile reads (footprints.enemy_moved).
--
-- storage.enemies = { list = { entry, ... }, at = { [unit_number] = index in list }, next = index of the next
-- look, credit = looks owed, in LOOK_EVERY-ths }, entry = { entity, unit_number, mark, surface_index, x, y,
-- moved = tick of its last step or of joining }.

local names = require("shared.names")
local walkers = require("script.walkers")
local feet = require("script.dirty-feet")
local footprints = require("script.footprints")

local enemies = {}

-- Ticks between two looks at one enemy while the list is short. A biter walks 0.15 to 0.3 tiles per tick
-- (`movement_speed` in data/base/prototypes/entity/enemies.lua), so 2 to 3 tiles between looks.
enemies.LOOK_EVERY = 10
-- The most looks in one tick. Up to LOOK_EVERY x LOOKS_PER_TICK enemies are looked at every LOOK_EVERY ticks;
-- a longer list is looked at less often.
enemies.LOOKS_PER_TICK = 20
-- An enemy outside any group that stands still this long leaves the list: one minute.
enemies.IDLE_TICKS = 3600
-- The most tiles filled in between two looks. A list so long that the looks come rarely gives longer jumps:
-- only the last MAX_FILL tiles of the line are walked, so a look costs the same and the enemy still leaves its
-- prints where it arrives. A teleport by another mod's script is walked the same way.
enemies.MAX_FILL = 32

-- The list; made when missing (a save that had this mod before enemies gets no on_configuration_changed when
-- the version stays).
local function state()
  local s = storage.enemies
  if not s then
    s = { list = {}, at = {}, next = 1, credit = 0 }
    storage.enemies = s
  end
  return s
end

-- Creates the list. Called on a new save and when the mod is added to an old one. Enemies already on their way
-- when the mod is added join with the next group they join.
function enemies.init()
  state()
end

-- A unit joined a unit group (on_unit_added_to_group). It joins the list when it leaves prints. With the
-- setting off nobody joins, so the setting off costs nothing.
function enemies.unit_added(event)
  enemies.add(event.unit, event.tick)
end

-- Puts one enemy on the list, at `tick`.
function enemies.add(entity, tick)
  if not (entity and entity.valid) then return end
  if not settings.global[names.setting_enemy_prints].value then return end
  local s = state()
  local unit_number = entity.unit_number
  if not unit_number or s.at[unit_number] then return end
  local mark = walkers.enemy_mark(entity)
  if not mark then return end
  local position = entity.position
  s.list[#s.list + 1] = {
    entity = entity,
    unit_number = unit_number,
    mark = mark,
    surface_index = entity.surface.index,
    x = math.floor(position.x),
    y = math.floor(position.y),
    moved = tick,
  }
  s.at[unit_number] = #s.list
end

-- Takes entry i out of the list (the last entry fills its place) and forgets its dirt.
local function remove(s, i)
  local list, at = s.list, s.at
  local entry, last = list[i], list[#list]
  list[i] = last
  at[last.unit_number] = i
  list[#list] = nil
  at[entry.unit_number] = nil
  feet.forget("enemy", entry.unit_number)
end

-- One look at one enemy. Returns false when it leaves the list.
local function look_at(entry, tick)
  local entity = entry.entity
  if not entity.valid then return false end
  local position = entity.position
  local x, y = math.floor(position.x), math.floor(position.y)
  if x == entry.x and y == entry.y then
    if tick - entry.moved < enemies.IDLE_TICKS then return true end
    -- Standing still a long time: waiting in a gathering group, or chewing on a wall (a distraction command),
    -- stays on the list; idle outside a group leaves.
    local commandable = entity.commandable
    if not (commandable and (commandable.parent_group or commandable.distraction_command)) then return false end
    entry.moved = tick
    return true
  end
  -- The surface is read only on a new tile: moved to another surface (by a script), the old tile means
  -- nothing there, and only the new one is written down.
  local surface = entity.surface
  if surface.index == entry.surface_index then
    local x0, y0 = entry.x, entry.y
    local count = math.max(math.abs(x - x0), math.abs(y - y0))
    if count > enemies.MAX_FILL then
      -- Start the line MAX_FILL tiles before the new tile, on the way it came.
      x0 = x - math.floor((x - x0) * enemies.MAX_FILL / count + 0.5)
      y0 = y - math.floor((y - y0) * enemies.MAX_FILL / count + 0.5)
    end
    footprints.enemy_moved(entry.unit_number, entry.mark, surface, x0, y0, x, y)
  end
  entry.surface_index, entry.x, entry.y, entry.moved = surface.index, x, y, tick
  return true
end

-- One tick's looks (on_tick). With the setting off, each enemy looked at leaves the list instead.
function enemies.look(tick)
  local s = state()
  local list = s.list
  if #list == 0 then return end
  local on = settings.global[names.setting_enemy_prints].value
  -- Each tick owes #list / LOOK_EVERY looks. Counted in whole numbers, so a short list is looked at exactly
  -- every LOOK_EVERY ticks; over the cap, the looks owed are dropped rather than carried.
  local credit = s.credit + #list
  local looks = math.floor(credit / enemies.LOOK_EVERY)
  if looks > enemies.LOOKS_PER_TICK then
    looks = enemies.LOOKS_PER_TICK
    credit = looks * enemies.LOOK_EVERY
  end
  s.credit = credit - looks * enemies.LOOK_EVERY
  local i = s.next
  for _ = 1, looks do
    if #list == 0 then break end
    if i > #list then i = 1 end
    if on and look_at(list[i], tick) then
      i = i + 1
    else
      remove(s, i) -- the last entry moved into place i: it is looked at next
    end
  end
  s.next = i
end

return enemies
