-- Enemies on the ground leave prints: biters and spitters, and Gleba's pentapods (script/walkers.lua says which).
-- The wrigglers leave prints from dirty feet, as biters do; the stompers and strafers heavy footprints from their
-- weight, under each foot.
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
-- The enemies share a fixed amount of work per tick (WORK_PER_TICK), counted in looks and tile reads: a small
-- attack stays under it and leaves full trails. In a large one the looks stop for the tick when the work is spent,
-- and the next tick goes on where they stopped, so each enemy is looked at less often; a look walks only as many
-- tiles of its line as the work left allows, so a big attack leaves gaps in each trail rather than costing more.
--
-- A legged enemy's look reads its feet instead (script/legs.lua): each foot that lands on a new paved tile leaves a
-- heavy footprint there at the full shade, whether its feet are dirty or not, so it keeps no dirt counter. Its legs
-- are searched for only where a chunk within their reach may hold paved floor.
--
-- storage.enemies is a followed list (script/followed.lua) of entries { entity, unit_number, mark,
-- surface_index, x, y, moved = tick of its last step or of joining }; a legged one also keeps { fx, fy = its
-- position at the last look, heading = the way it last went }. storage.enemies.legs holds what is seen of every
-- legged enemy's legs (script/legs.lua), one table for all, so a leg found near two enemies lands once; a leg not
-- looked at for LEGS_KEPT ticks is dropped.

local names = require("shared.names")
local mod_settings = require("script.mod-settings")
local dirt_names = require("shared.dirt-names")
local walkers = require("script.walkers")
local feet = require("script.dirty-feet")
local footprints = require("script.footprints")
local followed = require("script.followed")
local legs = require("script.legs")
local paved_areas = require("script.paved-areas")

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
-- The enemy work per tick: each look costs LOOK_WORK, each tile read on the way 1, and a legged enemy's search for
-- its legs LEG_WORK plus 1 for each foot that landed (its tile is read). A look starts only while work is left, so a
-- tick may go over by one look; the next tick's work is that much less.
enemies.WORK_PER_TICK = 60
enemies.LOOK_WORK = 1
enemies.LEG_WORK = 4

-- The work left in this tick (enemies.look sets it); not saved, as it lasts one tick.
local work_left = 0

-- The marks of the enemies that walk on legs: the stompers and strafers, in their three sizes.
local LEGGED = { smallheavyfoot = true, heavyfoot = true, bigheavyfoot = true }

-- A body that moved less than this between two looks (in tiles, each way) stood: its heading stays the way it last
-- went.
local STOOD = 0.05

-- Ticks a leg stays in the table of legs after its last look: a leg near a floor is looked at every look of its walker
-- (LOOK_EVERY), and longer when a large attack makes the looks rarer.
enemies.LEGS_KEPT = 600

-- The list; made when missing (a save that had this mod before enemies gets no on_configuration_changed when
-- the version stays). The table of legs is made when missing too (a save made before legged enemies had one).
local function state()
  local s = storage.enemies
  if not s then
    s = followed.new()
    storage.enemies = s
  end
  if not s.legs then s.legs = {} end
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
  if not mod_settings.get(names.setting_enemy_prints) then return end
  local group = event.group
  if not (group and group.valid) then return end
  for _, member in pairs(group.members) do
    if member.type ~= "unit" then enemies.add(member, event.tick) end
  end
end

-- Puts one enemy on the list, at `tick`.
function enemies.add(entity, tick)
  if not (entity and entity.valid) then return end
  if not mod_settings.get(names.setting_enemy_prints) then return end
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
    fx = LEGGED[mark] and position.x or nil,
    fy = LEGGED[mark] and position.y or nil,
  })
end

-- An enemy that left the list: its dirt is forgotten. Its legs leave the table of legs once no look finds them.
local function gone(entry)
  feet.forget("enemy", entry.unit_number)
end

