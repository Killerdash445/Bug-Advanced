local D = require("scripts.decisions")
local factions = require("scripts.factions")
local hive = require("scripts.hive")
local intel = require("scripts.intelligence")
local orders = require("scripts.orders")
local nav = require("scripts.navigation")
local memory = require("scripts.memory")
local requests = require("scripts.requests")
local survey = require("scripts.survey")
local missions = {}

local function recruit(home, state, reserve, guard, scan)
  local units = orders.gather(home, state, reserve, false, scan)
  if #units > reserve then
    local list = state.catalog
    if list and list.adaptive then
      local best, score
      for _, unit in ipairs(units) do
        local role = list.roles[unit.name]
        local preferred = guard and "heavy" or "fast"
        local value = (role == preferred and 3 or 0) + unit.health / unit.max_health
        if unit.unit_number == home.last or unit.health < unit.max_health * 0.8 then
          value = value - 5
        end
        if
          not best
          or value > score
          or (score == value and unit.unit_number < best.unit_number)
        then
          best, score = unit, value
        end
      end
      return best
    end
    if units[1].unit_number == home.last and units[2] then
      return units[2]
    end
    return units[1]
  end
end

local function send_home(state, job, home, tick)
  nav.start(state, job, home, home.nest.position, "home", tick, 5)
  job.deadline = tick + D.return_time
end

local function visit(state, job, home, point, tick)
  local unit = job.unit
  local target = unit.surface.find_non_colliding_position(unit.name, point, 4, 1)
  if not target then
    return false
  end
  nav.start(state, job, home, target, "out", tick, 2)
  return true
end

function missions.range(options, patrol)
  local radius = patrol and options.radius or options.distance
  return options.level == 1 and math.min(radius, 32) or radius
end

local function bearing_to(origin, point)
  local best, nearest = 0, math.huge
  for i = 0, 7 do
    local distance = D.distance(D.point(origin, i, 1), point)
    if distance < nearest then
      best, nearest = i, distance
    end
  end
  return best
end

