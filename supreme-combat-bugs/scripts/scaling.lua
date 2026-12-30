local D = require("scripts.decisions")
local hive = require("scripts.hive")
local memory = require("scripts.memory")
local S = require("scripts.strategy")
local scaling = { command_range = 256, gun_limit = 12, maximum = 250 }
local wall_health_per_fighter = 60

function scaling.settings(settings)
  if not settings["scb-dynamic-raids"].value then
    return
  end
  local maximum = settings["scb-raid-maximum"].value
  return {
    minimum = math.min(maximum, settings["scb-raid-minimum"].value),
    maximum = maximum,
    nests = settings["scb-raid-nests"].value,
    per_nest = settings["scb-raid-per-nest"].value,
    waves = settings["scb-raid-waves"].value,
    reserve = settings["scb-raid-reserve"].value,
    recon = settings["scb-raid-recon"].value,
  }
end

function scaling.room(limit)
  if not limit then
    return math.huge
  end
  for _, world in ipairs(storage.worlds) do
    for _, raid in ipairs(world.raids) do
      limit = limit - #raid.members
    end
  end
  return math.max(0, limit)
end

local function assessment(objective, home, options, tick, request)
  local guns, walls, assets = 0, 0, 0
  for _, site in ipairs(objective.sites or {}) do
    if D.distance(site.point, objective.point) <= 18 ^ 2 then
      if site.kind == "turret" then
        guns = guns + 1
      elseif site.kind == "wall" then
        walls = walls + 1
      elseif site.kind == "industry" then
        assets = assets + 1
      end
    end
  end
  local lessons = memory.bias(home, options, objective.point, tick)
  local layers = objective.layers or 0
  local score = 6 + math.floor(walls / 2)
  if not request and objective.kind == "wall" and guns == 0 and layers == 0 then
    local effort = S.min_party + math.ceil(objective.health / wall_health_per_fighter)
    score = math.min(score, effort)
  end
  score = score + math.min(6, assets * 2) + guns * (5 + guns) + 4 * math.min(4, layers)
  score = score + math.floor(math.max(0, -lessons) / 2)
  return score, guns
end

function scaling.plan(objective, home, options, tick, request)
  local config = options.scale
  local score, guns = assessment(objective, home, options, tick, request)
  if not objective.sites then
    score = options.hive_limit
  end
  local strength = request and request.strength or 100
  if request and request.siege then
    strength = strength * 1.5
  elseif not request then
    local aggression = D.policy(options).percent
    strength = (50 + aggression / 2) * options.limits.size / S.profiles.standard.size
  end
  local estimate = math.max(config.minimum, math.ceil(score * strength / 100))
  local explicit = request and request.size
  local wanted = math.min(config.maximum, explicit or estimate)
  local minimum = math.max(math.min(config.minimum, wanted), math.ceil(wanted / 2), guns * 4)
  return {
    guns = guns,
    wanted = wanted,
    minimum = minimum,
    waves = 0,
    attempts = 0,
    sources = {},
  }
end

function scaling.muster(state, home, objective, plan, tick, available, recruit, scan)
  local options = state.options
  local config = options.scale
  local limit = plan.room
  local groups, donors, total = {}, {}, 0
  local function collect(source, cached)
    local cap = math.min(config.per_nest, limit - total)
    local units = recruit(source, state, options.reserve, cap, 1, cached)
    if units then
      if source ~= home then
        donors[#donors + 1] = source.id
      end
      groups[#groups + 1] = units
      total = total + #units
      plan.sources[#groups] = { id = source.id, slots = #units, sent = 0 }
    end
  end
  if limit < plan.minimum or (home.defending or 0) > tick then
    return
  end
  collect(home, scan)
  if total > 0 and total < limit and config.nests > 1 then
    local distance = math.sqrt(D.distance(home.nest.position, objective.point))
    local function eligible(other)
      local travel = math.sqrt(D.distance(other.nest.position, objective.point))
      return math.abs(travel - distance) <= S.assembly_gap
        and state.catalog.accepts[other.nest.name]
        and available(other)
    end
    for _, peer in ipairs(hive.neighbours(state, home, eligible, tick, config.nests - 1)) do
      collect(peer)
      if total == limit then
        break
      end
    end
  end
  plan.total = total
  if total < plan.minimum then
    return
  end
  local initial = total
  if options.reinforcements and config.waves > 0 and objective.sites then
    initial = math.max(#groups, plan.minimum, total - math.floor(total * config.reserve / 100))
  end
  local members = {}
  while #members < initial do
    for i, group in ipairs(groups) do
      local source = plan.sources[i]
      local member = group[source.sent + 1]
      if member then
        source.sent = source.sent + 1
        member.source = source.id
        members[#members + 1] = member
        if #members == initial then
          break
        end
      end
    end
  end
  return members, donors
end

function scaling.wave(raid, state, tick, size, recruit, send)
  local plan, config = raid.scale, state.options.scale
  local remaining = config.waves - plan.attempts
  if remaining <= 0 or config.reserve == 0 or tick < (plan.next_wave or 0) then
    return
  end
  local slots = math.min(math.ceil(size / remaining), scaling.room(state.options.attacker_limit))
  if slots <= 0 then
    return
  end
  plan.next_wave = tick + 180
  plan.attempts = plan.attempts + 1
  local before = raid.committed
  local reserve = math.max(raid.reserve, state.options.reserve)
  for i = 1, math.min(#plan.sources, config.nests) do
    local source = plan.sources[i]
    local home = state.homes[source.id]
    local cap = math.min(slots, math.min(source.slots, config.per_nest) - source.sent)
    if cap > 0 and home and tick >= (home.defending or 0) then
      local wave = recruit(home, state, reserve, cap, 1)
      if wave then
        for _, member in ipairs(wave) do
          member.source = home.id
        end
        source.sent = source.sent + #wave
        send(state, home, raid, wave, tick)
        slots = slots - #wave
        if slots == 0 then
          break
        end
      end
    end
  end
  if raid.committed > before then
    plan.waves = plan.waves + 1
  end
end

return scaling
