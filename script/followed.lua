-- A list of things the mod follows and looks at on a rhythm: the enemies in attack parties and the demolishers.
--
-- The game raises no event when a unit moves, so the mod looks at each followed thing every few ticks. Each tick
-- owes #list / every looks, counted in whole numbers, so a short list is looked at exactly every `every` ticks.
-- Never more than `cap` looks happen in one tick: a long list makes the looks rarer, not the ticks heavier, and
-- the looks owed over the cap are dropped rather than carried. The entries are looked at in turn. A look may also
-- end the tick's looks early (followed.STOP), when the caller's work for the tick is spent.
--
-- A list is a plain table kept in `storage`: { list = { entry, ... }, at = { [id] = index in list },
-- next = index of the next look, credit = looks owed, in every-ths }. Each entry carries its id: the `unit_number`
-- of an entity, or a `key` (a string) for a thing that has none, such as a chunk.

local followed = {}

local function id_of(entry)
  return entry.unit_number or entry.key
end

-- An empty list.
function followed.new()
  return { list = {}, at = {}, next = 1, credit = 0 }
end

-- Whether the thing with this id (a unit_number or a key) is on the list.
function followed.has(s, id)
  return s.at[id] ~= nil
end

-- Puts an entry at the end of the list.
function followed.add(s, entry)
  s.list[#s.list + 1] = entry
  s.at[id_of(entry)] = #s.list
end

-- Takes entry i out of the list; the last entry fills its place.
local function remove(s, i)
  local list, at = s.list, s.at
  local entry, last = list[i], list[#list]
  list[i] = last
  at[id_of(last)] = i
  list[#list] = nil
  at[id_of(entry)] = nil
end

-- Takes out every entry for which `leaves(entry)` is true.
function followed.remove_if(s, leaves)
  for i = #s.list, 1, -1 do
    if leaves(s.list[i]) then remove(s, i) end
  end
  if s.next > #s.list then s.next = 1 end
end

-- What `look_at` returns instead of looking, to end this tick's looks: the entry is looked at first next tick, and
-- the looks still owed this tick are dropped, as those over the cap are.
followed.STOP = "stop"

-- One tick's looks. `look_at(entry, ...)` does one look and returns false when the entry leaves the list, or
-- followed.STOP; `gone(entry)` then tidies up after one that left. The extra arguments go to `look_at` as they are.
function followed.look(s, every, cap, look_at, gone, ...)
  local list = s.list
  if #list == 0 then return end
  local credit = s.credit + #list
  local looks = math.floor(credit / every)
  if looks > cap then
    looks = cap
    credit = looks * every
  end
  s.credit = credit - looks * every
  local i = s.next
  for _ = 1, looks do
    if #list == 0 then break end
    if i > #list then i = 1 end
    local entry = list[i]
    local kept = look_at(entry, ...)
    if kept == followed.STOP then
      break
    elseif kept then
      i = i + 1
    else
      remove(s, i) -- the last entry moved into place i: it is looked at next
      gone(entry)
    end
  end
  s.next = i
end

return followed
