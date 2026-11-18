-- Enemies on the ground leave prints: biters and spitters, and Gleba's pentapods (script/walkers.lua says which).
--
-- The game raises no event when a unit moves, and a map may hold thousands of biters that never come near a
-- floor, so searching the map for them would cost too much. The mod follows only the enemies that set out:
-- an attack or an expansion party is a unit group, and the game raises on_unit_added_to_group for each unit
-- that joins one. That unit joins the mod's list. A spider-unit (a stomper or strafer) joins without that event,
-- so it joins the list when its group finishes gathering and sets off. An enemy leaves the list when it dies, or when it has stood on one
-- tile for IDLE_TICKS outside any group with nothing to attack (its attack is over).
--
-- The list is looked at on a rhythm (script/followed.lua), like the vehicles: each enemy every LOOK_EVERY
-- ticks, and never more than LOOKS_PER_TICK in one tick. A look rounds the position down to its tile; a new
-- tile is a step, and the tiles on the straight line from the last tile are filled in. Far from any paved
-- floor those steps cost no tile reads (footprints.enemy_moved).
--
-- storage.enemies is a followed list (script/followed.lua) of entries { entity, unit_number, mark,
-- surface_index, x, y, moved = tick of its last step or of joining }.

local names = require("shared.names")
local walkers = require("script.walkers")
local feet = require("script.dirty-feet")
local footprints = require("script.footprints")
local followed = require("script.followed")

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
    s = followed.new()
    storage.enemies = s
  end
  return s
end

-- Creates the list. Called on a new save and when the mod is added to an old one. Enemies already on their way
-- when the mod is added join with the next group they join (a spider-unit: when that group sets off).
function enemies.init()
  state()
end

-- A unit joined a unit group (on_unit_added_to_group). It joins the list when it leaves prints. With the
-- setting off nobody joins, so the setting off costs nothing.
function enemies.unit_added(event)
  enemies.add(event.unit, event.tick)
end

-- A unit group finished gathering and sets off (on_unit_group_finished_gathering): all its members join the list.
-- The game fires on_unit_added_to_group for units only, so this is how a party's spider-units (Gleba's stompers
-- and strafers) are found; the units are skipped, as their own event already brought them. A spider-unit that joins
-- a party already on its way is not found. With the setting off the members are not read.
function enemies.group_gathered(event)
  if not settings.global[names.setting_enemy_prints].value then return end
  local group = event.group
  if not (group and group.valid) then return end
  for _, member in pairs(group.members) do
    if member.type ~= "unit" then enemies.add(member, event.tick) end
  end
end

-- Puts one enemy on the list, at `tick`.
function enemies.add(entity, tick)
  if not (entity and entity.valid) then return end
  if not settings.global[names.setting_enemy_prints].value then return end
  local s = state()
  local unit_number = entity.unit_number
  if not unit_number or followed.has(s, unit_number) then return end
  local mark = walkers.enemy_mark(entity)
  if not mark then return end
  local position = entity.position
  followed.add(s, {
    entity = entity,
    unit_number = unit_number,
    mark = mark,
    surface_index = entity.surface.index,
    x = math.floor(position.x),
    y = math.floor(position.y),
    moved = tick,
  })
end

-- An enemy that left the list: its dirt is forgotten.
local function gone(entry)
  feet.forget("enemy", entry.unit_number)
end

-- One look at one enemy. Returns false when it leaves the list: gone from the game, or the setting is off.
local function look_at(entry, tick, on)
  if not on then return false end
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
    local x0, y0 = footprints.clip(entry.x, entry.y, x, y, enemies.MAX_FILL)
    footprints.enemy_moved(entry.unit_number, entry.mark, surface, x0, y0, x, y)
  end
  entry.surface_index, entry.x, entry.y, entry.moved = surface.index, x, y, tick
  return true
end

-- Reads every followed enemy's mark again (on_configuration_changed): a mod added, removed or updated may change
-- what prints an enemy leaves, or whether it leaves any (a mod that makes biters fly). One that leaves none, or is
-- gone, leaves the list.
function enemies.refresh()
  followed.remove_if(state(), function(entry)
    local mark = entry.entity.valid and walkers.enemy_mark(entry.entity)
    if mark then
      entry.mark = mark
      return false
    end
    gone(entry)
    return true
  end)
end

-- One tick's looks (on_tick). With the setting off, each enemy looked at leaves the list instead.
function enemies.look(tick)
  local s = state()
  if #s.list == 0 then return end
  local on = settings.global[names.setting_enemy_prints].value
  followed.look(s, enemies.LOOK_EVERY, enemies.LOOKS_PER_TICK, look_at, gone, tick, on)
end

return enemies
