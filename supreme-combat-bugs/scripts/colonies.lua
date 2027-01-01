local D = require("scripts.decisions")
local hazards = require("scripts.hazards")
local nav = require("scripts.navigation")
local orders = require("scripts.orders")
local planning = require("scripts.planning")
local colonies = {}

local review_limit = 6
local trip_ticks = 1200
local waiting_limit = math.floor(trip_ticks / (3 * D.interval))

local function waiting(pool)
  if not pool.waiting then
    pool.waiting = 0
    for _, job in ipairs(pool.jobs) do
      if not job.goal then
        pool.waiting = pool.waiting + 1
      end
    end
  end
  return pool.waiting
end

function colonies.settings(map)
  local level = map["scb-colony-activity"].value
  return {
    level = level,
    react = level > 0 and map["scb-colony-reactions"].value,
    gather = level > 0 and map["scb-colony-gatherings"].value,
    radius = map["scb-colony-radius"].value,
    memory = map["scb-colony-memory"].value * 3600,
    size = map["scb-colony-size"].value,
    limit = map["scb-colony-limit"].value,
  }
end

local function release(pool, index)
  local job = table.remove(pool.jobs, index)
  pool.by_id[job.id] = nil
  if not job.goal and pool.waiting then
    pool.waiting = pool.waiting - 1
  elseif job.goal and not job.state.busy[job.id] then
    orders.stop(job)
  end
  local group = job.group
  group.count = group.count - 1
  local home = job.state.homes[job.home]
  if group.count == 0 and home and home.circle == group then
    home.circle = nil
  end
end

local function forget(home)
  home.circle, home.welcome, home.interest, home.warning = nil, nil, nil, nil
  home.heard, home.listen, home.pollution, home.relay = nil, nil, nil, nil
  home.social, home.response, home.retry_social = nil, nil, nil
end

function colonies.clear(state, home)
  local pool = storage and storage.colony
  if not pool then
    return
  end
  if not home or home.circle then
    for i = #pool.jobs, 1, -1 do
      local job = pool.jobs[i]
      if job.state == state and (not home or job.home == home.id) then
        release(pool, i)
      end
    end
  end
  if home then
    forget(home)
  else
    state.sounds = nil
    for _, current in pairs(state.homes) do
      forget(current)
    end
  end
end

function colonies.configure(rebuild)
  local old = storage.colony
  local config = colonies.settings(settings.global)
  local reserve = settings.global["scb-defenders"].value
  if old and old.version == 1 and not rebuild then
    local same = true
    for key, value in pairs(config) do
      if value ~= old.config[key] then
        same = false
        break
      end
    end
    if same then
      if reserve > (old.reserve or 0) then
        for i = #old.jobs, 1, -1 do
          release(old, i)
        end
      end
      old.reserve = reserve
      return
    end
  end
  if old then
    for _, state in ipairs(storage.worlds) do
      colonies.clear(state)
    end
  end
  storage.colony = {
    version = 1,
    config = config,
    reserve = reserve,
    waiting = 0,
    react = config.react,
    jobs = {},
    by_id = {},
    cursor = 1,
  }
end

local function threatened(home, tick)
  return home.raid
    or home.guard
    or home.waiting
    or tick < home.alarm
    or tick < (home.defending or 0)
end

local function occasion(home, tick, opts)
  local hint = home.interest
  if opts.react and hint and not hint.used and tick < hint.expires then
    if tick >= (home.response or 0) then
      return hint
    end
    return
  end
  if not opts.gather then
    return
  end
  if home.welcome then
    if tick - home.welcome.tick <= 2400 then
      return home.welcome
    end
    home.welcome = nil
  end
  home.social = home.social or tick + 240 + home.id * 73 % 960
  if tick >= home.social then
    return { kind = "social" }
  end
end

