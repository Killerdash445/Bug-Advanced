local D = require("scripts.decisions")
local factions = require("scripts.factions")
local hive = require("scripts.hive")
local memory = require("scripts.memory")
local signals = require("scripts.signals")
local scaling = require("scripts.scaling")
local S = require("scripts.strategy")
local intel = { site_limit = 20 }

local kinds = {
  ["ammo-turret"] = "turret",
  ["electric-turret"] = "turret",
  ["fluid-turret"] = "turret",
  turret = "turret",
  character = "intruder",
  car = "intruder",
  ["spider-vehicle"] = "intruder",
  wall = "wall",
  gate = "wall",
  ["mining-drill"] = "industry",
  ["assembling-machine"] = "industry",
  furnace = "industry",
  radar = "industry",
}
local types = {}
for name in pairs(kinds) do
  types[#types + 1] = name
end
table.sort(types)

local strategic_types, extended = {}, {}
for i, name in ipairs(types) do
  strategic_types[i] = name
end
local infrastructure = {
  "electric-pole",
  "generator",
  "solar-panel",
  "boiler",
  "accumulator",
  "roboport",
}
for _, name in ipairs(infrastructure) do
  kinds[name] = "industry"
  extended[name] = true
  strategic_types[#strategic_types + 1] = name
end
local priority = { turret = 4, intruder = 3, industry = 2, wall = 1, clear = 0 }

local function with_nests(list)
  local result = { table.unpack(list) }
  result[#result + 1] = "unit-spawner"
  return result
end

local basic_rivals, strategic_rivals = with_nests(types), with_nests(strategic_types)
kinds["unit-spawner"] = "industry"
local facilities = {}
for _, name in ipairs(strategic_types) do
  if kinds[name] == "industry" then
    facilities[#facilities + 1] = name
  end
end
local rival_facilities = with_nests(facilities)

local defenses = { "ammo-turret", "electric-turret", "fluid-turret", "turret" }

local function turret_filter(unit, limit)
  local rule = factions.for_unit(unit)
  return {
    position = unit.position,
    radius = D.sight,
    force = rule and rule.targets or "player",
    type = defenses,
    limit = limit,
  }
end

local function turrets(unit, limit)
  return unit.surface.find_entities_filtered(turret_filter(unit, limit))
end

function intel.guns(unit, limit)
  return unit.surface.count_entities_filtered(turret_filter(unit, limit or 2))
end

local barriers = { "wall", "gate" }
local barrier_limit = 6

local function barriers_near(surface, position, force)
  return surface.find_entities_filtered({
    position = position,
    radius = 1.1,
    type = barriers,
    force = force,
    limit = barrier_limit,
  })
end

function intel.inner_wall(state, raid, unit)
  local point, nest = raid.front.breach, raid.nest.position
  local dx, dy = point.x - nest.x, point.y - nest.y
  if math.abs(dx) > math.abs(dy) then
    dx, dy = dx > 0 and 1 or -1, 0
  elseif math.abs(dy) > math.abs(dx) then
    dx, dy = 0, dy > 0 and 1 or -1
  else
    return
  end
  local centre = { x = point.x + dx, y = point.y + dy }
  local next_point = raid.depth and { x = centre.x + dx, y = centre.y + dy } or centre
  if D.distance(next_point, unit.position) > D.sight ^ 2 then
    return
  end
  local walls = barriers_near(unit.surface, centre)
  if #walls == barrier_limit then
    return
  end
  local target
  for _, wall in ipairs(walls) do
    local p = wall.position
    if D.distance(p, point) < 0.5 or raid.depth and D.distance(p, centre) < 0.5 then
      return
    end
    if D.distance(p, next_point) < 0.01 then
      target = wall
    end
  end
  if
    target
    and target.destructible
    and target.health > 0
    and factions.opponent(state, target.force)
  then
    return target, intel.guns(unit, scaling.gun_limit)
  end
end

local function include_defences(unit, entities, goal, force)
  local combined = turrets(unit, scaling.gun_limit)
  local guns = #combined
  local check = goal
    and goal.kind == "wall"
    and D.distance(unit.position, goal.point) <= D.sight ^ 2
  for _, entity in ipairs(entities) do
    if #combined >= intel.site_limit then
      break
    end
    if kinds[entity.type] ~= "turret" then
      combined[#combined + 1] = entity
      if
        check
        and kinds[entity.type] == "wall"
        and D.distance(entity.position, goal.point) < 0.01
      then
        check = false
      end
    end
  end
  if check then
    local nearby = barriers_near(unit.surface, goal.point, force)
    local index = guns
    for _, wall in ipairs(nearby) do
      if D.distance(unit.position, wall.position) <= D.sight ^ 2 then
        index = index + 1
        combined[index] = wall
      end
    end
    for i = #combined, index + 1, -1 do
      combined[i] = nil
    end
  end
  return combined
end

local function describe(entity, targeting)
  local kind = kinds[entity.type]
  local site = {
    kind = kind,
    point = entity.position,
    type = entity.type,
    extended = extended[entity.type],
  }
  if
    (kind == "wall" or kind == "industry" or targeting and kind == "turret")
    and entity.destructible
  then
    local health, maximum = entity.health, entity.max_health
    if health and maximum and maximum > 0 then
      site.health, site.integrity = health, health / maximum
    end
  end
  return site
end

function intel.beyond(unit, tick, ready)
  local entities = turrets(unit, scaling.gun_limit)
  local guns = #entities
  if guns == scaling.gun_limit or ready < guns * S.guard_ratio then
    return
  end
  if guns == 0 then
    local rule = factions.for_unit(unit)
    entities = unit.surface.find_entities_filtered({
      position = unit.position,
      radius = D.sight,
      type = rule and rule.all and rival_facilities or facilities,
      force = rule and rule.targets or "player",
      limit = intel.site_limit,
    })
  end
  if #entities == 0 then
    return
  end
  local sites = {}
  for i, entity in ipairs(entities) do
    local site = describe(entity, true)
    if guns > 0 then
      local target = entity.shooting_target
      site.engaged = target and target.valid and target.force == unit.force
    end
    sites[i] = site
  end
  return { sites = sites, seen = tick, guns = guns }, entities
end

function intel.observe(unit, tick, targeting, scaled, goal)
  local rule = factions.for_unit(unit)
  local targets = targeting and strategic_types or types
  if rule and rule.all then
    targets = targeting and strategic_rivals or basic_rivals
  end
  local point = unit.position
  local best, kind, distance = nil, "clear", math.huge
  local entities = unit.surface.find_entities_filtered({
    position = point,
    radius = D.sight,
    force = rule and rule.targets or "player",
    type = targets,
    limit = intel.site_limit,
  })
  if #entities == 0 then
    return
  end
  local partial = #entities == intel.site_limit
  if partial and scaled then
    entities = include_defences(unit, entities, goal, rule and rule.targets or "player")
  end
  local sites = {}
  for i, entity in ipairs(entities) do
    local site = describe(entity, targeting)
    local candidate = site.kind
    sites[i] = site
    local range = D.distance(point, site.point)
    if priority[candidate] > priority[kind] or (candidate == kind and range < distance) then
      best, kind, distance = entity, candidate, range
    end
  end
  if best then
    local report = { kind = kind, seen = tick, point = best.position }
    if not partial then
      report.observer = point
    end
    if scaled or report.observer or kind ~= "turret" and intel.guns(unit) == 0 then
      report.sites = sites
    end
    return report, best, entities
  end
end

local function weakest_wall(report)
  local weak
  for _, site in ipairs(report.sites) do
    if site.integrity and site.integrity < (weak and weak.integrity or 1) then
      weak = site
    end
  end
  return weak
end

local function prefer_gap(previous, observation)
  if not previous.sites or not observation.observer or not observation.sites then
    return false
  end
  local gap = weakest_wall(previous)
  if not gap or D.distance(observation.observer, gap.point) <= D.sight ^ 2 then
    return false
  end
  local other = weakest_wall(observation)
  return not other or gap.integrity < other.integrity
end

function intel.keep(job, observation)
  local previous = job.report
  if previous and priority[observation.kind] < priority[previous.kind] then
    return
  end
  if
    job.perimeter
    and previous
    and previous.kind == "wall"
    and observation.kind == "wall"
    and prefer_gap(previous, observation)
  then
    return
  end
  job.report = observation
end

function intel.deliver(home, job, tick)
  if job.first and job.report and D.distance(job.first.point, job.report.point) > D.sight ^ 2 then
    D.remember(home.reports, job.first, tick)
  end
  if not job.report or not D.remember(home.reports, job.report, tick) then
    return
  end
  if job.verify then
    job.report.confirmation = true
  end
  home.pending = job.report
  home.share_at = tick + D.relay_delay
  if job.report.kind ~= "clear" then
    home.contact_until = tick + D.cooldown * 2
  end
end

function intel.expire(home, options, tick)
  D.expire(home.reports, tick)
  memory.trim(home, options, tick)
  hive.expire(home, options, tick)
  if not options.sharing then
    home.pending, home.pending_lesson = nil, nil
    for i = #home.reports, 1, -1 do
      local report = home.reports[i]
      if report.shared then
        table.remove(home.reports, i)
      else
        report.partner = nil
      end
    end
  end
end

function intel.share(state, home, tick)
  local pending = home.pending and tick >= home.share_at and home.pending
  local lesson = home.pending_lesson
  local ready = lesson and tick >= lesson.tick + D.relay_delay
  if not pending and not ready then
    return
  end
  local peers = hive.neighbours(state, home)
  local closest = peers[1]
  if ready then
    home.pending_lesson = nil
    for i, peer in ipairs(peers) do
      memory.share(peer, lesson, state.options, tick, i > 1)
    end
  end
  if not pending then
    return
  end
  home.pending = nil
  if closest and not pending.shared then
    hive.broadcast(peers, pending, state.options, tick)
    local stored = D.remember(closest.reports, {
      kind = pending.kind,
      point = pending.point,
      seen = pending.seen,
      shared = true,
      sites = pending.sites,
      observer = pending.observer,
      partner = home.id,
    }, tick)
    if stored and pending.kind ~= "clear" then
      pending.partner = closest.id
      closest.contact_until = tick + D.cooldown
    end
  end
end

local function generated(surface, point)
  return surface.is_chunk_generated({ math.floor(point.x / 32), math.floor(point.y / 32) })
end

function intel.pollution(home, radius, threshold)
  local surface, origin = home.nest.surface, home.nest.position
  if surface.get_pollution(origin) >= threshold then
    return true
  end
  local samples = {}
  for i = 0, 7 do
    local point = D.point(origin, home.bearing + i, radius)
    local value = generated(surface, point) and surface.get_pollution(point)
    samples[i] = value
    if value and value >= threshold then
      return true, samples
    end
  end
  return false
end

function intel.route(home, patrol, radius, tick, options, state, samples)
  local surface, origin = home.nest.surface, home.nest.position
  local winner, high, heading
  local sectors = not patrol and options.hive and hive.sectors(state, home)
  for i = 0, 7 do
    local index = home.bearing + i
    local point = D.point(origin, index, radius)
    local pollution = samples and samples[i]
    if pollution == nil and generated(surface, point) then
      pollution = surface.get_pollution(point)
    end
    if pollution then
      local score = D.score(point, pollution, home.reports, tick, patrol)
      score = score + signals.bias(home, point, tick, patrol)
      if not patrol then
        score = score + memory.bias(home, options, point, tick, index % 8)
        if options.hive then
          if hive.covered(sectors, point) then
            score = score - 20
          elseif home.signal and D.distance(point, home.signal.point) <= 16 ^ 2 then
            score = score - 6 * D.confidence(home.signal, tick)
          end
        end
      end
      if home.failed == index % 8 and tick < home.retry_at then
        score = score - 12
      end
      if not high or score > high then
        winner, high, heading = point, score, index
      end
    end
  end
  return winner, heading
end

function intel.alert(state, job, tick)
  local all = state.rule and state.rule.all
  local players = all and game.connected_players or game.forces.player.connected_players
  if #players == 0 then
    return
  end
  local point = job.unit.position
  local chunk = { x = math.floor(point.x / 32), y = math.floor(point.y / 32) }
  if not all and not game.forces.player.is_chunk_visible(job.unit.surface, chunk) then
    return
  end
  for _, player in pairs(players) do
    local due = state.alerts[player.index]
    local mode = (not due or tick >= due)
      and settings.get_player_settings(player)["scb-contact-alerts"].value
    if
      D.notify(mode, job.role, tick, due)
      and (
        not all
        or factions.opponent(state, player.force)
          and player.force.is_chunk_visible(job.unit.surface, chunk)
      )
    then
      player.print({
        "scb." .. job.role,
        chunk.x * 32 + 16,
        chunk.y * 32 + 16,
        job.unit.surface.name,
      })
      state.alerts[player.index] = tick + 3600
    end
  end
end

return intel
