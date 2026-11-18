-- A list of things the mod follows and looks at on a rhythm: the enemies in attack parties and the demolishers.
--
-- The game raises no event when a unit moves, so the mod looks at each followed thing every few ticks. Each tick
-- owes #list / every looks, counted in whole numbers, so a short list is looked at exactly every `every` ticks.
-- Never more than `cap` looks happen in one tick: a long list makes the looks rarer, not the ticks heavier, and
-- the looks owed over the cap are dropped rather than carried. The entries are looked at in turn.
--
-- A list is a plain table kept in `storage`: { list = { entry, ... }, at = { [unit_number] = index in list },
-- next = index of the next look, credit = looks owed, in every-ths }. Each entry carries its `unit_number`.

local followed = {}

-- An empty list.
function followed.new()
  return { list = {}, at = {}, next = 1, credit = 0 }
end

-- Whether the thing with this unit_number is on the list.
function followed.has(s, unit_number)
  return s.at[unit_number] ~= nil
end

-- Puts an entry at the end of the list.
function followed.add(s, entry)
  s.list[#s.list + 1] = entry
  s.at[entry.unit_number] = #s.list
end

-- Takes entry i out of the list; the last entry fills its place.
local function remove(s, i)
  local list, at = s.list, s.at
  local entry, last = list[i], list[#list]
  list[i] = last
  at[last.unit_number] = i
  list[#list] = nil
  at[entry.unit_number] = nil
end

-- One tick's looks. `look_at(entry, ...)` does one look and returns false when the entry leaves the list;
-- `gone(entry)` then tidies up after it. The extra arguments go to `look_at` as they are.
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
    if look_at(entry, ...) then
      i = i + 1
    else
      remove(s, i) -- the last entry moved into place i: it is looked at next
      gone(entry)
    end
  end
  s.next = i
end

return followed
