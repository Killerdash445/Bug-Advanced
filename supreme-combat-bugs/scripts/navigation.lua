local D = require("scripts.decisions")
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

local function sample(state, job, home, tick, party)
  local path, unit = job.path, job.unit
  local cache = party and party.route
  if
    cache
    and tick < cache.expires
    and cache.name == unit.name
    and cache.finish == path.finish
    and D.distance(unit.position, cache.start) < 5 ^ 2
  then
    path.side = cache.side
    return cache.turn
  end
  if state.probes <= 0 then
    return
  end
  state.probes = state.probes - 1
  local turn, side = choose(unit, path, home, tick, state.options)
  path.side = side or path.side
  if party then
    party.route = {
      name = unit.name,
      start = unit.position,
      finish = path.finish,
      turn = turn,
      side = side,
      expires = tick + 90,
    }
  end
  return turn
end

local function walk(job, turn, tick)
  local path = job.path
  path.turn = turn
  path.sample = job.unit.position
  path.inspected = path.sample
  path.check = tick + 90
  orders.walk(job, turn or path.finish, job.phase, tick, turn and 2 or path.radius, path.hold)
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
  end
  return true
end

return nav
