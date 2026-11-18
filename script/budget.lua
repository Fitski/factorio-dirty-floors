-- The work budget: one waiting list for all recurring work, done a fixed number of jobs per tick.
--
-- An event writes down a job (budget.add) instead of doing the game calls itself; on_tick does at most
-- PER_TICK jobs (budget.run) and leaves the rest for the next tick, so a busy moment costs no spike. Jobs
-- come out oldest first: nothing cuts in line, so nothing waits forever.
--
-- A job is a plain table with a `kind`; budget.handle(kind, fn) names the function that does that kind.
-- Jobs live in `storage` and survive a save, so a job holds only what storage can save: strings, numbers,
-- booleans, tables and LuaObject references, never a function.
--
-- storage.budget = { first = n, last = m, jobs = { [n] = job, ..., [m] = job } }; empty when first > last.

local budget = {}

-- Jobs done per tick at most. To be tuned with the cost check in game.
budget.PER_TICK = 20

-- kind -> function(jobs): set at startup, not saved, as functions cannot be.
local handlers = {}

local function new_list()
  return { first = 1, last = 0, jobs = {} }
end

-- Creates the waiting list in `storage`. Called on a new save and when the mod is added to an old one.
function budget.init()
  storage.budget = storage.budget or new_list()
end

-- The waiting list, made when missing: a save that already had this mod at the same version gets no
-- on_configuration_changed, so init may not have run.
local function waiting_list()
  local list = storage.budget
  if list then return list end
  budget.init()
  return storage.budget
end

-- Names the function that does jobs of `kind`. It gets a list of them, oldest first, so it can batch its
-- game calls.
function budget.handle(kind, fn)
  handlers[kind] = fn
end

-- Puts a job at the end of the waiting list.
function budget.add(job)
  local list = waiting_list()
  list.last = list.last + 1
  list.jobs[list.last] = job
end

-- How many jobs wait.
function budget.waiting()
  local list = waiting_list()
  return list.last - list.first + 1
end

-- Does up to PER_TICK of the oldest jobs. Jobs of one kind that follow each other go to their handler as
-- one batch; the order between kinds stays as the jobs came in.
function budget.run()
  local list = waiting_list()
  if list.first > list.last then return end

  local stop = math.min(list.last, list.first + budget.PER_TICK - 1)
  local taken = {}
  for i = list.first, stop do
    taken[#taken + 1] = list.jobs[i]
    list.jobs[i] = nil
  end
  -- The list is updated before any handler runs, so a handler that adds a job puts it behind the rest.
  if stop == list.last then
    list.first, list.last = 1, 0
  else
    list.first = stop + 1
  end

  local batch = {}
  for i, job in ipairs(taken) do
    batch[#batch + 1] = job
    local next_job = taken[i + 1]
    if not next_job or next_job.kind ~= job.kind then
      -- A kind with no handler (a job saved by a build that had it) is dropped rather than stopping the game.
      local handler = handlers[job.kind]
      if handler then handler(batch) end
      batch = {}
    end
  end
end

return budget
