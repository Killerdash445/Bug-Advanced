local D = require("scripts.decisions")
local intel = require("scripts.intelligence")
local nav = require("scripts.navigation")
local orders = require("scripts.orders")
local S = require("scripts.strategy")
local combat = require("scripts.combat")
local tactics = {}

local assembly_time = 180
local siege_time = 1200
local wave_limit = 2
local retry_delay = 90

local function deploy(state, home, raid, tick, member, radius)
  local point = member.wing and raid.flank or raid.objective.point
  state.busy[member.id] = true
  nav.start(state, member, home, point, "out", tick, radius, raid)
end

local function rally_point(nest, target)
  local p = nest.position
  local distance = math.sqrt(D.distance(p, target))
  if distance < 24 then
    return
  end
  local x = p.x + (target.x - p.x) * 8 / distance
  local y = p.y + (target.y - p.y) * 8 / distance
  if nest.surface.is_chunk_generated({ math.floor(x / 32), math.floor(y / 32) }) then
    return { x = x, y = y }
  end
end

local function breach_leader(raid, options)
  if not (raid.scale and raid.coordinated and options.spacing and options.sieges) then
    return
  end
  if raid.objective.kind ~= "wall" then
    return
  end
  local leader, strongest, weakest = nil, 0, math.huge
  for _, member in ipairs(raid.members) do
    if not member.wing and not member.ranged then
      local health = member.unit.health
      weakest = math.min(weakest, health)
      if health > strongest then
        leader, strongest = member.id, health
      end
    end
  end
  if strongest >= weakest * 2 then
    return leader
  end
end

local function march(state, home, raid, tick)
  raid.rally = nil
  raid.leader = breach_leader(raid, state.options)
  for i, member in ipairs(raid.members) do
    local radius = state.options.level >= 3 and 6 + i % 3 or 7
    if raid.coordinated and member.ranged then
      radius = member.role == "siege" and D.sight - 1 or 9
    elseif raid.leader then
      radius = member.id == raid.leader and 3 or 9
    end
    local base = state.homes[S.home_id(raid, member)] or home
    member.wing = member.wing and state.options.flanking
    deploy(state, base, raid, tick, member, member.wing and 2 or radius)
  end
end

function tactics.launch(state, home, raid, tick)
  local options = state.options
  raid.coordinated = options.coordination
  local goal = raid.objective
  if options.flanking and not raid.partner and (not raid.front.donors or raid.scale) then
    local turn = S.flank(raid.nest.position, goal)
    if
      turn
      and raid.nest.surface.is_chunk_generated({
        math.floor(turn.x / 32),
        math.floor(turn.y / 32),
      })
    then
      raid.flank = turn
    end
  end
  goal.sites, goal.observer = nil, nil
  local wing = 0
  if raid.flank then
    wing = options.coordination and raid.started >= 3 and math.floor(raid.started / 2)
      or raid.started
  end
  local front = raid.coordinated and rally_point(raid.nest, goal.point)
  local posts = {}
  if front then
    posts[raid.home] = front
    for _, member in ipairs(raid.members) do
      local id = S.home_id(raid, member)
      posts[id] = posts[id] or rally_point(member.nest, goal.point)
      if not posts[id] then
        front = nil
        break
      end
    end
  end
  if front then
    raid.rally = tick + assembly_time
  end
  if wing > 0 and state.catalog and state.catalog.adaptive then
    for _, member in ipairs(raid.members) do
      if wing > 0 and member.role == "fast" then
        member.wing = true
        wing = wing - 1
      end
    end
  end
  for _, member in ipairs(raid.members) do
    if not member.wing and wing > 0 then
      member.wing = true
      wing = wing - 1
    end
    if raid.rally then
      state.busy[member.id] = true
      orders.walk(member, posts[S.home_id(raid, member)], "rally", tick, 3, true)
    end
  end
  if not raid.rally then
    march(state, home, raid, tick)
  end
end

