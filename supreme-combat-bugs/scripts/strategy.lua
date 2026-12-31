local D = require("scripts.decisions")
local memory = require("scripts.memory")
local planning = require("scripts.planning")
local S = {
  front_radius = 64,
  history_limit = 64,
  min_party = 2,
  guard_ratio = 3,
  breach_range = 9,
  hive_minimum = 6,
  command_nests = 4,
  assembly_gap = 24,
  max_trip = 3600,
  threat_interval = 60,
  profiles = {
    relaxed = { size = 3, minutes = 5, fronts = 1 },
    standard = { size = 4, minutes = 3, fronts = 2 },
    intense = { size = 6, minutes = 2, fronts = 3 },
  },
}

function S.home_id(raid, member)
  return member.source or (member.support and raid.partner) or raid.home
end

function S.limits(settings)
  local preset = S.profiles[settings["scb-raid-pressure"].value]
  return preset
    or {
      size = settings["scb-raid-size"].value,
      minutes = settings["scb-raid-recovery"].value,
      fronts = settings["scb-raid-fronts"].value,
    }
end

function S.expire(fronts, tick)
  for i = #fronts, 1, -1 do
    local front = fronts[i]
    if front.ready and tick >= front.ready + D.report_life then
      table.remove(fronts, i)
    end
  end
end

local function history(fronts, site, seen, tick, level, current)
  local risk = 0
  for _, front in ipairs(fronts) do
    local distance = D.distance(site.point, front.point)
    if front.breach then
      distance = math.min(distance, D.distance(site.point, front.breach))
    end
    if front.diversion then
      distance = math.min(distance, D.distance(site.point, front.diversion))
    end
    if front.gap then
      distance = math.min(distance, D.distance(site.point, front.gap))
    end
    if front.inside then
      distance = math.min(distance, D.distance(site.point, front.inside))
    end
    if front ~= current and distance <= S.front_radius ^ 2 then
      if not front.ready or tick < front.ready or seen <= front.ended then
        return
      end
      if level == 5 and not front.learned and front.setback and distance < 24 ^ 2 then
        risk = risk + 24 * math.max(0, 1 - (tick - front.ready) / D.report_life)
      end
    end
  end
  return risk
end

function S.area_open(fronts, point, tick, current)
  return history(fronts, { point = point }, tick, tick, 1, current) ~= nil
end

local function protection(site, sites, origin)
  local x, y = site.point.x - origin.x, site.point.y - origin.y
  local length = math.max(1, x * x + y * y)
  local turrets, layers, blocked = 0, 0, false
  for _, other in ipairs(sites) do
    local distance = D.distance(site.point, other.point)
    if other.kind == "turret" and distance <= 18 ^ 2 then
      turrets = turrets + 1
    elseif other.kind == "wall" and other ~= site then
      local dx, dy = other.point.x - site.point.x, other.point.y - site.point.y
      local dot = dx * x + dy * y
      if (dx * y - dy * x) ^ 2 < length * 0.64 then
        if dot < 0 and dot > -length then
          blocked = true
        elseif distance <= 3 ^ 2 then
          layers = layers + 1
        end
      end
    end
  end
  return turrets, layers, blocked
end

local priorities = {
  roboport = 34,
  radar = 28,
  generator = 26,
  ["electric-pole"] = 19,
  ["mining-drill"] = 18,
  ["assembling-machine"] = 16,
  furnace = 16,
  boiler = 15,
  accumulator = 14,
  ["solar-panel"] = 12,
}

local function rating(site, report, origin, level, strength, tick, targeting, plan, scaled)
  if not site.health or site.health <= 0 then
    return
  end
  if site.kind == "turret" and (not targeting or strength < 4) then
    return
  end
  if site.extended and not targeting then
    return
  end
  local guns, layers, blocked = protection(site, report.sites, origin)
  if blocked or (not scaled and guns >= 2) or strength < guns * 3.5 then
    return
  end
  local range = math.sqrt(D.distance(site.point, origin))
  local exposure = scaled and math.min(24, guns * 5) or guns * 28
  local travel = scaled and math.min(12, 0.1 * range) or 0.17 * range
  local score = 62 - travel - exposure - math.min(35, site.health / (strength * 6))
  if level >= 2 then
    score = score - (1 - D.confidence(report, tick)) * 26
  end
  score = score + (1 - site.integrity) * 12
  if level >= 3 then
    score = score + (1 - site.integrity) * 10 - (scaled and math.min(10, layers * 4) or layers * 20)
  end
  if plan and targeting and site.kind == "wall" and layers == 0 and guns == 0 then
    score = score + planning.breach(site, report, origin, priorities)
  end
  if targeting and site.kind == "turret" then
    score = score + 22
  elseif targeting and site.kind == "industry" then
    score = score + (priorities[site.type] or 12) + (level >= 4 and 8 or 0)
  elseif level >= 4 and site.kind == "industry" then
    score = score + 24
  end
  return score, layers