-- One look at a legged enemy's feet: each foot that landed on a new paved tile leaves a heavy footprint, pointing the
-- way the body last went (a foot lands a look after the body moved it there); before the body has gone anywhere, the
-- way the foot stepped. `fx`, `fy` are nil after a move to another surface. The search for the legs costs work.
local function feet_look(s, entry, entity, surface, position, tick)
  local bx, by = position.x, position.y
  local dx, dy = bx - (entry.fx or bx), by - (entry.fy or by)
  if math.abs(dx) >= STOOD or math.abs(dy) >= STOOD then entry.heading = walkers.step_heading(dx, dy) end
  entry.fx, entry.fy = bx, by
  local reach = legs.reach(entity)
  if not paved_areas.may_hold(surface, bx - reach, by - reach, bx + reach, by + reach) then return end
  work_left = work_left - enemies.LEG_WORK
  legs.look(s.legs, legs.of_spider_unit(entity, surface, position), tick, function(x, y, from_x, from_y)
    work_left = work_left - 1
    footprints.heavy_step(entry.mark, surface, x, y, entry.heading or walkers.step_heading(x - from_x, y - from_y))
  end)
end

-- One look at one enemy. Returns false when it leaves the list: gone from the game, or the setting is off (neither
-- costs work); and followed.STOP, without a look, when the tick's work is spent.
local function look_at(entry, tick, on, s)
  if not on then return false end
  local entity = entry.entity
  if not entity.valid then return false end
  if work_left <= 0 then return followed.STOP end
  work_left = work_left - enemies.LOOK_WORK
  local position = entity.position
  local x, y = math.floor(position.x), math.floor(position.y)
  local legged = LEGGED[entry.mark]
  if x == entry.x and y == entry.y then
    if tick - entry.moved >= enemies.IDLE_TICKS then
      -- Standing still a long time: waiting in a gathering group, or chewing on a wall (a distraction command),
      -- stays on the list; idle outside a group leaves.
      local commandable = entity.commandable
      if not (commandable and (commandable.parent_group or commandable.distraction_command)) then return false end
      entry.moved = tick
    end
    -- A legged enemy's feet step while its body stays on one tile (a stomper stomps on what it attacks).
    if legged then feet_look(s, entry, entity, entity.surface, position, tick) end
    return true
  end
  -- The surface is read only on a new tile: moved to another surface (by a script), the old tile means
  -- nothing there, and only the new one is written down.
  local surface = entity.surface
  local same_surface = surface.index == entry.surface_index
  if legged then
    if not same_surface then entry.fx, entry.fy = nil, nil end
    feet_look(s, entry, entity, surface, position, tick)
  elseif same_surface then
    local x0, y0 = footprints.clip(entry.x, entry.y, x, y, enemies.MAX_FILL)
    work_left = work_left
      - footprints.enemy_moved(entry.unit_number, entry.mark, surface, x0, y0, x, y, math.max(work_left, 0))
  end
  entry.surface_index, entry.x, entry.y, entry.moved = surface.index, x, y, tick
  return true
end

-- Reads every followed enemy's mark again (on_configuration_changed): a mod added, removed or updated may change
-- what prints an enemy leaves, or whether it leaves any (a mod that makes biters fly). One that leaves none, or is
-- gone, leaves the list. One that now leaves heavy footprints keeps no dirt (a stomper followed by a version that
-- gave it dirty feet).
function enemies.refresh()
  followed.remove_if(state(), function(entry)
    local mark = entry.entity.valid and walkers.enemy_mark(entry.entity)
    if mark then
      entry.mark = mark
      if dirt_names.HEAVY[mark] then feet.forget("enemy", entry.unit_number) end
      return false
    end
    gone(entry)
    return true
  end)
end

-- One tick's looks (on_tick). With the setting off, each enemy looked at leaves the list instead.
function enemies.look(tick)
  local s = state()
  if tick % enemies.LEGS_KEPT == 0 and next(s.legs) then legs.forget_older(s.legs, tick - enemies.LEGS_KEPT) end
  if #s.list == 0 then return end
  local on = mod_settings.get(names.setting_enemy_prints)
  work_left = enemies.WORK_PER_TICK + math.min(work_left, 0)
  followed.look(s, enemies.LOOK_EVERY, enemies.LOOKS_PER_TICK, look_at, gone, tick, on, s)
end

return enemies