local function gathering(raid, tick)
  if not raid.coordinated or tick >= raid.rally or raid.hit_until then
    return false
  end
  if tick < raid.departed + 40 then
    return true
  end
  for _, member in ipairs(raid.members) do
    if D.distance(member.goal, member.unit.position) > 4 ^ 2 then
      return true
    end
  end
  return false
end

function tactics.assemble(state, home, raid, ready, tick, release)
  local options = state.options
  if raid.rally then
    if #raid.members < S.min_party then
      return "withdraw"
    end
    if ready == 0 and gathering(raid, tick) then
      return "wait"
    end
    march(state, home, raid, tick)
  end
  local wing, melee, partner = false, false, false
  local observer, nearest = nil, math.huge
  local needs_front, needs_melee = false, false
  local closing = false
  for index, member in ipairs(raid.members) do
    if member.wing and not options.flanking then
      member.wing = false
      deploy(state, home, raid, tick, member, 7)
    end
    local base = state.homes[S.home_id(raid, member)] or home
    if not nav.step(state, member, base, tick, raid) then
      if raid.scale and #raid.members > S.min_party then
        release(state, raid, index)
        return "wait"
      end
      return "withdraw"
    end
    local p = member.unit.position
    local distance = D.distance(p, raid.objective.point)
    local close = distance <= D.sight ^ 2
    if member.id == raid.leader then
      closing = close and distance > 5 ^ 2
    end
    if member.support then
      partner = partner or close
    elseif member.wing then
      wing = wing or D.distance(p, raid.flank) <= 3 ^ 2
    else
      needs_front = true
      if close and distance < nearest then
        observer, nearest = member, distance
      end
    end
    if not member.ranged then
      needs_melee = true
      melee = melee or close
    end
  end
  if ready == 0 then
    return "wait"
  end
  local split = raid.flank and options.flanking
  local waiting = split and not wing or raid.partner and (not partner or not observer)
  if raid.coordinated then
    waiting = waiting or (needs_front and not observer) or (needs_melee and not melee)
  end
  local exposed = raid.scale and ready < raid.guns * S.guard_ratio
  if options.level >= 3 and (waiting or exposed or ready * 3 < #raid.members * 2) then
    raid.wait_until = raid.wait_until or tick + (raid.scale and 360 or assembly_time)
    return tick < raid.wait_until and "wait" or "withdraw"
  end
  if
    closing
    and options.spacing
    and options.sieges
    and raid.guns == 0
    and raid.scale.guns == 0
    and not raid.hit_until
  then
    raid.form_until = raid.form_until or tick + 60
    if tick < raid.form_until then
      return "wait"
    end
  end
  return "engage", observer
end

function tactics.strike(state, raid, target, site, tick)
  raid.target, raid.objective = target, site
  raid.health, raid.progress, raid.strike = target.health, tick, nil
  raid.gaps, raid.repaired_at = nil, nil
  raid.phase = "attack"
  raid.route = nil
  for _, member in ipairs(raid.members) do
    if not member.joining and not member.returning then
      member.retries, member.retry_at = nil, nil
      member.moves, member.shift, member.until_tick = nil, nil, nil
      member.next_move = member.ranged and tick or tick + 30
      member.holding = nil
    end
  end
  if state.options.positioning then
    combat.position(state, raid, tick)
  end
  for _, member in ipairs(raid.members) do
    if not member.joining and not member.returning and not member.shift then
      orders.attack(member, target, raid.coordinated)
    end
  end
end

function tactics.can_press(raid, options, tick, strength, count, ready)
  return raid.scale
    and options.sieges
    and not raid.legacy
    and not raid.redirected
    and not raid.front.inside
    and raid.front.breach
    and raid.objective.kind == "wall"
    and tick < raid.contact + siege_time
    and tick - raid.progress <= 120
    and count >= S.min_party
    and count * 3 >= raid.started * 2
    and ready * 3 >= count * 2
    and strength >= count * 0.7
    and not S.heavy_losses(raid)
end

function tactics.next_layer(state, raid, lead, tick, strength, count, ready)
  if
    (raid.depth or 0) >= 2
    or not tactics.can_press(raid, state.options, tick, strength, count, ready)
  then
    return false
  end
  local wall, guns = intel.inner_wall(state, raid, lead.unit)
  if
    not wall
    or ready < guns * S.guard_ratio
    or not S.area_open(state.fronts, wall.position, tick, raid.front)
  then
    return false
  end
  local site = { kind = "wall", point = wall.position, health = wall.health }
  raid.depth = (raid.depth or 0) + 1
  raid.deadline = math.min(raid.deadline, raid.contact + siege_time)
  raid.guns, raid.review = guns, tick + S.threat_interval
  tactics.strike(state, raid, wall, site, tick)
  return true
end

function tactics.can_push(raid, options, tick, count, fitness, gap)
  local allowed = gap and options.openings or not gap and options.sieges
  return allowed
    and not raid.legacy
    and not raid.front.inside
    and raid.objective.kind == "wall"
    and (gap or raid.strike and tick - raid.strike <= 120)
    and count >= S.min_party
    and count * 3 >= raid.started * 2
    and fitness >= count * 0.7
    and tick >= (raid.hit_until or 0)
    and tick < raid.contact + siege_time
end

function tactics.push(state, raid, target, site, tick, gap)
  raid.front.gap = gap
  raid.front.inside = site.point
  raid.deadline = math.min(raid.deadline, raid.contact + siege_time)
  tactics.strike(state, raid, target, site, tick)
end

function tactics.wave_size(raid, options, tick, count)
  if
    raid.legacy
    or raid.redirected
    or raid.called
    or raid.repaired_at
    or not options.reinforcements
    or (raid.guns > 0 and not raid.scale)
    or not raid.strike
    or tick - raid.strike > 120
    or count < S.min_party
    or (not raid.scale and tick < (raid.hit_until or 0))
    or raid.front.inside
    or (not raid.scale and raid.objective.kind == "turret")
  then
    return 0
  end
  local limit = raid.scale and options.scale.maximum or options.limits.size
  local slots = math.min(raid.capacity, limit) - raid.committed
  if slots <= 0 then
    return 0
  end
  local elapsed = tick - raid.contact
  local dealt = raid.objective.health - raid.health
  local trip = math.max(60, raid.contact - raid.departed)
  if
    elapsed < 60
    or dealt <= 0
    or tick + trip >= raid.deadline
    or raid.health * elapsed <= dealt * trip
  then
    return 0
  end
  return raid.scale and slots or math.min(slots, wave_limit)
end

function tactics.send(state, home, raid, wave, tick)
  for _, member in ipairs(wave) do
    raid.members[#raid.members + 1] = member
    raid.committed = raid.committed + 1
    member.joining = tick + math.max(360, 2 * (raid.contact - raid.departed) + 180)
    deploy(state, home, raid, tick, member, 6)
  end
end

function tactics.receive(state, home, raid, tick)
  combat.position(state, raid, tick)
  for _, member in ipairs(raid.members) do
    if member.shift then
      combat.resume(member, raid, state.options, tick)
    elseif member.holding and not member.returning and not member.joining then
      member.retry_at = member.retry_at or tick + retry_delay
      if tick >= member.retry_at and (member.retries or 0) < 2 then
        member.retry_at = nil
        member.retries = (member.retries or 0) + 1
        orders.attack(member, raid.target, raid.coordinated)
      end
    elseif member.joining then
      local base = state.homes[S.home_id(raid, member)] or home
      local late = not state.options.reinforcements or tick >= member.joining
      if not late and D.distance(member.unit.position, raid.objective.point) <= D.sight ^ 2 then
        member.joining = nil
        raid.started = raid.started + 1
        orders.attack(member, raid.target, raid.coordinated)
      elseif late or not nav.step(state, member, base, tick, raid) then
        if not state.options.planning and not raid.scale then
          return false
        end
        member.joining, member.returning = nil, tick + D.return_time
        nav.start(state, member, base, member.nest.position, "home", tick, 5, raid)
      end
    end
  end
  return true
end

return tactics
