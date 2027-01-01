local D = require("scripts.decisions")
local factions = require("scripts.factions")
local S = require("scripts.strategy")
local scaling = require("scripts.scaling")
local intel = require("scripts.intelligence")
local orders = require("scripts.orders")
local nav = require("scripts.navigation")
local tactics = require("scripts.tactics")
local memory = require("scripts.memory")
local combat = require("scripts.combat")
local planning = require("scripts.planning")
local raids = {}

local function power(unit, fitness)
  return fitness * math.min(2, math.max(1, math.sqrt(unit.max_health / 50)))
end

local function recruit(home, state, reserve, cap, minimum, scan)
  local available = orders.gather(home, state, reserve, true, scan)
  local limit = math.min(#available - reserve, cap)
  if limit < minimum then
    return nil, nil, limit == minimum - 1
  end
  local roles = state.catalog and state.catalog.adaptive and state.catalog.roles
  if state.options.planning or roles then
    available = planning.rank(available, roles)
  end
  local members, strength = {}, 0
  for _, unit in ipairs(available) do
    local fitness = unit.health / unit.max_health
    if fitness >= 0.8 then
      members[#members + 1] = {
        id = unit.unit_number,
        team = state.source,
        unit = unit,
        surface = unit.surface,
        nest = home.nest,
        fitness = fitness,
        role = roles and roles[unit.name] or nil,
        ranged = planning.ranged(unit.name, roles and roles[unit.name]),
      }
      strength = strength + power(unit, fitness)
      if #members == limit then
        break
      end
    end
  end
  if #members >= minimum then
    return members, strength
  end
end

local function recovering(state, id, tick)
  for _, front in ipairs(state.fronts) do
    if not front.ready or tick < front.ready then
      if front.home == id or front.partner == id then
        return true
      end
      if front.donors then
        for _, donor in ipairs(front.donors) do
          if donor == id then
            return true
          end
        end
      end
    end
  end
end

local function confirmed(peer, home, objective, tick)
  for _, report in ipairs(peer.reports) do
    if
      report.partner == home.id
      and report.seen == objective.seen
      and report.sites == objective.sites
      and D.confidence(report, tick) >= 0.35
    then
      return true
    end
  end
end

local function combine(state, home, objective, members, tick, options, capacity)
  if
    not options.sharing
    or not options.coordination
    or not options.flanking
    or not objective.partner
    or capacity < 3
  then
    return
  end
  local peer = state.homes[objective.partner]
  if
    not peer
    or peer.active
    or peer.raid
    or tick < (peer.defending or 0)
    or tick < peer.alarm
    or tick < (peer.recovery or 0)
    or not peer.nest.valid
    or peer.nest.surface ~= home.nest.surface
    or peer.nest.force ~= home.nest.force
    or objective.seen <= (peer.last_raid or -1)
    or recovering(state, peer.id, tick)
    or not confirmed(peer, home, objective, tick)
  then
    return
  end
  local a, b, goal = home.nest.position, peer.nest.position, objective.point
  local gap = D.distance(a, b)
  local first, second = D.distance(a, goal), D.distance(b, goal)
  if
    gap > D.relay_radius ^ 2
    or second > (options.distance + D.sight) ^ 2
    or math.min(first, second) < 18 ^ 2
    or math.abs(math.sqrt(first) - math.sqrt(second)) > 18
    or first + second - gap > 1.6 * math.sqrt(first * second)
  then
    return
  end
  local size = math.min(capacity, math.max(3, #members))
  local helpers, strength = recruit(peer, state, options.reserve, math.floor(size / 2), 1)
  if not helpers then
    return
  end
  local keep = size - #helpers
  for i = keep + 1, #members do
    strength = strength - power(members[i].unit, members[i].fitness)
  end
  if strength < -0.001 then
    return
  end
  for i, member in ipairs(helpers) do
    member.support = true
    members[keep + i] = member
  end
  peer.raid = true
  return peer.id
end

function raids.ready(home, tick, options, point, automatic)
  if home.active or home.raid or tick < home.alarm or tick < (home.recovery or 0) then
    return false
  end
  if point then
    return true
  end
  for _, report in ipairs(home.reports) do
    if report.sites and S.current(report, home, options, tick, automatic and options.survey) then
      return true
    end
  end
  return false
end

local function nearby(a, b, goal)
  if not goal then
    return D.distance(a, b) <= S.assembly_gap ^ 2
  end
  return D.distance(a, b) <= D.relay_radius ^ 2
    and math.abs(math.sqrt(D.distance(a, goal)) - math.sqrt(D.distance(b, goal)))
      <= S.assembly_gap
end

local function muster(state, home, tick, pool, goal, limit)
  local options = state.options
  local members, donors, strength = {}, {}, 0
  local function collect(source)
    local group = pool[source.id]
    if not group then
      if
        pool.scans >= S.command_nests
        or not raids.ready(source, tick, options, true)
        or recovering(state, source.id, tick)
      then
        return
      end
      pool.scans = pool.scans + 1
      group = recruit(source, state, options.reserve, options.limits.size, 1) or {}
      pool[source.id] = group
    end
    if #group == 0 then
      return
    end
    if source ~= home then
      donors[#donors + 1] = source.id
    end
    for _, member in ipairs(group) do
      member.source = source.id
      members[#members + 1] = member
      strength = strength + power(member.unit, member.fitness)
      if #members == limit then
        break
      end
    end
  end
  collect(home)
  if #members == 0 then
    pool.short = true
    return
  end
  for i = 1, math.min(#pool.nests, S.command_nests) do
    if #members >= limit then
      break
    end
    local other = pool.nests[i].home
    if other ~= home and nearby(home.nest.position, other.nest.position, goal) then
      collect(other)
    end
  end
  if #members >= math.min(S.hive_minimum, options.hive_limit) then
    pool.ready = true
    return members, strength, donors
  end
  pool.short = true
end

local function scaled_party(state, home, objective, tick, request, scan, room)
  local options = state.options
  local plan = scaling.plan(objective, home, options, tick, request)
  plan.room = math.min(plan.wanted, room)
  local function available(other)
    return tick >= (other.defending or 0)
      and raids.ready(other, tick, options, true)
      and not recovering(state, other.id, tick)
  end
  local members, donors =
    scaling.muster(state, home, objective, plan, tick, available, recruit, scan)
  if not members and request then
    state.shortage = {
      wanted = plan.wanted,
      minimum = plan.minimum,
      total = plan.total or 0,
      room = plan.room,
      expires = tick + 3600,
    }
  end
  return members, donors, plan
end

function raids.dispatch(state, home, tick, options, request, pool, scan)
  local point = request and request.point
  local mark = point or request and request.mark
  local policy = D.policy(options, request)
  if
    options.level == 0
    or not options.raids
    or policy.percent == 0
    or #state.raids >= options.limits.fronts
    or #state.fronts >= S.history_limit
    or not raids.ready(home, tick, options, mark, not request)
    or recovering(state, home.id, tick)
    or mark and not S.area_open(state.fronts, mark, tick)
  then
    return false
  end
  local room = scaling.room(options.attacker_limit)
  local capacity = math.min(options.limits.size, room)
  if request and request.size then
    capacity = math.min(capacity, request.size)
  end
  local members, strength, short, donors, scale
  local objective = point and { kind = "area", point = point }
  if options.scale then
    objective = objective
      or S.plan(home, state.fronts, options, tick, options.scale.maximum, request)
    if not objective then
      return false
    end
    members, donors, scale = scaled_party(state, home, objective, tick, request, scan, room)
    capacity = scale.total
    short = scale.total and scale.total > 0
  elseif room < S.min_party then
    return false
  elseif pool then
    local limit = math.min(options.hive_limit, room)
    members, strength, donors = muster(state, home, tick, pool, mark, limit)
    capacity = members and #members
  else
    members, strength, short = recruit(home, state, options.reserve, capacity, S.min_party, scan)
  end
  if not members then
    return false, nil, short
  end
  objective = objective or S.plan(home, state.fronts, options, tick, strength, request)
  if not objective then
    return false
  end
  if
    not scale
    and not pool
    and not point
    and options.reinforcements
    and #members >= 4
    and objective.health >= 140
  then
    local reserve = members[#members]
    local reduced = strength - power(reserve.unit, reserve.fitness)
    local plan = S.plan(home, state.fronts, options, tick, reduced, request)
    if plan and plan.point == objective.point and plan.kind == objective.kind then
      table.remove(members)
      objective = plan
    end
  end
  objective.focus = request and request.focus
  local partner
  if donors then
    for _, id in ipairs(donors) do
      state.homes[id].raid = true
    end
    if #donors == 0 then
      donors = nil
    end
  else
    partner = combine(state, home, objective, members, tick, options, capacity)
  end
  local front = { point = objective.point, home = home.id, partner = partner, donors = donors }
  local raid = {
    home = home.id,
    partner = partner,
    nest = home.nest,
    members = members,
    started = #members,
    committed = #members,
    scale = scale,
    capacity = capacity,
    reserve = options.reserve,
    departed = tick,
    manual = request and true,
    front = front,
    objective = objective,
    phase = "advance",
    deadline = tick + S.max_trip,
    review = tick,
    progress = tick,
    recovery = options.limits.minutes * 3600 * policy.recovery_percent / 100,
  }
  state.fronts[#state.fronts + 1] = front
  state.raids[#state.raids + 1] = raid
  home.raid = true
  tactics.launch(state, home, raid, tick)
  return true, raid.started, nil, donors and #donors + 1
end

function raids.automatic(state, home, tick, scan)
  local sent, _, short = raids.dispatch(state, home, tick, state.options, nil, nil, scan)
  if short and not home.waiting then
    home.waiting = true
    home.due = tick + 120
    return true
  end
  home.waiting = nil
  return sent
end

local function release(state, raid, index)
  local member = table.remove(raid.members, index)
  orders.stop(member)
  state.busy[member.id] = nil
end

local function recover(state, raid, id, tick)
  local home = state.homes[id]
  if home and home.nest.valid then
    home.raid, home.last_raid = nil, tick
    home.due = tick + D.cooldown
    home.protected_until = raid.front.ready
    home.recovery = raid.front.ready
    local colony = state.options.colony
    if colony and colony.gather and not raid.recalled then
      local survivors = raid.returns and raid.returns[id]
      local losses = raid.losses or 0
      if survivors or losses > 0 then
        local heavy = S.heavy_losses(raid)
        home.welcome = { kind = heavy and "recovery" or "return", tick = tick }
      end
    end
    memory.outcome(home, raid, tick, state.options)
  end
end

local function finish(state, index, tick)
  local raid = table.remove(state.raids, index)
  for i = #raid.members, 1, -1 do
    release(state, raid, i)
  end
  local front = raid.front
  front.ended, front.ready = tick, tick + raid.recovery
  front.setback = not raid.complete and not raid.recalled
  front.learned = true
  recover(state, raid, raid.home, tick)
  if raid.partner then
    recover(state, raid, raid.partner, tick)
  end
  if front.donors then
    for _, id in ipairs(front.donors) do
      recover(state, raid, id, tick)
    end
  end
end

function raids.cancel(state, tick, excluded)
  for i = #state.raids, 1, -1 do
    local raid = state.raids[i]
    if not excluded or excluded(raid) then
      raid.recalled = true
      finish(state, i, tick)
    end
  end
end

local function recall(state, raid, member, tick)
  local home = state.homes[S.home_id(raid, member)]
  member.joining, member.shift, member.holding = nil, nil, nil
  nav.start(state, member, home, member.nest.position, "home", tick, 5, raid)
end

local function withdraw(state, raid, tick)
  raid.phase, raid.route, raid.rally = "withdraw", nil, nil
  raid.deadline = tick + D.return_time
  for _, member in ipairs(raid.members) do
    if not member.returning then
      recall(state, raid, member, tick)
    end
  end
end

local function regroup(state, raid, tick)
  for i = #raid.members, 1, -1 do
    local member = raid.members[i]
    local unit, home = member.unit, member.nest.position
    local base = state.homes[S.home_id(raid, member)]
    if D.distance(unit.position, home) <= 7 ^ 2 then
      raid.phase = "regroup"
      raid.returns = raid.returns or {}
      raid.returns[base.id] = true
      if member.report then
        intel.deliver(base, member, tick)
      end
      release(state, raid, i)
    elseif tick >= raid.deadline or member.returning and tick >= member.returning then
      release(state, raid, i)
    elseif not nav.step(state, member, base, tick, raid) then
      if member.retry or state.options.recovery then
        release(state, raid, i)
      else
        member.retry = true
        local rally = unit.surface.find_non_colliding_position(unit.name, home, 8, 1)
        if rally then
          nav.start(state, member, base, rally, "home", tick, 1, raid)
        else
          release(state, raid, i)
        end
      end
    end
  end
  return #raid.members > 0
end

local function retreat(state, raid, member, base, tick)
  if raid.phase ~= "attack" then
    return
  end
  local exhausted = member.holding
    and member.retry_at
    and tick >= member.retry_at
    and (member.retries or 0) >= 2
  if not member.returning and (exhausted or state.options.wounded and member.fitness <= 0.3) then
    member.returning = tick + D.return_time
    recall(state, raid, member, tick)
  end
  if member.returning then
    return D.distance(member.unit.position, base.nest.position) <= 7 ^ 2
      or tick >= member.returning
      or not nav.step(state, member, base, tick, raid)
  end
end

local function headcount(state, raid, tick)
  local strength, nearest, lead, power_sum = 0, math.huge, nil, 0
  local ready, count = 0, 0
  local first, checks = nav.lookouts(state, raid, tick)
  local size = #raid.members
  for i = size, 1, -1 do
    local member = raid.members[i]
    local owned, holding = orders.owns(member)
    local base = state.homes[S.home_id(raid, member)]
    if
      not owned
      or not base
      or not member.nest.valid
      or base.nest ~= member.nest
      or member.nest.force.name ~= (state.source or "enemy")
      or member.nest.surface ~= member.surface
    then
      if not member.unit.valid then
        raid.losses = (raid.losses or 0) + 1
      end
      release(state, raid, i)
    else
      member.holding = holding
      member.lookout = checks and (i - first) % size < checks
      local unit = member.unit
      local fitness = unit.health / unit.max_health
      if fitness < member.fitness then
        raid.hit_until = tick + 120
      end
      member.fitness = fitness
      if retreat(state, raid, member, base, tick) then
        release(state, raid, i)
      elseif not member.joining and not member.returning then
        count = count + 1
        power_sum = power_sum + power(unit, fitness)
        strength = strength + fitness
        local range = D.distance(unit.position, raid.objective.point)
        if range <= D.sight ^ 2 then
          ready = ready + 1
        end
        if range < nearest then
          nearest, lead = range, member
        end
      end
    end
  end
  return lead, strength, nearest, power_sum, ready, count
end

local function redirect(state, raid, lead, report, entities, power_sum, tick, repaired)
  local index = S.redirect(
    raid,
    report,
    lead.unit.position,
    state.options,
    power_sum,
    tick,
    state.fronts,
    repaired
  )
  if not index then
    return false
  end
  local site = report.sites[index]
  raid.redirected, raid.front.diversion = true, site.point
  raid.contact = raid.contact or tick
  raid.deadline = math.min(raid.deadline, raid.contact + 1200)
  tactics.strike(state, raid, entities[index], site, tick)
  if state.options.openings then
    combat.watch(raid, report, entities, tick)
  end
  return true
end

local function engage(state, raid, lead, power_sum, tick, count, strength)
  local report, _, entities =
    intel.observe(lead.unit, tick, state.options.targeting, raid.scale, raid.objective)
  if report and report.kind == "turret" then
    intel.keep(lead, report)
  end
  if not report or not report.sites then
    return false
  end
  local position = lead.unit.position
  local index = S.contact(
    raid.objective,
    report,
    position,
    state.options.level,
    power_sum,
    tick,
    state.fronts,
    raid.front,
    state.options.targeting,
    state.options.planning,
    raid.scale
  )
  if not index then
    return raid.objective.kind ~= "area"
      and not raid.objective.focus
      and planning.redirect(raid, state.options, tick, count, strength)
      and redirect(state, raid, lead, report, entities, power_sum, tick)
  end
  raid.contact = tick
  raid.front.breach = report.sites[index].point
  tactics.strike(state, raid, entities[index], report.sites[index], tick)
  if state.options.openings then
    combat.watch(raid, report, entities, tick)
  end
  return true
end

local function review(state, raid, lead, strength, range, tick, count, ready)
  local options = state.options
  local damage = 0
  if raid.target then
    local target = raid.target
    if
      range > D.sight ^ 2
      or not factions.opponent(state, target.force)
      or target.surface ~= lead.surface
      or not target.destructible
      or D.distance(target.position, raid.objective.point) > 0.01
    then
      return false
    end
    local health = target.health
    if health < raid.health then
      raid.progress, raid.strike = tick, tick
      raid.health = health
    end
    if
      options.abandon
      and options.level >= 3
      and health - raid.health >= raid.objective.health * 0.15
    then
      raid.repaired_at = raid.repaired_at or tick
      if tick - raid.repaired_at >= 90 then
        return false, true
      end
    else
      raid.repaired_at = nil
    end
    damage = 1 - health / raid.objective.health
  end
  if tick >= raid.review then
    if
      raid.entry
      and not combat.open_lane(state.surface, raid.front.breach, raid.entry, raid.objective.point)
    then
      return false
    end
    raid.guns = intel.guns(lead.unit, raid.scale and scaling.gun_limit)
    if raid.guns >= 2 then
      lead.report = intel.observe(lead.unit, tick, options.targeting, raid.scale)
    end
    raid.review = tick + S.threat_interval
  end
  local patience = options.abandon and 240 or D.stall_time
  return S.review_fight({
    started = raid.started,
    ready = raid.scale and ready,
    losses = raid.losses,
    assembling = raid.phase == "advance" and not raid.target,
    survivors = count,
    fitness = strength / count,
    progress = damage,
    recent = raid.strike and tick - raid.strike <= 120,
    hit = tick < (raid.hit_until or 0),
    guns = raid.guns,
    stalled = raid.phase == "attack" and tick - raid.progress >= patience,
  }) == "press"
end

local function guns(raid, lead, tick)
  if raid.review == tick + S.threat_interval and raid.guns ~= nil then
    return raid.guns
  end
  return intel.guns(lead.unit)
end

local function exploit(state, raid, lead, strength, count, power_sum, tick, gap)
  local options = state.options
  if count ~= #raid.members or not tactics.can_push(raid, options, tick, count, strength, gap) then
    return false
  end
  local report, _, entities = intel.observe(lead.unit, tick, options.targeting)
  if not report or #entities >= intel.site_limit or guns(raid, lead, tick) > 0 then
    return false
  end
  if gap then
    for _, site in ipairs(report.sites or {}) do
      if site.kind == "wall" and D.distance(site.point, gap) < 0.5 then
        return false
      end
    end
  end
  local index =
    S.inside(raid, report, lead.unit.position, options, power_sum, tick, state.fronts, gap)
  if not index then
    return false
  end
  tactics.push(state, raid, entities[index], report.sites[index], tick, gap)
  return true
end

local function press_breach(state, raid, lead, strength, count, ready, power_sum, tick)
  if tactics.next_layer(state, raid, lead, tick, strength, count, ready) then
    return true
  end
  local options = state.options
  if not raid.scale or not options.targeting then
    return exploit(state, raid, lead, strength, count, power_sum, tick)
  end
  if not tactics.can_press(raid, options, tick, strength, count, ready) then
    return false
  end
  local report, entities = intel.beyond(lead.unit, tick, ready)
  if not report then
    return false
  end
  local point, first = raid.objective.point, raid.front.breach
  local skip
  for _ = 1, 2 do
    local index =
      S.inside(raid, report, lead.unit.position, options, power_sum, tick, state.fronts, nil, skip)
    if not index then
      return false
    end
    local target, site = entities[index], report.sites[index]
    if
      factions.opponent(state, target.force)
      and combat.open_lane(lead.surface, first, point, site.point)
    then
      raid.entry = point
      raid.guns, raid.review = report.guns, tick + S.threat_interval
      tactics.push(state, raid, target, site, tick)
      return true
    end
    skip = index
  end
  return false
end

local function reinforce(state, home, raid, lead, tick, count)
  local options = state.options
  local size = tactics.wave_size(raid, options, tick, count)
  if size > 0 and raid.scale then
    scaling.wave(raid, state, tick, size, recruit, tactics.send)
  elseif size > 0 then
    size = math.min(size, scaling.room(options.attacker_limit))
    if size == 0 then
      return tactics.receive(state, home, raid, tick)
    end
    raid.called = true
    if guns(raid, lead, tick) > 0 then
      return tactics.receive(state, home, raid, tick)
    end
    local reserve = math.max(raid.reserve, options.reserve)
    local wave = recruit(home, state, reserve, size, 1)
    if wave then
      tactics.send(state, home, raid, wave, tick)
    end
  end
  return tactics.receive(state, home, raid, tick)
end

local function partner_ready(peer, state, tick)
  local options = state.options
  return options.sharing
    and options.flanking
    and options.coordination
    and peer
    and peer.nest.valid
    and peer.nest.force.name == (state.source or "enemy")
    and peer.nest.surface == state.surface
    and tick >= peer.alarm
end

local function donors_ready(state, donors, tick)
  if not state.options.coordination then
    return false
  end
  for _, id in ipairs(donors) do
    local home = state.homes[id]
    if
      not home
      or not home.nest.valid
      or home.nest.force.name ~= (state.source or "enemy")
      or home.nest.surface ~= state.surface
      or tick < home.alarm
    then
      return false
    end
  end
  return true
end

local function advance(state, raid, surface, tick)
  local home = state.homes[raid.home]
  local nest = raid.nest
  local peer = state.homes[raid.partner]
  local lead, strength, range, power_sum, ready, count = headcount(state, raid, tick)
  if #raid.members == 0 then
    return false
  end
  if raid.phase == "withdraw" or raid.phase == "regroup" then
    return regroup(state, raid, tick)
  end
  local options = state.options
  local objective = raid.objective
  raid.coordinated = raid.coordinated and options.coordination
  raid.recalled = raid.recalled
    or not options.raids
    or (raid.scale and not options.scale)
    or not home
    or not nest.valid
    or nest.force.name ~= (state.source or "enemy")
    or nest.surface ~= surface
    or tick < home.alarm
    or (raid.partner and not partner_ready(peer, state, tick))
    or (raid.front.donors and not donors_ready(state, raid.front.donors, tick))
    or (raid.front.gap and not options.openings)
    or (raid.depth and not options.sieges)
    or (raid.entry and not options.targeting)
    or (raid.front.inside and not raid.front.gap and not options.sieges)
    or ((objective.extended or objective.kind == "turret") and not options.targeting)
  local keep = lead and not raid.recalled and tick < raid.deadline
  if keep and raid.target and not raid.target.valid then
    raid.complete = true
    keep = range <= D.sight ^ 2
      and press_breach(state, raid, lead, strength, count, ready, power_sum, tick)
  elseif keep then
    local press, repaired = review(state, raid, lead, strength, range, tick, count, ready)
    if not press then
      keep = false
      if
        repaired
        and raid.objective.kind == "wall"
        and planning.redirect(raid, options, tick, count, strength)
      then
        local report, _, entities = intel.observe(lead.unit, tick, options.targeting)
        keep = redirect(state, raid, lead, report, entities, power_sum, tick, raid.target.health)
      end
    elseif raid.phase == "advance" then
      local decision, observer = tactics.assemble(state, home, raid, ready, tick, release)
      keep = decision == "wait"
        or decision == "engage"
          and engage(state, raid, observer or lead, power_sum, tick, count, strength)
    else
      local gap = options.openings and combat.opening(raid, lead, tick)
      keep = gap and exploit(state, raid, lead, strength, count, power_sum, tick, gap)
        or reinforce(state, home, raid, lead, tick, count)
    end
  else
    keep = false
  end
  if not keep then
    if lead and options.adaptive then
      raid.fallback = lead.unit.position
    end
    withdraw(state, raid, tick)
  end
  return true
end

function raids.update(state, surface, tick)
  if #state.raids == 0 then
    return
  end
  local index = (state.raid_cursor - 1) % #state.raids + 1
  if advance(state, state.raids[index], surface, tick) then
    state.raid_cursor = index + 1
  else
    finish(state, index, tick)
    state.raid_cursor = index
  end
end

return raids
