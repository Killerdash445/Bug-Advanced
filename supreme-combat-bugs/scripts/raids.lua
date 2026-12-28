local D = require("scripts.decisions")
local S = require("scripts.strategy")
local intel = require("scripts.intelligence")
local orders = require("scripts.orders")
local nav = require("scripts.navigation")
local tactics = require("scripts.tactics")
local memory = require("scripts.memory")
local raids = {}

local function power(unit, fitness)
  return fitness * math.min(2, math.max(1, math.sqrt(unit.max_health / 50)))
end

local function recruit(home, state, reserve, cap, minimum)
  local available = orders.gather(home, state, reserve, true)
  local limit = math.min(#available - reserve, cap)
  if limit < minimum then
    return
  end
  local members, strength = {}, 0
  for _, unit in ipairs(available) do
    local fitness = unit.health / unit.max_health
    if fitness >= 0.8 then
      members[#members + 1] = {
        id = unit.unit_number,
        unit = unit,
        surface = unit.surface,
        nest = home.nest,
        fitness = fitness,
        ranged = unit.name and unit.name:sub(-8) == "-spitter",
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
    if (front.home == id or front.partner == id) and (not front.ready or tick < front.ready) then
      return true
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

local function combine(state, home, objective, members, tick, options)
  if
    not options.sharing
    or not options.coordination
    or not options.flanking
    or not objective.partner
    or options.limits.size < 3
  then
    return
  end
  local peer = state.homes[objective.partner]
  if
    not peer
    or peer.active
    or peer.raid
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
  local size = math.min(options.limits.size, math.max(3, #members))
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

function raids.dispatch(state, home, tick, options)
  if
    options.level == 0
    or not options.raids
    or home.active
    or home.raid
    or #home.reports == 0
    or tick < home.alarm
    or tick < (home.recovery or 0)
    or #state.raids >= options.limits.fronts
    or #state.fronts >= S.history_limit
  then
    return false
  end
  local known = false
  for _, report in ipairs(home.reports) do
    if report.sites and report.seen > (home.last_raid or -1) then
      known = true
      break
    end
  end
  if not known then
    return false
  end
  if recovering(state, home.id, tick) then
    return false
  end
  local members, strength = recruit(home, state, options.reserve, options.limits.size, S.min_party)
  if not members then
    return false
  end
  local objective = S.plan(home, state.fronts, options, tick, strength)
  if not objective then
    return false
  end
  if options.reinforcements and #members >= 4 and objective.health >= 140 then
    local reserve = members[#members]
    local reduced = strength - power(reserve.unit, reserve.fitness)
    local plan = S.plan(home, state.fronts, options, tick, reduced)
    if plan and plan.point == objective.point and plan.kind == objective.kind then
      table.remove(members)
      objective = plan
    end
  end
  local partner = combine(state, home, objective, members, tick, options)
  local front = { point = objective.point, home = home.id, partner = partner }
  local raid = {
    home = home.id,
    partner = partner,
    nest = home.nest,
    members = members,
    started = #members,
    committed = #members,
    capacity = options.limits.size,
    reserve = options.reserve,
    departed = tick,
    front = front,
    objective = objective,
    phase = "advance",
    deadline = tick + S.max_trip,
    review = tick,
    progress = tick,
    recovery = options.limits.minutes * 3600,
  }
  state.fronts[#state.fronts + 1] = front
  state.raids[#state.raids + 1] = raid
  home.raid = true
  tactics.launch(state, home, raid, tick)
  return true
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
end

function raids.cancel(state, tick)
  for i = #state.raids, 1, -1 do
    state.raids[i].recalled = true
    finish(state, i, tick)
  end
end

local function withdraw(state, raid, tick)
  raid.phase, raid.route = "withdraw", nil
  raid.deadline = tick + D.return_time
  for _, member in ipairs(raid.members) do
    member.joining = nil
    local home = state.homes[member.support and raid.partner or raid.home]
    nav.start(state, member, home, member.nest.position, "home", tick, 5, raid)
  end
end

local function regroup(state, raid, tick)
  for i = #raid.members, 1, -1 do
    local member = raid.members[i]
    local unit, home = member.unit, member.nest.position
    local base = state.homes[member.support and raid.partner or raid.home]
    if D.distance(unit.position, home) <= 7 ^ 2 then
      raid.phase = "regroup"
      raid.returns = raid.returns or {}
      raid.returns[base.id] = true
      if member.report then
        intel.deliver(base, member, tick)
      end
      release(state, raid, i)
    elseif tick >= raid.deadline then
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

local function headcount(state, raid, tick)
  local strength, nearest, lead, power_sum = 0, math.huge, nil, 0
  local ready, count = 0, 0
  for i = #raid.members, 1, -1 do
    local member = raid.members[i]
    local owned, holding = orders.owns(member)
    local base = state.homes[member.support and raid.partner or raid.home]
    if
      not owned
      or not base
      or not member.nest.valid
      or base.nest ~= member.nest
      or member.nest.force.name ~= "enemy"
      or member.nest.surface ~= member.surface
    then
      if not member.unit.valid then
        raid.losses = (raid.losses or 0) + 1
      end
      release(state, raid, i)
    else
      member.holding = holding
      local unit = member.unit
      local fitness = unit.health / unit.max_health
      if fitness < member.fitness then
        raid.hit_until = tick + 120
      end
      member.fitness = fitness
      if not member.joining then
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

local function engage(state, raid, lead, strength, tick)
  local report, _, entities = intel.observe(lead.unit, tick, state.options.targeting)
  if not report or not report.sites then
    return false
  end
  local position = lead.unit.position
  local index = S.contact(
    raid.objective,
    report,
    position,
    state.options.level,
    strength,
    tick,
    state.fronts,
    raid.front,
    state.options.targeting
  )
  if not index then
    return false
  end
  raid.contact = tick
  raid.front.breach = report.sites[index].point
  tactics.strike(raid, entities[index], report.sites[index], tick)
  return true
end

local function review(raid, lead, strength, range, tick, count)
  local damage = 0
  if raid.target then
    local target = raid.target
    if
      range > D.sight ^ 2
      or target.force.name ~= "player"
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
    damage = 1 - health / raid.objective.health
  end
  if tick >= raid.review then
    raid.guns = intel.guns(lead.unit)
    if raid.guns >= 2 then
      lead.report = intel.observe(lead.unit, tick)
    end
    raid.review = tick + S.threat_interval
  end
  return S.review_fight({
    started = raid.started,
    survivors = count,
    fitness = strength / count,
    progress = damage,
    recent = raid.strike and tick - raid.strike <= 120,
    hit = tick < (raid.hit_until or 0),
    guns = raid.guns,
    stalled = raid.phase == "attack" and tick - raid.progress >= D.stall_time,
  }) == "press"
end

local function exploit(state, raid, lead, strength, count, power_sum, tick)
  local options = state.options
  if count ~= #raid.members or not tactics.can_push(raid, options, tick, count, strength) then
    return false
  end
  local report, _, entities = intel.observe(lead.unit, tick, options.targeting)
  if not report or #entities >= intel.site_limit or intel.guns(lead.unit) > 0 then
    return false
  end
  local index = S.inside(raid, report, lead.unit.position, options, power_sum, tick, state.fronts)
  if not index then
    return false
  end
  tactics.push(raid, entities[index], report.sites[index], tick)
  return true
end

local function reinforce(state, home, raid, lead, tick, count)
  local options = state.options
  local size = tactics.wave_size(raid, options, tick, count)
  if size > 0 then
    raid.called = true
    if intel.guns(lead.unit) > 0 then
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

local function partner_ready(peer, options, surface, tick)
  return options.sharing
    and options.flanking
    and options.coordination
    and peer
    and peer.nest.valid
    and peer.nest.force.name == "enemy"
    and peer.nest.surface == surface
    and tick >= peer.alarm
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
  raid.recalled = not options.raids
    or not home
    or not nest.valid
    or nest.force.name ~= "enemy"
    or nest.surface ~= surface
    or tick < home.alarm
    or (raid.partner and not partner_ready(peer, options, surface, tick))
    or (raid.front.inside and not options.sieges)
    or ((objective.extended or objective.kind == "turret") and not options.targeting)
  local keep = lead and not raid.recalled and tick < raid.deadline
  if keep and raid.target and not raid.target.valid then
    raid.complete = true
    keep = range <= D.sight ^ 2 and exploit(state, raid, lead, strength, count, power_sum, tick)
  elseif keep and review(raid, lead, strength, range, tick, count) then
    if raid.phase == "advance" then
      local decision, observer = tactics.assemble(state, home, raid, ready, tick)
      keep = decision == "wait"
        or decision == "engage" and engage(state, raid, observer or lead, power_sum, tick)
    else
      keep = reinforce(state, home, raid, lead, tick, count)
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
  if tick % 60 == 0 then
    S.expire(state.fronts, tick)
  end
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