end

local function axes(origin, goal)
  local length = math.sqrt(D.distance(origin, goal))
  if length < 1 then
    return
  end
  return (goal.x - origin.x) / length, (goal.y - origin.y) / length
end

function S.flank(origin, objective)
  local goal = objective.point
  local x, y = axes(origin, goal)
  if not x or not objective.observer or D.distance(origin, goal) < 18 ^ 2 then
    return
  end
  local left, right, adjacent = 0, 0, nil
  for _, site in ipairs(objective.sites) do
    local dx, dy = site.point.x - goal.x, site.point.y - goal.y
    local side = x * dy - y * dx
    local depth = x * dx + y * dy
    if math.abs(side) > 0.5 and math.abs(side) <= 12 and math.abs(depth) <= 9 then
      local weight = site.kind == "turret" and 8 or site.kind == "wall" and 1 or 0
      if site.kind == "wall" and dx * dx + dy * dy <= 1.5 then
        if adjacent and side * adjacent.side < 0 then
          return
        end
        adjacent = { x = goal.x - dx, y = goal.y - dy, side = side }
      end
      if side < 0 then
        left = left + weight
      else
        right = right + weight
      end
    end
  end
  if math.abs(left - right) < 2 or math.min(left, right) >= 2 then
    return
  end
  local offset = left > right and 8 or -8
  local direction = offset / 8
  if adjacent and adjacent.side * direction > 0 then
    return
  end
  local edge = adjacent or { x = goal.x - direction * y, y = goal.y + direction * x }
  if D.distance(objective.observer, edge) > D.sight ^ 2 then
    return
  end
  return { x = goal.x - 4 * x - offset * y, y = goal.y - 4 * y + offset * x }
end

local function stronger(best, site, score)
  if not best or best.score ~= score then
    return not best or score > best.score
  end
  local a, b = site.point, best.point
  return a.x < b.x or (a.x == b.x and a.y < b.y)
end

function S.current(report, home, options, tick, verify)
  return report.seen > (home.last_raid or -1)
    and (not report.shared or options.level >= 4 and options.sharing ~= false)
    and D.confidence(report, tick) >= 0.35
    and (not verify or not D.stale(report, options, tick))
end

local function superseded(plan, report, site)
  for _, newer in ipairs(plan.home.reports) do
    if newer.seen > report.seen and S.current(newer, plan.home, plan.options, plan.tick) then
      local observer = newer.observer or newer.kind == "clear" and newer.point
      if observer and D.distance(observer, site.point) <= D.sight ^ 2 then
        return true
      end
    end
  end
end

local function compare(plan, report, site, best)
  if
    not site.health
    or (plan.verify and memory.needs_check(plan.home, plan.options, site.point, report, plan.tick))
    or (plan.focus and site.kind ~= plan.focus)
    or (plan.mark and D.distance(plan.mark, site.point) > D.sight ^ 2)
    or D.distance(plan.origin, site.point) > plan.range
    or superseded(plan, report, site)
  then
    return best
  end
  local history_level = plan.options.adaptive == false and 4 or plan.level
  local risk = history(plan.fronts, site, report.seen, plan.tick, history_level)
  if not risk then
    return best
  end
  local score, layers = rating(
    site,
    report,
    plan.origin,
    plan.level,
    plan.strength,
    plan.tick,
    plan.targeting,
    plan.options.planning,
    plan.options.scale
  )
  if score and plan.options.adaptive then
    local adjustment = memory.bias(plan.home, plan.options, site.point, plan.tick)
    if adjustment > 0 and site.kind == "wall" and site.integrity >= 0.9 then
      adjustment = 0
    end
    score = score + adjustment
  end
  if score and score - risk >= plan.minimum_score and stronger(best, site, score - risk) then
    return {
      kind = site.kind,
      point = site.point,
      score = score - risk,
      health = site.health,
      layers = layers,
      sites = report.sites,
      observer = report.observer,
      partner = report.partner,
      seen = report.seen,
      extended = site.extended,
    }
  end
  return best
end

function S.plan(home, fronts, options, tick, strength, request)
  local plan = {
    minimum_score = D.policy(options, request).minimum_score,
    verify = options.survey and not request,
    focus = request and request.focus,
    mark = request and request.mark,
    home = home,
    options = options,
    origin = home.nest.position,
    range = ((request and request.range or options.distance) + D.sight) ^ 2,
    level = options.level,
    targeting = options.targeting,
    fronts = fronts,
    tick = tick,
    strength = strength,
  }
  local best, latest
  local reports = request and request.report and { request.report } or home.reports
  for i = #reports, 1, -1 do
    local report = reports[i]
    if report.sites and S.current(report, home, options, tick, plan.verify) then
      if plan.level > 3 then
        for _, site in ipairs(report.sites) do
          best = compare(plan, report, site, best)
        end
      elseif not latest or report.seen > latest.seen then
        latest = report
      end
    end
  end
  if latest then
    for _, site in ipairs(latest.sites) do
      best = compare(plan, latest, site, best)
    end
  end
  return best