local function assemble(state, home, tick, event, pool, opts)
  local seed = home.id * 17 + math.floor(tick / D.interval)
  local gathering = not event.intensity or event.kind == "warning" and opts.gather
  local count = gathering and 2 + seed % (opts.size - 1) or math.min(2, event.intensity)
  local reserve = state.options.reserve
  local capacity = math.min(count, opts.limit - #pool.jobs, waiting_limit - waiting(pool))
  local minimum = gathering and 2 or 1
  if capacity < minimum then
    return
  end
  local units = orders.gather(home, state, reserve + capacity - 1, false)
  local available = math.min(capacity, #units - reserve)
  if available < minimum then
    return
  end
  for i = 1, available do
    if pool.by_id[units[1 + (seed + i) % #units].unit_number] then
      return
    end
  end
  local group = {
    kind = event.kind,
    count = available,
    seed = seed,
    point = event.point,
    investigating = not gathering,
  }
  home.circle = group
  pool.waiting = pool.waiting + available
  for i = 1, available do
    local unit = units[1 + (seed + i) % #units]
    local id = unit.unit_number
    local job = {
      state = state,
      team = state.source,
      surface = state.surface,
      unit = unit,
      id = id,
      nest = home.nest,
      home = home.id,
      health = unit.health,
      ambient = true,
      group = group,
      slot = i,
      depart = tick + (i - 1) * 17 + id % 13,
      deadline = tick + trip_ticks,
    }
    pool.jobs[#pool.jobs + 1] = job
    pool.by_id[id] = job
  end
  if event.intensity then
    event.used = true
    home.response = tick + 1080 - opts.level * 120 - event.intensity * 45
  else
    home.welcome = nil
  end
  home.social = tick + 4800 - opts.level * 720 + seed % 1100
end

function colonies.visit(state, home, tick)
  local pool = storage and storage.colony
  local opts = state.options.colony
  if
    not pool
    or not opts
    or not (opts.gather or opts.react)
    or home.circle
    or state.probes == 0
    or #pool.jobs >= opts.limit
    or threatened(home, tick)
    or tick < (home.retry_social or 0)
  then
    return
  end
  local event = occasion(home, tick, opts)
  if event then
    home.retry_social = tick + 240
    assemble(state, home, tick, event, pool, opts)
  end
end

local function destination(job, origin)
  local group = job.group
  local seed = group.seed + job.slot * 3
  local spread = 1 + (seed % 5) * 0.35
  if not group.point then
    local reach = group.kind == "recovery" and 4 or 5 + group.seed % 3
    return D.point(D.point(origin, group.seed, reach), seed, spread)
  end
  local point = group.point
  local distance = math.max(1, math.sqrt(D.distance(origin, point)))
  local reach = 6
  if group.investigating then
    local roles = job.state.catalog.roles
    local role = roles and roles[job.unit.name]
    if role == "heavy" or job.unit.name:sub(1, 9) == "behemoth-" then
      reach = 4
    elseif planning.ranged(job.unit.name, role) then
      reach = math.min(8, math.max(4, distance - 10))
    else
      reach = math.min(13, math.max(5, distance - 4))
    end
  end
  local fraction = reach / distance
  local anchor = {
    x = origin.x + (point.x - origin.x) * fraction,
    y = origin.y + (point.y - origin.y) * fraction,
  }
  return D.point(anchor, seed, spread)
end

local function danger(unit, point)
  local patches = hazards.nearby(unit, point)
  if patches then
    for _, patch in ipairs(patches) do
      if D.distance(patch, point) <= patches.clearance then
        return true
      end
    end
  end
  return false
end

local function landing(job, returning)
  local origin, unit = job.nest.position, job.unit
  local point = returning and D.point(origin, job.id + job.slot, 5 + job.id % 5)
    or destination(job, origin)
  local surface = job.surface
  if not surface.is_chunk_generated({ math.floor(point.x / 32), math.floor(point.y / 32) }) then
    return false
  end
  local goal = surface.find_non_colliding_position(unit.name, point, 2, 0.5)
  if
    not goal or not surface.is_chunk_generated({ math.floor(goal.x / 32), math.floor(goal.y / 32) })
  then
    return false
  end
  if job.state.options.avoid_hazards and danger(unit, goal) then
    return false
  end
  return goal
end

local function approach(job, home, tick, returning)
  local goal = landing(job, returning)
  if goal then
    nav.start(job.state, job, home, goal, returning and "home" or "out", tick, 1)
  end
  job.state.probes = 0
  return not not goal
end

local function review(job, tick)
  local state, unit, group = job.state, job.unit, job.group
  local home = state.homes[job.home]
  if
    not home
    or group.cancelled and not job.escape
    or tick >= job.deadline
    or state.busy[job.id]
    or not job.nest.valid
    or job.nest.force.name ~= job.team
    or job.nest.surface ~= job.surface
    or threatened(home, tick)
    or home.circle ~= group
  then
    return false
  end
  if not unit.valid then
    group.cancelled = true
    return false
  end
  if unit.health < job.health and job.phase ~= "home" then
    group.cancelled = true
    if
      job.goal
      and state.options.avoid_hazards
      and state.probes > 0
      and orders.owns(job)
      and unit.commandable.spawner == job.nest
      and danger(unit, unit.position)
    then
      job.rest, job.escape = nil, true
      return approach(job, home, tick, true)
    end
    return false
  end
  if not job.goal then
    if tick < job.depart or state.probes < 1 then
      return true
    end
    return not orders.blocked(unit, job.nest, state)
      and unit.surface == job.surface
      and approach(job, home, tick, false)
  end
  if not orders.owns(job) or unit.commandable.spawner ~= job.nest then
    return false
  end
  if job.rest then
    if state.probes < 1 then
      return true
    end
    if tick < job.rest then
      if not state.options.avoid_hazards or tick < job.check then
        return true
      end
      job.check = tick + 60
      state.probes = state.probes - 1
      if not danger(unit, unit.position) then
        return true
      end
    end
    job.rest = nil
    return approach(job, home, tick, true)
  end
  if D.distance(unit.position, nav.goal(job)) <= 2 ^ 2 then
    if job.phase == "home" then
      return false
    end
    job.rest = tick + 75 + (job.id * 31) % 100
    job.check = tick + 30
    orders.walk(job, nav.goal(job), "adjust", tick, 0.5)
    return true
  end
  return nav.step(state, job, home, tick)
end

local function due_returns(pool, tick, count)
  local due = 0
  for offset = 0, count - 1 do
    local job = pool.jobs[(pool.cursor + offset - 1) % #pool.jobs + 1]
    if job.rest and tick >= job.rest then
      due = due + 1
    end
  end
  return due
end

function colonies.update(tick, available)
  local pool = storage and storage.colony
  if not pool or #pool.jobs == 0 then
    return
  end
  local count = math.min(review_limit, #pool.jobs)
  local budget = math.min(2, available)
  local due = budget > 0 and due_returns(pool, tick, count) or 0
  local started = false
  waiting(pool)
  for _ = 1, count do
    local index = (pool.cursor - 1) % #pool.jobs + 1
    local job = pool.jobs[index]
    local previous = job.state.probes
    local pending = not job.goal
    local returning = job.rest and tick >= job.rest
    local permit = budget > 0 and (returning or budget > due and not (pending and started))
    job.state.probes = permit and 1 or 0
    local keep = review(job, tick)
    if returning then
      due = due - 1
    end
    if permit and job.state.probes == 0 then
      budget = budget - 1
    end
    job.state.probes = previous
    if pending and job.goal then
      pool.waiting = pool.waiting - 1
      started = true
    end
    if keep then
      pool.cursor = index + 1
    else
      release(pool, index)
      pool.cursor = index
    end
  end
end

return colonies
