-- The feet of legged walkers: a spidertron's legs and the legged pentapods' (stompers and strafers).
--
-- Each leg is an entity of its own that stands on its foot: a spider leg's collision box is a tenth of a tile around
-- the foot (`make_leg` in data/space-age/prototypes/entity/enemies.lua), so a leg's position is where its foot is.
-- The game raises no event when a foot lands, so the legs are looked at on their walker's rhythm.
--
-- A foot lands when it stands still on a new tile: at a look it is where it was at the look before, on a tile other
-- than the one it last landed on. A foot in mid-step moves between two looks, so the tiles it passes over in the air
-- get nothing; a foot that stays put lands once.
--
-- What is kept per leg, by the leg's unit_number: { x, y = its position at the last look, tx, ty = the tile it last
-- landed on, at = the tick of that look }.

local legs = {}

-- A foot that moved less than this between two looks (in tiles, each way) stands still.
legs.STILL = 0.01

-- One look at a walker's legs, at tick `now`. `seen` is the table of legs kept between looks (leg unit_number ->
-- what was seen), `found` the legs (LuaEntities). Calls on_land(x, y, from_x, from_y) for each foot that landed on a new tile
-- (x, y), coming from the tile it last landed on. A leg seen for the first time lands nothing: it stood there
-- before it was followed.
function legs.look(seen, found, now, on_land)
  local still = legs.STILL
  for _, leg in ipairs(found) do
    local position = leg.position
    local px, py = position.x, position.y
    local x, y = math.floor(px), math.floor(py)
    local last = seen[leg.unit_number]
    if not last then
      seen[leg.unit_number] = { x = px, y = py, tx = x, ty = y, at = now }
    else
      if math.abs(px - last.x) < still and math.abs(py - last.y) < still and (x ~= last.tx or y ~= last.ty) then
        local from_x, from_y = last.tx, last.ty
        last.tx, last.ty = x, y
        on_land(x, y, from_x, from_y)
      end
      last.x, last.y, last.at = px, py, now
    end
  end
end

-- Drops the legs not looked at since tick `before`: their walker left, died or walked away from every floor. A leg
-- dropped and found again later lands nothing at that first look.
function legs.forget_older(seen, before)
  for number, last in pairs(seen) do
    if not last.at or last.at < before then seen[number] = nil end
  end
end

-- What finds a spider-unit's legs, per prototype name: the names of its leg prototypes and how far from the body a
-- foot can stand.
local reaches = {}

-- How far a foot can stand from the body: its resting place (`ground_position` in the prototype's spider_engine, the
-- array the game hands back) half as far again, as a walking foot trails behind its resting place, and a tile more.
local function reach_of(prototype)
  local known = reaches[prototype.name]
  if not known then
    local names, farthest = {}, 0
    for _, spec in ipairs(prototype.spider_engine.legs) do
      names[#names + 1] = spec.leg
      local ground = spec.ground_position
      farthest = math.max(farthest, math.sqrt(ground[1] * ground[1] + ground[2] * ground[2]))
    end
    known = { names = names, radius = farthest * 1.5 + 1 }
    reaches[prototype.name] = known
  end
  return known
end

-- How far from its body a spider-unit's feet can stand, in tiles.
function legs.reach(entity)
  return reach_of(entity.prototype).radius
end

-- A spider-unit's legs, around its body at `position` on `surface`. The game has no call that lists them
-- (LuaEntity::get_spider_legs is for spider vehicles only, doc-html runtime-api.json), so they are found by their
-- prototype names within the feet's reach. A neighbour's legs of the same names are found too: whoever looks at a
-- leg, its foot lands once, as one table of legs is kept for every legged enemy.
function legs.of_spider_unit(entity, surface, position)
  local known = reach_of(entity.prototype)
  return surface.find_entities_filtered({ position = position, radius = known.radius, name = known.names })
end

return legs
