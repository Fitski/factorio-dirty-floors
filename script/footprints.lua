-- Footprints on paved floors: one step of a walker in, a print on the floor out.
--
-- Footprints come from dirty feet, point the way the walker went and take the colour of the planet where
-- the feet got dirty. A print keeps the feet dirty: a step onto a tile that already holds a print takes no dirt
-- off the feet, and the print keeps its shade, taking the newest walker's mark, colour and way. Players leave
-- footprints, vehicles and enemies their own marks (script/vehicles.lua, script/enemies.lua and
-- script/demolishers.lua find their steps).
--
-- A step and its print happen apart. The step runs in the move event: the dirt counter steps at once, in
-- walk order, and the print to make is written on the work budget's waiting list with where (surface, x, y)
-- and what (shade, colour, direction), since the walker has moved on by the time it is placed. The print is
-- placed a few ticks later, oldest first, after a fresh look at the tile.
--
-- The engineer's prints alternate feet: each print is the other boot's (dirt_names.FEET), per player.

local names = require("shared.names")
local mod_settings = require("script.mod-settings")
local dirt_names = require("shared.dirt-names")
local paved_floors = require("script.paved-floors")
local paved_areas = require("script.paved-areas")
local feet = require("script.dirty-feet")
local walkers = require("script.walkers")
local budget = require("script.budget")
local drawn = require("script.drawn-marks")

local footprints = {}

-- The work budget's job kind for every print, so prints of players and vehicles go in one batch. A job
-- carries its kind of mark in `mark`. Jobs waiting from a save made before vehicles have the old kind
-- "player-footprint" and no mark: player prints, placed by the same handler.
local PRINT = "footprint"
local OLD_PLAYER_PRINT = "player-footprint"
local PRINT_SHADES = dirt_names.all_shades() -- every print name, of every kind of mark -> its shade
local TINT_LEVELS = dirt_names.tint_levels() -- every pollution tint name -> its shade

-- A building, belt, rail or other `object`-layer entity overlaps the tile: a print would be hidden under
-- it, where Sweepbot cannot reach. The area sits a little inside the tile, so a neighbour whose box only
-- touches the tile's edge does not count.
local function covered(surface, x, y)
  return surface.count_entities_filtered({
    area = { { x + 0.1, y + 0.1 }, { x + 0.9, y + 0.9 } },
    collision_mask = "object",
    limit = 1,
  }) > 0
end

-- Fits a waiting print to the decoratives this version of the mod has, so that placing it cannot fail. A print
-- written down by an older version, still waiting in a save, may name a shade, colour or mark that is gone: its
-- shade is fitted to the shades its mark has (above the darkest: the darkest; a heavy mark has only the full shade),
-- its colour falls back to the default, and a print whose mark or direction is gone, or that has no shade, is not
-- placed (returns false). A print from a save made before colours or before vehicles has no colour or mark: it takes
-- the default colour and the player's footprint. A print of a mark with feet that names no foot it has (a save made
-- before feet) takes the mark's first foot; a mark without feet drops a foot.
local function mend(p)
  if type(p.direction) ~= "string" or type(p.shade) ~= "number" then return false end
  p.mark = p.mark or "player"
  local order = dirt_names.FEET[p.mark]
  if order then
    local known = false
    for _, foot in ipairs(order) do known = known or foot == p.foot end
    if not known then p.foot = order[1] end
  else
    p.foot = nil
  end
  local darkest = dirt_names.SHADES
  if not (p.colour and PRINT_SHADES[dirt_names.name(p.mark, p.colour, darkest, p.direction, p.foot)]) then
    p.colour = dirt_names.DEFAULT_COLOUR
  end
  if not PRINT_SHADES[dirt_names.name(p.mark, p.colour, darkest, p.direction, p.foot)] then return false end
  p.shade = dirt_names.fit_shade(p.mark, p.shade)
  return true
end

-- The tile is searched without a name filter and the names looked up here, so the call does not carry the list of
-- every print name.
local function decoratives_on(surface, x, y)
  return surface.find_decoratives_filtered({ position = { x = x, y = y } })
end

-- Whether tile (x, y) holds a print of any walker. The pollution tint is not a print.
local function holds_print(surface, x, y)
  for _, found in ipairs(decoratives_on(surface, x, y)) do
    if PRINT_SHADES[found.decorative.name] then return true end
  end
  return false
end