function missions.dispatch(state, home, tick, options, request, scan)
  local patrol = not request and options.patrol and (home.patrol_next or not options.scout)
  local radius = request and request.range or missions.range(options, patrol)
  local point, bearing, lead
  if request then
    point = request.point
    bearing = bearing_to(home.nest.position, point)
  else
    if not patrol and options.survey then
      point, lead = survey.destination(state, home, tick)
      if point then
        bearing = bearing_to(home.nest.position, point)
      end
    end
    local awake, samples
    if
      tick >= home.alarm
      and tick >= (home.contact_until or 0)
      and not (point and lead == home.signal)
    then
      awake, samples = intel.pollution(home, radius, D.policy(options).pollution)
      if not awake then
        return
      end
    end
    if not point then
      lead = nil
      point, bearing = intel.route(home, patrol, radius, tick, options, state, samples)
    end
    if not point then
      return
    end
  end
  local unit = recruit(home, state, options.reserve, false, scan)
  if not unit then
    return
  end
  local job = {
    unit = unit,
    team = state.source,
    id = unit.unit_number,
    home = home.id,
    nest = home.nest,
    surface = unit.surface,
    bearing = bearing,
    manual = request,
    sector = not patrol and point or nil,
    starting_health = unit.health,
    role = patrol and "patrol" or "scout",
    radius = radius,
    leg = 1,
    deadline = tick + (patrol and 2400 or 1800),
  }
  if not visit(state, job, home, point, tick) then
    if not request then
      home.failed, home.retry_at = bearing % 8, tick + D.cooldown
      home.bearing = (bearing + 1) % 8
    end
    return
  end
  if lead then
    lead.checked = true
    job.verify = lead.point
    job.regional = lead == home.signal
    job.relayed = lead.shared
  end
  home.last, home.active = job.id, job.id
  home.bearing = (bearing + 2) % 8
  home.patrol_next = not patrol
  state.jobs[#state.jobs + 1] = job
  state.busy[job.id] = true
  return true
end

local function can_help(home, tick)
  return not home.active
    and not home.raid
    and tick >= (home.defending or 0)
    and tick >= home.alarm
    and tick >= (home.recovery or 0)
    and tick >= (home.help_after or 0)
end

function missions.assist(state, defended, tick)
  local options = state.options
  local nest = defended.nest
  if
    not nest.valid
    or nest.force.name ~= (state.source or "enemy")
    or nest.surface ~= state.surface
    or tick >= defended.alarm
    or defended.guard
    or tick < (defended.request_after or 0)
    or #state.jobs >= options.cap
  then
    return
  end
  defended.request_after = tick + 600
  local home, unit
  local peers = hive.neighbours(state, defended, can_help, tick)
  for _, peer in ipairs(peers) do
    local candidate = recruit(peer, state, options.reserve, true)
    if candidate and candidate.health >= candidate.max_health * 0.8 then
      home, unit = peer, candidate
      break
    end
  end
  if not unit then
    return
  end
  local job = {
    id = unit.unit_number,
    team = state.source,
    unit = unit,
    surface = unit.surface,
    nest = home.nest,
    home = home.id,
    role = "patrol",
    guard = defended.id,
    radius = D.relay_radius + D.sight,
    deadline = math.min(defended.alarm, tick + 1200),
  }
  nav.start(state, job, home, defended.nest.position, "out", tick, 6)
  state.jobs[#state.jobs + 1] = job
  state.busy[job.id] = true
  home.active, home.last = job.id, job.id
  home.help_after = tick + D.cooldown
  if options.hive and peers[2] then
    local backup = peers[1] == home and peers[2] or peers[1]
    backup.defending = defended.alarm
  end
  defended.request_after = tick + D.cooldown
  defended.guard = job.id
end

function missions.release(state, index, tick)
  local job = state.jobs[index]
  orders.stop(job)
  local home = state.homes[job.home]
  local defended = state.homes[job.guard]
  if defended and defended.guard == job.id then
    defended.guard = nil
  end
  if home then
    memory.recon(home, job, state.options, tick)
    home.active = nil
    local routine = job.returned and not job.stalled and not job.guard and not job.manual
    home.due = tick + (routine and D.policy(state.options).recon_wait or D.cooldown)
    if not job.guard and (not job.unit.valid or job.stalled) then
      home.failed, home.retry_at = job.bearing % 8, tick + D.cooldown * 3
    end
  end
  state.busy[job.id] = nil
  table.remove(state.jobs, index)
end

local function handoff(state, job, point, tick)
  local choice, best
  for _, peer in ipairs(state.jobs) do
    if
      peer ~= job
      and peer.role == "patrol"
      and peer.phase == "out"
      and not peer.guard
      and not peer.assist
      and not peer.received
      and orders.owns(peer)
      and peer.unit.surface == job.unit.surface
    then
      local peer_home = state.homes[peer.home]
      local nest = peer_home and peer_home.nest
      local range = D.distance(peer.unit.position, point)
      if
        nest
        and nest.valid
        and range <= D.handoff_radius ^ 2
        and (not best or range < best)
        and D.pursuit_allowed(nest.position, point, peer.radius, tick, peer.deadline)
      then
        choice, best = peer, range
      end
    end
  end
  if choice then
    choice.assist = { point = point, expires = tick + D.chase_time }
  end
end

local function pursue(job, target, tick)
  job.contact = target.position
  orders.attack(job, target)
  job.deadline = math.min(job.deadline, tick + D.chase_time)
end

local function patrol(state, job, home, contact, target, tick)
  local anchor = home.nest.position
  if state.options and state.options.level == 1 then
    if contact or D.distance(job.unit.position, nav.goal(job)) <= 3 ^ 2 then
      send_home(state, job, home, tick)
    end
    return
  end
  if contact and contact.kind == "intruder" then
    if not job.received and not job.assist then
      handoff(state, job, contact.point, tick)
    end
    if D.pursuit_allowed(anchor, contact.point, job.radius, tick, job.deadline) then
      pursue(job, target, tick)
    else
      send_home(state, job, home, tick)
    end
    return
  end
  if job.assist then
    local signal = job.assist
    job.assist, job.received = nil, true
    if tick < signal.expires and visit(state, job, home, signal.point, tick) then
      job.leg = 3
      return
    end
  end
  if D.distance(job.unit.position, nav.goal(job)) <= 3 ^ 2 then
    if job.leg < 3 then
      job.leg = job.leg + 1
      local heading = job.bearing + job.leg - 1
      local next_point = D.point(anchor, heading, job.radius)
      local chunk = { math.floor(next_point.x / 32), math.floor(next_point.y / 32) }
      if
        job.unit.surface.is_chunk_generated(chunk) and visit(state, job, home, next_point, tick)
      then
        return
      end
    end
    send_home(state, job, home, tick)
  end
end

local function lured(job, point, options)
  return options.disengage and job.contact and D.distance(job.contact, point) > 6 ^ 2
end

local function guard(state, job, home, tick, options)
  local ally = state.homes[job.guard]
  local nest = ally and ally.nest
  if
    not options.assistance
    or tick < home.alarm
    or not nest
    or not nest.valid
    or tick >= ally.alarm
    or nest.force ~= home.nest.force
    or nest.surface ~= job.surface
    or job.unit.health < job.unit.max_health * 0.8
  then
    send_home(state, job, home, tick)
    return
  end
  local position = job.unit.position
  if job.phase == "chase" then
    local target = job.target
    if
      not target.valid
      or not factions.opponent(state, target.force)
      or target.surface ~= job.surface
      or lured(job, target.position, options)
      or D.distance(target.position, nest.position) > D.sight ^ 2
      or D.distance(target.position, position) > D.sight ^ 2
      or orders.resting(job.unit.commandable, job.nest)
    then
      send_home(state, job, home, tick)
    end
    return
  end
  if D.distance(position, nest.position) > D.sight ^ 2 then
    return
  end
  job.deadline = math.min(job.deadline, tick + 600)
  local contact, target = intel.observe(job.unit, tick, options.targeting)
  if contact then
    intel.keep(job, contact)
    if contact.kind == "turret" then
      send_home(state, job, home, tick)
    elseif
      contact.kind == "intruder" and D.distance(contact.point, nest.position) <= D.sight ^ 2
    then
      pursue(job, target, tick)
    end
  end
end

local function sweep(state, job, home, contact, tick, options)
  local origin, p = home.nest.position, job.unit.position
  local distance = math.sqrt(D.distance(origin, p))
  if distance < 10 or tick + 120 >= job.deadline or not state.probes or state.probes <= 0 then
    return false
  end
  local x, y = (p.x - origin.x) / distance, (p.y - origin.y) / distance
  local point, along = survey.edge(job, contact, x, y, options)
  if not point then
    if job.sweeping or job.perimeter or job.verify and not contact then
      return false
    end
    local side = job.id % 2 == 0 and 7 or -7
    point = { x = p.x - x - side * y, y = p.y - y + side * x }
  end
  if
    options.survey
    and not job.manual
    and (
      D.distance(origin, point) > (job.radius + 2) ^ 2
      or memory.danger(home, options, point, tick) > 4
    )
  then
    return false
  end
  if not job.surface.is_chunk_generated({ math.floor(point.x / 32), math.floor(point.y / 32) }) then
    return false
  end
  state.probes = state.probes - 1
  if not visit(state, job, home, point, tick) then
    return false
  end
  if along then
    job.first = job.first or job.report
    job.perimeter = along
    job.leg = (job.leg or 1) + 1
  end
  job.sweeping = true
  job.deadline = math.min(job.deadline, tick + (along and 360 or 240))
  return true
end

local function scout(state, job, home, contact, tick, options)
  local p = job.unit.position
  local arrived = D.distance(p, nav.goal(job)) <= 3 ^ 2
  if job.starting_health and job.unit.health < job.starting_health then
    send_home(state, job, home, tick)
    return
  end
  if options.scale and not arrived and contact and contact.kind == "wall" then
    local point = job.manual and job.manual.point or contact.point
    if D.distance(p, point) > 8 ^ 2 and D.distance(p, contact.point) > 6 ^ 2 then
      return
    end
  end
  if
    not arrived
    and (not contact or job.sweeping or job.verify and D.distance(job.verify, p) > D.sight ^ 2)
  then
    return
  end
  if not contact and not job.report then
    intel.keep(job, { kind = "clear", point = p, seen = tick })
  end
  local more = not job.sweeping or job.perimeter and job.leg < 3
  if options.level >= 2 and more and sweep(state, job, home, contact, tick, options) then
    return
  end
  send_home(state, job, home, tick)
end

function missions.step(state, job, tick, options)
  local home = state.homes[job.home]
  if
    not home
    or not home.nest.valid
    or home.nest.force.name ~= (state.source or "enemy")
    or not orders.owns(job)
  then
    return false
  end
  local unit, nest = job.unit, home.nest
  if unit.surface ~= nest.surface or (state.surface and unit.surface ~= state.surface) then
    return false
  end
  local request = job.manual
  if
    request
    and (
      job.recalled
      or request.scaled and not options.scale
      or not options.scout
      or request.chain and not options.raids
      or not requests.authorised(request, job.surface)
    )
  then
    job.recalled, job.report = true, nil
    if job.phase ~= "home" then
      send_home(state, job, home, tick)
    end
  end
  if job.phase == "home" and D.distance(unit.position, nest.position) <= 6 ^ 2 then
    job.returned = true
    if job.role == "scout" and not job.recalled and options.colony and options.colony.gather then
      home.welcome = { kind = "scout", tick = tick, point = unit.position }
    end
    if not request or not request.chain then
      intel.deliver(home, job, tick)
    end
    return false
  end
  local expired = tick >= job.deadline
  if job.phase == "home" then
    return not expired and nav.step(state, job, home, tick)
  end
  if
    ((job.perimeter or job.verify) and not options.survey)
    or (job.regional and not options.hive)
    or (job.relayed and not options.sharing)
  then
    send_home(state, job, home, tick)
    return true
  end
  if
    expired
    or not options[job.role]
    or D.distance(unit.position, nest.position) > (job.radius + 8) ^ 2
    or not nav.step(state, job, home, tick)
  then
    job.stalled = options[job.role] and job.phase == "out"
    send_home(state, job, home, tick)
    return true
  end
  if job.guard then
    guard(state, job, home, tick, options)
    return true
  end
  if job.phase == "chase" then
    local target = job.target
    if
      options.level == 1
      or not target.valid
      or orders.resting(unit.commandable, job.nest)
      or not factions.opponent(state, target.force)
      or target.surface ~= unit.surface
      or lured(job, target.position, options)
      or D.distance(unit.position, target.position) > D.sight ^ 2
      or not D.pursuit_allowed(nest.position, target.position, job.radius, tick, job.deadline)
    then
      send_home(state, job, home, tick)
    end
    return true
  end
  if tick >= (job.check_alert or 0) then
    intel.alert(state, job, tick)
    job.check_alert = tick + 60
  end
  local contact, target = intel.observe(unit, tick, options.targeting, options.scale)
  if contact then
    intel.keep(job, contact)
  end
  if unit.health < unit.max_health * 0.8 or (contact and contact.kind == "turret") then
    send_home(state, job, home, tick)
  elseif job.role == "patrol" then
    patrol(state, job, home, contact, target, tick)
  else
    scout(state, job, home, contact, tick, options)
  end
  return true
end

return missions
