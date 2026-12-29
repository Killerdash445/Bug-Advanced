local D = require("scripts.decisions")
local hazards = require("scripts.hazards")
local orders = require("scripts.orders")
local memory = require("scripts.memory")
local nav = {}

local function open(unit, point)
  local chunk = { math.floor(point.x / 32), math.floor(point.y / 32) }
  return unit.surface.is_chunk_generated(chunk)
    and not unit.surface.entity_prototype_collides(unit.name, point, false)
end

local function danger(point, home, tick, options)
  local penalty = memory.danger(home, options, point, tick)
  for _, report in ipairs(home.reports) do
    if report.kind == "turret" and (not report.shared or options.sharing) then
      local near = 22 - math.sqrt(D.distance(point, report.point))
      penalty = penalty + math.max(0, near) * D.confidence(report, tick)
    end
  end
  return penalty
end

local function offset(p, dx, dy, forward, side)
  return { x = p.x + dx * forward - dy * side, y = p.y + dy * forward + dx * side }
end

local function clear(unit, p, q)
  for i = 1, 3 do
    local point = { x = p.x + (q.x - p.x) * i / 3, y = p.y + (q.y - p.y) * i / 3 }
    if not open(unit, point) then
      return false
    end
  end
  return true
end

local function choose(unit, path, home, tick, options)
  local p, finish = unit.position, path.finish
  local distance = math.sqrt(D.distance(p, finish))
  if distance < path.radius + 2 then
    return
  end
  local dx, dy = (finish.x - p.x) / distance, (finish.y - p.y) / distance
  local forward = math.min(9, distance - path.radius)
  local direct = offset(p, dx, dy, forward, 0)
  local stage = path.attempts
  local best, score
  if stage == 0 and clear(unit, p, direct) then
    score = danger(direct, home, tick, options)
    if score <= 2 then
      return
    end
  end
  local width = stage == 1 and 4 or stage == 2 and 6 or 9
  local sign = path.side or 1
  if stage == 4 then
    sign = -sign
  end
  local side
  for i = 1, 4 do
    local shift = (i % 2 == 1 and sign or -sign) * width
    local ahead = i <= 2 and math.min(forward, stage == 1 and 3 or 6) or 0
    local candidate = offset(p, dx, dy, ahead, shift)
    if clear(unit, p, candidate) then
      local detour = math.sqrt(D.distance(p, candidate))
        + math.sqrt(D.distance(candidate, finish))
        - distance
      local cost = detour + danger(candidate, home, tick, options)
      if shift * sign < 0 and (path.side or stage == 4) then
        cost = cost + 10
      end
      if not score or cost < score then
        best, score, side = candidate, cost, shift > 0 and 1 or -1
      end
    end
  end
  return best, side
end

local route_limit = 4