-- Removes the prints already on the tile, of any kind, and returns the darkest one's shade, or nil when there
-- were none.
local function take_prints(surface, x, y)
  local darkest
  for _, found in ipairs(decoratives_on(surface, x, y)) do
    local name = found.decorative.name
    local shade = PRINT_SHADES[name]
    if shade then
      surface.destroy_decoratives({ position = { x = x, y = y }, name = name })
      darkest = math.max(darkest or 0, shade)
    end
  end
  return darkest
end

-- The footprint colour of dirt picked up on this surface's planet.
-- Kept in `storage` per surface index, as every player shares it, and dropped every minute (footprints.tick), when
-- a surface is deleted or cleared, and when the mod list changes: a mod may tie a surface to another planet (LuaPlanet::associate_surface) with no
-- event. Reading the planet builds an object, which costs more than the rest of an enemy's look far from a floor.
local function planet_colour(surface)
  local kept = storage.planet_colours
  if not kept then
    kept = {}
    storage.planet_colours = kept
  end
  local index = surface.index
  local colour = kept[index]
  if not colour then
    local planet = surface.planet
    colour = dirt_names.colour_of_planet(planet and planet.name)
    kept[index] = colour
  end
  return colour
end

-- Ticks between two reads of a surface's planet.
footprints.READ_PLANET_AGAIN = 3600

-- Every READ_PLANET_AGAIN ticks (from on_tick) the kept planet colours are dropped.
function footprints.tick(tick)
  if tick % footprints.READ_PLANET_AGAIN == 0 then storage.planet_colours = nil end
end

