-- The cost check: how much script time the mod takes per tick, read with the game's profiler.
--
-- `/dirty-floors-cost [ticks]` starts a check over that many ticks (600 when none given, ten seconds). Every
-- event handler the mod runs is timed on one LuaProfiler while the check runs; at the end the total is
-- divided by the ticks measured, and the player who asked gets the average per tick and the most jobs the
-- work budget carried over to a next tick (0: the cap per tick was never reached). The readout also goes to
-- the log. One check runs at a time; in multiplayer only an admin can start one.
--
-- A LuaProfiler hides its raw time from Lua (so it cannot change the game) and cannot be saved, so it lives
-- in a local with the count of ticks it measured; what a check needs to carry on after a save sits in
-- storage.cost_check. A game loaded mid-check starts a fresh profiler, and the readout averages over the
-- ticks after the load.

local budget = require("script.budget")

local cost = {}

cost.COMMAND = "dirty-floors-cost"
local DEFAULT_TICKS = 600
local MAX_TICKS = 216000 -- one hour

-- The profiler of the running check and the ticks it measured, in this game session.
local timer -- { profiler = LuaProfiler, ticks = n }

local function current_timer()
  if not timer then timer = { profiler = helpers.create_profiler(true), ticks = 0 } end
  return timer
end

-- Runs fn(arg) and returns its result, timed when a check runs.
function cost.measure(fn, arg)
  if not storage.cost_check then return fn(arg) end
  local profiler = current_timer().profiler
  profiler.restart()
  local result = fn(arg)
  profiler.stop()
  return result
end

-- Shows a message to the player, or to everyone when there is none (the server console, or the player left).
local function tell(player_index, message)
  local player = player_index and game.get_player(player_index)
  if player then
    player.print(message)
  else
    game.print(message)
  end
end

-- Counts one tick of a running check; called at the end of on_tick, after the work budget ran.
function cost.tick()
  local check = storage.cost_check
  if not check then return end
  local t = current_timer()
  t.ticks = t.ticks + 1
  check.most_carried = math.max(check.most_carried, budget.waiting())
  check.ticks_left = check.ticks_left - 1
  if check.ticks_left > 0 then return end

  t.profiler.divide(t.ticks)
  local message = { "dirty-floors.cost-readout", t.ticks, t.profiler, check.most_carried }
  log(message)
  tell(check.player_index, message)
  storage.cost_check = nil
  timer = nil
end

-- The console command. The parameter, when given, is the number of ticks to measure.
function cost.command(command)
  local player = command.player_index and game.get_player(command.player_index)
  local function refuse(message)
    if player then player.print(message) else log(message) end
  end

  if player and game.is_multiplayer() and not player.admin then
    return refuse({ "dirty-floors.cost-admin" })
  end
  if storage.cost_check then
    return refuse({ "dirty-floors.cost-busy", storage.cost_check.ticks_left })
  end
  local ticks = DEFAULT_TICKS
  if command.parameter then
    ticks = math.floor(tonumber(command.parameter) or 0)
    if ticks < 1 or ticks > MAX_TICKS then
      return refuse({ "dirty-floors.cost-usage", MAX_TICKS })
    end
  end

  storage.cost_check = { player_index = command.player_index, ticks_left = ticks, most_carried = 0 }
  timer = nil
end

return cost