local function shared_route(routes, job, home, tick)
  local unit, path = job.unit, job.path
  local p, name = unit.position, unit.name
  local report = home.reports[#home.reports]
  for i = #routes, 1, -1 do
    local hint = routes[i]
    if
      tick < hint.expires
      and hint.name == name
      and hint.home == home.id
      and hint.phase == job.phase
      and hint.finish.x == path.finish.x
      and hint.finish.y == path.finish.y
      and hint.report == (report and report.seen)
      and hint.signal == (home.signal and home.signal.seen)
      and (not path.side or hint.side == path.side)
      and D.distance(p, hint.start) < 5 ^ 2
      and (
        path.radius == hint.radius
        or D.distance(p, path.finish) >= (9 + math.max(path.radius, hint.radius)) ^ 2
      )
    then
      return hint
    end
  end
end

local function sample(state, job, home, tick, party)
  local path, unit = job.path, job.unit
  local routes = party and party.route
  if routes and path.attempts == 0 then
    local hint = shared_route(routes, job, home, tick)
    if hint then
      path.side = hint.side
      return hint.turn
    end
  end
  if state.probes <= 0 then
    return
  end
  state.probes = state.probes - 1
  local turn, side = choose(unit, path, home, tick, state.options)
  path.side = side or path.side
  if party and path.attempts == 0 then
    if not routes or routes.name then
      routes = {}
      party.route = routes
    end
    if #routes == route_limit then
      table.remove(routes, 1)
    end
    local report = home.reports[#home.reports]
    routes[#routes + 1] = {
      name = unit.name,
      home = home.id,
      phase = job.phase,
      radius = path.radius,
      start = unit.position,
      finish = path.finish,
      report = report and report.seen,
      signal = home.signal and home.signal.seen,
      turn = turn,
      side = path.side,
      expires = tick + 90,
    }
  end
  return turn
end

local function walk(job, turn, tick, dodge)
  local path = job.path
  path.turn = turn
  path.dodge = dodge and tick + 120
  path.sample = job.unit.position
  path.inspected = path.sample
  path.check = tick + 90
  local radius = dodge and 0.75 or turn and 2 or path.radius
  orders.walk(job, dodge or turn or path.finish, job.phase, tick, radius, path.hold)
end

local function bypass(job, home, tick, options, patches, ahead, radius)
  local unit, p, goal = job.unit, job.unit.position, job.goal
  local length = math.sqrt(D.distance(p, goal))
  local dx, dy = (goal.x - p.x) / length, (goal.y - p.y) / length
  local forward = math.max(0, math.min(5, ahead - 3, length - radius))
  local beyond = math.min(9, ahead + 4, length - radius)
  local sign = job.path.side or 1
  local best, score, side, exit
  for i = 1, 4 do
    local shift = (i % 2 == 1 and sign or -sign) * (i <= 2 and 5 or 7)
    local turn = offset(p, dx, dy, forward, shift)
    local resume = offset(p, dx, dy, beyond, shift)
    if
      not hazards.crossing(patches, p, turn, 0)
      and not hazards.crossing(patches, turn, resume, 0)
      and not hazards.crossing(patches, resume, goal, radius)
      and clear(unit, p, turn)
      and clear(unit, turn, resume)
    then
      local cost = math.abs(shift)
        + danger(turn, home, tick, options)
        + danger(resume, home, tick, options)
      if not score or cost < score then
        best, score, side = turn, cost, shift > 0 and 1 or -1
        exit = resume
      end
    end
  end
  if best then
    job.path.side = side
    job.path.exit = exit
    job.path.dodges = (job.path.dodges or 0) + 1
    walk(job, job.path.turn, tick, best)
  end
end

function nav.lookouts(state, party, tick)
  if not state.options.avoid_hazards or #party.members == 0 then
    return
  end
  local first = party.lookout or 1
  local checks = math.max(1, state.probes - 1)
  if state.probes == 0 or state.probes == 1 and tick % (5 * D.interval) == 0 then
    return first, 0
  end
  party.lookout = (first + checks - 1) % #party.members + 1
  return first, checks
end

local function watch(state, job, home, tick, party)
  local path, unit = job.path, job.unit
  if state.probes <= 0 or (path.dodges or 0) >= 3 then
    return
  end
  if party and job.lookout == false then
    return
  end
  local p = unit.position
  if path.watched then
    local elapsed = tick - path.watched
    if elapsed < 20 or (elapsed < 60 and D.distance(p, path.watch_point) < 3 ^ 2) then
      return
    end
  end
  path.watched, path.watch_point = tick, p
  local safe = party and party.clear_ground
  if safe and safe.tick == tick and safe.name == unit.name and D.distance(p, safe.point) <= 1 then
    return
  end
  state.probes = state.probes - 1
  local patches = hazards.nearby(unit, p)
  if not patches then
    if party then
      party.clear_ground = { tick = tick, name = unit.name, point = p }
    end
    return
  end
  local radius = path.turn and 2 or path.radius
  local ahead = hazards.crossing(patches, p, job.goal, radius)
  if ahead then
    if party then
      party.route = nil
    end
    bypass(job, home, tick, state.options, patches, ahead, radius)
  end
end

local function record(job, point)
  local trail = job.trail
  if not trail then
    job.trail = { point }
  elseif #trail < 16 and D.distance(point, trail[#trail]) >= 8 ^ 2 then
    trail[#trail + 1] = point
  end
end

local function return_turn(state, job, finish)
  local p = job.unit.position
  local distance = D.distance(p, finish)
  if not job.trail or distance < 16 ^ 2 then
    return
  end
  local turn, deviation = nil, 5 ^ 2 * distance
  for _, point in ipairs(job.trail) do
    local cross = (p.x - finish.x) * (point.y - finish.y) - (p.y - finish.y) * (point.x - finish.x)
    if
      cross ^ 2 > deviation
      and D.distance(point, finish) < distance
      and D.distance(point, p) < distance
    then
      turn, deviation = point, cross ^ 2
    end
  end
  if turn and state.probes > 0 then
    state.probes = state.probes - 1
    if open(job.unit, turn) then
      return turn
    end
  end
end

function nav.start(state, job, home, finish, phase, tick, radius, party)
  job.phase = phase
  job.path = { finish = finish, radius = radius, attempts = 0, turns = 0 }
  if party and phase == "home" then
    job.path.hold = true
  end
  local turn
  if state.options and state.options.navigation then
    if phase == "home" then
      turn = return_turn(state, job, finish)
      job.trail = nil
    else
      record(job, job.unit.position)
    end
    turn = turn or sample(state, job, home, tick, party)
  end
  walk(job, turn, tick)
end

function nav.goal(job)
  return job.path and job.path.finish or job.goal
end

local function stalled(job, tick, recovery)
  local path = job.path
  local p = job.unit.position
  local distance = D.distance(p, job.goal)
  if distance + 0.75 * (math.abs(p.x - job.goal.x) + math.abs(p.y - job.goal.y)) < job.best then
    job.progress, job.best = tick, distance
  end
  if not recovery then
    return tick - job.progress >= D.stall_time
  end
  if tick < path.check then
    return false
  end
  local moved = D.distance(p, path.sample) >= 1
  path.sample, path.check = p, tick + 90
  local stuck = job.unit.commandable.moving_state == defines.moving_state.stuck
  local quiet = tick - job.progress
  return quiet >= D.stall_time or (not moved and quiet >= (stuck and 90 or 180))
end

local function repair(state, job, home, tick, party)
  local path = job.path
  if not state.options or not state.options.recovery or path.attempts >= 4 then
    return false
  end
  if state.probes <= 0 then
    path.check = tick + D.interval
    return true
  end
  if party then
    party.route = nil
  end
  path.attempts = path.attempts + 1
  local turn
  if path.attempts == 3 then
    state.probes = state.probes - 1
  else
    turn = sample(state, job, home, tick)
  end
  walk(job, turn, tick)
  return true
end

function nav.step(state, job, home, tick, party)
  if job.phase == "chase" then
    return true
  end
  local opts = state.options or {}
  if not job.path then
    local radius = job.phase == "home" and 5 or party and 7 or 2
    job.path = {
      finish = job.goal,
      radius = radius,
      turns = 0,
      attempts = 0,
      sample = job.unit.position,
      inspected = job.unit.position,
      check = tick + 90,
    }
  end
  local path, p = job.path, job.unit.position
  if path.dodge then
    if opts.avoid_hazards and tick < path.dodge then
      if D.distance(p, job.goal) > 1.5 ^ 2 then
        return true
      end
      if path.exit then
        local exit = path.exit
        path.exit = nil
        walk(job, path.turn, tick, exit)
        return true
      end
    end
    path.exit = nil
    walk(job, path.turn, tick)
    return true
  end
  if D.distance(p, path.finish) <= (path.radius + 1) ^ 2 then
    return true
  end
  if opts.navigation and job.phase == "out" then
    record(job, p)
  end
  if
    path.turn
    and (
      D.distance(p, path.turn) <= 3 ^ 2
      or not opts.navigation and path.attempts == 0
      or not opts.recovery and path.attempts > 0
    )
  then
    walk(job, nil, tick)
  elseif stalled(job, tick, opts.recovery) then
    return repair(state, job, home, tick, party)
  elseif
    not path.turn
    and opts.navigation
    and path.turns < 3
    and path.attempts == 0
    and D.distance(path.inspected, p) >= 9 ^ 2
  then
    path.inspected = p
    local turn = sample(state, job, home, tick, party)
    if turn and D.distance(p, turn) > 3 ^ 2 then
      path.turns = path.turns + 1
      walk(job, turn, tick)
    end
  elseif opts.avoid_hazards then
    watch(state, job, home, tick, party)
  end
  return true
end

return nav