-- A surface was deleted or cleared (its index may come back with another planet), or the mod list changed (a
-- planet's colour may have changed): the kept colours are dropped.
function footprints.forget_planets()
  storage.planet_colours = nil
end

-- Whether a walker can stand on a tile (paved_floors.can_stand). A spidertron's body passes over water and lava
-- while its legs step around, so its middle may be above such a tile.
local can_stand = paved_floors.can_stand

-- One step of a walker onto tile (x, y): its dirt counter steps, and the print it leaves, if any, waits on the
-- work budget. `walker` and `key` name the walker's dirt counter (dirty-feet.lua); `mark` is the kind of
-- print (dirt_names.MARKS), or nil for a body whose prints land under its legs instead (footprints.leg_landed);
-- `direction` the way the print points; `reach` how many times the footprint distance the walker's trail is. A tile
-- no walker can stand on is no step. A mark the mod draws itself (dirt_names.DRAWN) is drawn centred on `at` (a
-- position) and turned to `orientation`, where the vehicle was as it crossed the tile.
local function step(walker, key, mark, surface, x, y, direction, reach, every, at, orientation)
  local tile_name = surface.get_tile(x, y).name
  local paved = paved_floors.is_paved(tile_name)
  if not paved and not can_stand(tile_name) then return end
  local distance = mod_settings.get(names.setting_footprint_distance) * reach

  -- Only dirty feet read the floor's decoratives: clean feet leave a print as it is. A print still waiting on the
  -- work budget is not on the floor yet, so it does not count. A body that prints under its legs (no `mark`) leaves
  -- no print here, so a print under it keeps no dirt on: its feet lose dirt on every paved step.
  local on_print = mark and paved and feet.dirt(walker, key) > 0 and holds_print(surface, x, y)
  -- The feet touch the floor whether or not the print can land, so the step always counts.
  local colour_here = not paved and planet_colour(surface) or nil
  local shade, colour, paved_steps =
    feet.step(walker, key, paved, distance, colour_here, feet.DIRT_PER_STEP * reach, on_print)
  if not (shade and mark) then return end
  -- The first paved step after natural ground always prints; then every `every`-th one. A step onto a print
  -- always turns it the way this walker goes.
  if not on_print and (paved_steps - 1) % (every or 1) ~= 0 then return end

  local order = dirt_names.FEET[mark]
  budget.add({
    kind = PRINT,
    mark = mark,
    foot = order and feet.next_foot(walker, key, order) or nil,
    surface = surface,
    x = x,
    y = y,
    shade = shade,
    colour = colour,
    direction = direction,
    at = at,
    orientation = orientation,
  })
end

-- The way from orientation `from` to `to` (both 0 to 1, clockwise from north), turning the short way: a share `t`
-- of the turn.
local function turned(from, to, t)
  local turn = (to - from + 0.5) % 1 - 0.5
  return (from + turn * t) % 1
end

-- The steps of a walker that went from tile (x0, y0) to tile (x1, y1) between two looks: every tile on the
-- straight line, the new tile last, each its own step, all pointing the way the line goes. `path`, for a vehicle,
-- holds its real positions and orientations at both looks ({ x0, y0, o0, x1, y1, o1 }): each step's print is drawn
-- that share of the way between them.
local function walk_line(walker, key, mark, surface, x0, y0, x1, y1, reach, every, path)
  local dx, dy = x1 - x0, y1 - y0
  local count = math.max(math.abs(dx), math.abs(dy))
  local direction = walkers.step_heading(dx, dy)
  for i = 1, count do
    local x = x0 + math.floor(i * dx / count + 0.5)
    local y = y0 + math.floor(i * dy / count + 0.5)
    local at, orientation
    if path then
      local t = i / count
      at = { x = path.x0 + (path.x1 - path.x0) * t, y = path.y0 + (path.y1 - path.y0) * t }
      orientation = turned(path.o0, path.o1, t)
    end
    step(walker, key, mark, surface, x, y, direction, reach, every, at, orientation)
  end
end

-- The start of the line from tile (x0, y0) to tile (x1, y1), moved up to at most `max` tiles before the end, on
-- the way it came. A followed thing whose looks come rarely (a long list) or that was teleported walks only the
-- last part of its line, so a look costs the same and the prints still land where it arrives.
function footprints.clip(x0, y0, x1, y1, max)
  local count = math.max(math.abs(x1 - x0), math.abs(y1 - y0))
  if count <= max then return x0, y0 end
  return x1 - math.floor((x1 - x0) * max / count + 0.5), y1 - math.floor((y1 - y0) * max / count + 0.5)
end

-- Feet print on every WALKER_PRINT_EVERY-th paved tile, so a trail of the same length holds fewer, more spread out
-- prints; tyres and legs (vehicles) print on every tile.
footprints.WALKER_PRINT_EVERY = 2

-- A player stepped onto a new tile (on_player_changed_position).
function footprints.player_moved(player)
  if not mod_settings.get(names.setting_player_footprints) then return end
  local body = walkers.player_body(player)
  if not body then return end
  local x, y = math.floor(body.position.x), math.floor(body.position.y)
  step("player", player.index, "player", body.surface, x, y, walkers.heading(player, body), 1,
    footprints.WALKER_PRINT_EVERY)
end

-- A vehicle's trail is its reach times the footprint distance, and it picks up dirt that many times faster, so a full
-- trail takes as many grass steps as a player's. Tyres and tracks: as long as a player's. Legs hold more dirt: twice.
footprints.TYRE_REACH = 1
footprints.LEG_REACH = 2

-- A vehicle went from tile (x0, y0) to tile (x1, y1) of `surface` since its last look. Its dirt counter is keyed
-- by its unit_number. `path` (walk_line), when known, holds its real positions and orientations at both looks, so its
-- marks are drawn where it drove. A legged vehicle (`mark` nil) leaves no print here: its body's steps only make its feet dirty
-- and clean, and its prints land under its legs (footprints.leg_landed).
function footprints.vehicle_moved(unit_number, mark, surface, x0, y0, x1, y1, path)
  local reach = mark and footprints.TYRE_REACH or footprints.LEG_REACH
  walk_line("vehicle", unit_number, mark, surface, x0, y0, x1, y1, reach, nil, path)
end

-- A legged vehicle's foot landed on tile (x, y) of `surface`: while the vehicle's feet are dirty, a print of `mark`
-- at their shade, pointing `direction`, when the tile is a paved floor. The landing takes no dirt off: the body's
-- steps do (footprints.vehicle_moved), so the trail is as long as before the prints went under the legs.
function footprints.leg_landed(unit_number, mark, surface, x, y, direction)
  local distance = mod_settings.get(names.setting_footprint_distance) * footprints.LEG_REACH
  local shade, colour = feet.shade("vehicle", unit_number, distance)
  if not shade then return end
  if not paved_floors.is_paved(surface.get_tile(x, y).name) then return end
  budget.add({
    kind = PRINT,
    mark = mark,
    surface = surface,
    x = x,
    y = y,
    shade = shade,
    colour = colour,
    direction = direction,
  })
end

-- An enemy's trail is as long as a player's.
footprints.ENEMY_REACH = 1

-- An enemy went from tile (x0, y0) to tile (x1, y1) of `surface` since its last look. Its dirt counter is keyed
-- by its unit_number. Where no chunk on the way may hold paved floor, every step is on natural ground: the feet
-- pick up dirt for each with no tile read, as most of an enemy's walk is far from any floor. Near a floor each step
-- reads its tile, and only the last `reads` tiles of the line are walked. Returns how many tiles were read.
function footprints.enemy_moved(unit_number, mark, surface, x0, y0, x1, y1, reads)
  local reach = footprints.ENEMY_REACH
  if paved_areas.may_hold(surface, x0, y0, x1, y1) then
    x0, y0 = footprints.clip(x0, y0, x1, y1, reads)
    walk_line("enemy", unit_number, mark, surface, x0, y0, x1, y1, reach, footprints.WALKER_PRINT_EVERY)
    return math.max(math.abs(x1 - x0), math.abs(y1 - y0))
  end
  -- All the steps at once: each adds the same dirt up to the same cap, so one step with their sum is the same.
  local distance = mod_settings.get(names.setting_footprint_distance) * reach
  local steps = math.max(math.abs(x1 - x0), math.abs(y1 - y0))
  feet.step("enemy", unit_number, false, distance, planet_colour(surface), feet.DIRT_PER_STEP * reach * steps)
  return 0
end

-- A heavy footprint: a demolisher's track (one tile of the band) or a legged pentapod's foot, at the full shade
-- (SHADES), when the tile is a paved floor. It comes from weight, not dirty feet, so no dirt counter is kept and it
-- never fades out; over an older print it still lands at the full shade (`track`).
local function track(mark, surface, x, y, direction, colour)
  if not paved_floors.is_paved(surface.get_tile(x, y).name) then return end
  budget.add({
    kind = PRINT,
    mark = mark,
    surface = surface,
    x = x,
    y = y,
    shade = dirt_names.SHADES,
    colour = colour,
    direction = direction,
    track = true,
  })
end

-- A body `width` tiles wide moved its head from tile (x0, y0) to tile (x1, y1) of `surface`: the track is the band
-- it swept. The rest of the body follows the head's path, so the head's band is the ground the whole body crosses.
-- Each tile on the straight line stamps a square `width` tiles wide around it; only the tiles the square of the
-- tile before did not cover are new, so a diagonal leaves no gaps and no tile gets two prints in one move. All
-- point `direction`, the way the body went, in the colour of the surface's planet. Where no chunk under the band
-- may hold paved floor, no tile is read.
function footprints.body_moved(mark, surface, x0, y0, x1, y1, width, direction)
  local low = -math.floor(width / 2)
  local high = low + width - 1
  local min, max = math.min, math.max
  if not paved_areas.may_hold(surface, min(x0, x1) + low, min(y0, y1) + low, max(x0, x1) + high, max(y0, y1) + high) then
    return
  end
  local dx, dy = x1 - x0, y1 - y0
  local count = max(math.abs(dx), math.abs(dy))
  local colour = planet_colour(surface)
  local px, py = x0, y0
  for i = 1, count do
    local cx = x0 + math.floor(i * dx / count + 0.5)
    local cy = y0 + math.floor(i * dy / count + 0.5)
    for x = cx + low, cx + high do
      local outside_x = x - px < low or x - px > high
      for y = cy + low, cy + high do
        if outside_x or y - py < low or y - py > high then track(mark, surface, x, y, direction, colour) end
      end
    end
    px, py = cx, cy
  end
end

-- A heavy walker's foot pressed tile (x, y) of `surface`: a heavy footprint of `mark` there, pointing `direction`, in
-- the colour of the surface's planet.
function footprints.heavy_step(mark, surface, x, y, direction)
  track(mark, surface, x, y, direction, planet_colour(surface))
end

-- Whether waiting dirt (a print, a tint) can still land on tile (x, y): the tile may have changed since the dirt
-- was written down. The surface may be gone, the floor mined, or a building placed on it.
function footprints.can_land(surface, x, y)
  return surface.valid
    and paved_floors.is_paved(surface.get_tile(x, y).name)
    and not covered(surface, x, y)
end

-- Places a batch of waiting prints, oldest first, with one create_decoratives call per surface.
-- A print already on the tile keeps its shade: it is destroyed and placed again in the newest walker's mark, colour
-- and way, as create_decoratives would keep both, or merge one of the same name into a higher amount ("merge
-- decoratives of the same type that already exist", LuaSurface, doc-html). A tile holding two prints (a save
-- made before this rule) keeps the darker shade. A tile stepped on twice in one batch is handled in the batch, as
-- the floor does not hold the first print yet. A heavy footprint lands at its own full shade. The shade is fitted to
-- the mark that lands, so a heavy mark is always at its full shade.
function footprints.place(prints)
  local by_surface = {} -- surface index -> { surface = LuaSurface, prints = { tile entry, ... } }
  local placing = {} -- "surface,x,y" -> tile entry: the print this batch puts on the tile
  for _, p in ipairs(prints) do
    if mend(p) and footprints.can_land(p.surface, p.x, p.y) then
      local index = p.surface.index
      local tile = index .. "," .. p.x .. "," .. p.y
      local entry = placing[tile]
      if not entry then
        entry = { x = p.x, y = p.y, shade = take_prints(p.surface, p.x, p.y) or p.shade }
        placing[tile] = entry
        local group = by_surface[index]
        if not group then
          group = { surface = p.surface, prints = {} }
          by_surface[index] = group
        end
        group.prints[#group.prints + 1] = entry
      end
      if p.track then entry.shade = p.shade end
      -- The newest walker sets the kind of mark, the colour and the way the print points: a car over a
      -- footprint leaves a tyre mark of the footprint's shade.
      entry.mark = p.mark
      entry.foot = p.foot
      entry.colour = p.colour
      entry.direction = p.direction
      entry.at = p.at
      entry.orientation = p.orientation
    end
  end
  for _, group in pairs(by_surface) do
    local decoratives = {}
    for i, entry in ipairs(group.prints) do
      decoratives[i] = {
        name = dirt_names.name(entry.mark, entry.colour, dirt_names.fit_shade(entry.mark, entry.shade), entry.direction,
          entry.foot),
        position = { x = entry.x, y = entry.y },
        amount = 1,
      }
    end
    group.surface.create_decoratives({ check_collision = false, decoratives = decoratives })
    -- A mark the mod draws itself is drawn where the vehicle was; a print of another mark takes away a drawing the
    -- tile had. A print written down without a position (by an older version) is drawn in its tile's middle,
    -- pointing its way.
    for _, entry in ipairs(group.prints) do
      if drawn.draws(entry.mark) then
        drawn.draw(group.surface, entry.x, entry.y, entry.mark, entry.colour, dirt_names.fit_shade(entry.mark, entry.shade),
          entry.at or { x = entry.x + 0.5, y = entry.y + 0.5 }, entry.orientation or footprints.orientation_of(entry.direction))
      else
        drawn.erase(group.surface.index, entry.x, entry.y)
      end
    end
  end
end

-- The orientation (0 north, clockwise) a print's direction (dirt_names.DIRECTIONS) points.
function footprints.orientation_of(direction)
  for index, name in ipairs(dirt_names.DIRECTIONS) do
    if name == direction then return (index - 1) / #dirt_names.DIRECTIONS end
  end
  return 0
end

-- Dirt (prints and the pollution tint) lies on the map, not on the tile, so the mod removes it when its floor goes.
local function take_dirt(surface, x, y)
  drawn.erase(surface.index, x, y)
  for _, found in ipairs(decoratives_on(surface, x, y)) do
    local name = found.decorative.name
    if PRINT_SHADES[name] or TINT_LEVELS[name] then
      surface.destroy_decoratives({ position = { x = x, y = y }, name = name })
    end
  end
end

local function event_surface(event)
  local surface = game.surfaces[event.surface_index]
  if surface and surface.valid then return surface end
end

-- Floor tiles were mined (on_player_mined_tile, on_robot_mined_tile): the prints and the tint go with the mined
-- floor, whatever tile it uncovers.
function footprints.floor_mined(event)
  local surface = event_surface(event)
  if not surface then return end
  for _, tile in ipairs(event.tiles) do take_dirt(surface, tile.position.x, tile.position.y) end
end

-- Tiles were placed by a builder (on_player_built_tile, on_robot_built_tile, on_space_platform_built_tile:
-- one new tile, event.tile, for all positions) or by a script (script_raised_set_tiles: each Tile names its
-- own). A tile that is not a paved floor takes the prints and the tint under it away; a paved floor keeps them.
function footprints.tiles_placed(event)
  local surface = event_surface(event)
  if not surface then return end
  local built = event.tile and event.tile.name
  for _, tile in ipairs(event.tiles) do
    if not paved_floors.is_paved(built or tile.name) then take_dirt(surface, tile.position.x, tile.position.y) end
  end
end

budget.handle(PRINT, footprints.place)
budget.handle(OLD_PLAYER_PRINT, footprints.place)

return footprints