end

function S.contact(
  objective,
  report,
  point,
  level,
  strength,
  tick,
  fronts,
  current,
  targeting,
  plan,
  scaled
)
  local planned, alternative
  local area = objective.kind == "area"
  local radius = area and D.sight or 6
  for i, site in ipairs(report.sites) do
    local score = rating(site, report, point, level, strength, tick, targeting, plan, scaled)
    local distance = D.distance(site.point, objective.point)
    if distance < 0.01 and site.kind == objective.kind then
      planned = { index = i, score = score or 0 }
    elseif
      (area or level >= 3)
      and (not objective.focus or site.kind == objective.focus)
      and distance <= radius ^ 2
      and score
      and stronger(alternative, site, score)
    then
      if history(fronts, site, report.seen, tick, level, current) then
        alternative = { index = i, point = site.point, score = score }
      end
    end
  end
  if area then
    return alternative and alternative.score >= 20 and alternative.index or nil
  end
  if not planned then
    return
  end
  if alternative and alternative.score >= math.max(20, planned.score + 12) then
    return alternative.index
  end
  if planned.score >= 12 then
    return planned.index
  end
end

function S.redirect(raid, report, point, options, strength, tick, fronts, repaired)
  if not report or not report.observer or not report.sites then
    return
  end
  local best
  for i, site in ipairs(report.sites) do
    if site.kind == "turret" then
      return
    end
    if not repaired and D.distance(site.point, raid.objective.point) < 0.01 then
      return
    end
    if planning.alternative(site, raid.objective, point, repaired) then
      local approach = repaired and planning.approach(raid.members, site, point) or point
      local score = rating(site, report, approach, options.level, strength, tick, true, true)
      if not score and approach ~= point then
        score = rating(site, report, point, options.level, strength, tick, true, true)
      end
      if
        score
        and score >= 24
        and stronger(best, site, score)
        and history(fronts, site, tick, tick, options.level, raid.front)
      then
        best = { point = site.point, score = score, index = i }
      end
    end
  end
  return best and best.index
end

local function followup_score(site, report, point, options, strength, tick)
  local score = rating(
    site,
    report,
    point,
    options.level,
    strength,
    tick,
    options.targeting,
    false,
    report.guns
  )
  if not score or score < 24 then
    return
  end
  if report.guns then
    if site.engaged then
      score = score + 50
    elseif site.type == "roboport" then
      score = score + 24
    elseif site.type == "electric-pole" or site.type == "generator" then
      score = score + 16
    end
    score = score - math.sqrt(D.distance(point, site.point))
  end
  return score
end

function S.inside(raid, report, position, options, strength, tick, fronts, gap, skip)
  local breach = gap or raid.objective.point
  local x, y = axes(raid.nest.position, breach)
  if not x or not report or not report.sites then
    return
  end
  local best
  for i, site in ipairs(report.sites) do
    local candidate = site.kind == "industry" or report.guns and site.kind == "turret"
    if
      candidate
      and i ~= skip
      and D.distance(breach, site.point) <= S.breach_range ^ 2
      and D.distance(position, site.point) <= D.sight ^ 2
    then
      local dx, dy = site.point.x - breach.x, site.point.y - breach.y
      if x * dx + y * dy >= 1 and math.abs(x * dy - y * dx) <= 4 then
        local score = followup_score(site, report, breach, options, strength, tick)
        if
          score
          and stronger(best, site, score)
          and history(fronts, site, tick, tick, options.level, raid.front)
        then
          best = { index = i, score = score, point = site.point }
        end
      end
    end
  end
  return best and best.index
end

function S.heavy_losses(raid)
  return (raid.losses or 0) >= math.max(2, math.ceil(raid.started / 5))
end

function S.review_fight(fight)
  if fight.stalled then
    return "withdraw"
  end
  local fraction = fight.survivors / fight.started
  if fight.ready then
    if S.heavy_losses(fight) and not fight.recent and fight.progress < 0.15 then
      return "withdraw"
    end
    local breaking = fight.recent and fight.progress >= 0.65 and fraction >= 0.5
    if (fraction <= 0.6 and not breaking) or fight.fitness < 0.6 then
      return "withdraw"
    end
    if fight.ready < fight.guns * S.guard_ratio and not fight.assembling then
      return "withdraw"
    end
    return "press"
  end
  if fraction < 0.35 or fight.fitness < 0.35 or fight.guns >= 2 then
    return "withdraw"
  end
  local breach = fight.progress >= 0.65 and fight.recent and fight.guns == 0
  if not breach and (fraction <= 0.6 or fight.fitness < 0.6 or fight.hit and not fight.recent) then
    return "withdraw"
  end
  if fight.guns == 1 and (fight.hit or fraction < 1) then
    return "withdraw"
  end
  return "press"
end

return S
