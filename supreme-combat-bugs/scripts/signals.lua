local D = require("scripts.decisions")
local factions = require("scripts.factions")
local hive = require("scripts.hive")
local signals = {}

local sound_limit = 12
local freshness = 2400
local vehicles = { "car", "spider-vehicle", "locomotive" }

local function audible(state, kind, force, attacker)
  if kind == "loss" or kind == "combat" then
    return state.source == force.name and (not attacker or factions.opponent(state, attacker))
  end
  if kind == "defence" then
    return factions.opponent(state, force)
  end
  return factions.opponent(state, force)
    or attacker and factions.opponent(state, attacker)
    or state.source == force.name
end

local function record(state, point, tick, kind)
  local recent = state.sounds or {}
  for i = #recent, 1, -1 do
    local old = recent[i]
    if tick - old.tick >= 120 then
      break
    end
    if old.kind == kind and D.distance(old.point, point) < 12 ^ 2 then
      return
    end
  end
  if #recent >= sound_limit then
    table.remove(recent, 1)
  end
  recent[#recent + 1] = { tick = tick, kind = kind, point = point }
  state.sounds = recent
end

local function emit(event, kind)
  local pool = storage.colony
  local entity = event.entity
  if not pool or not pool.react or not entity.valid or storage.recheck_forces then
    return
  end
  local tick = event.tick
  if pool.sample ~= tick then
    pool.sample, pool.received = tick, 0
  end
  if pool.received >= (kind == "loss" and 5 or 4) then
    return
  end
  local surface = entity.surface
  local states = storage.by_surface[surface.index]
  if not states or surface.peaceful_mode then
    return
  end
  local force = entity.force
  if kind == "loss" or kind == "combat" then
    local local_state = states[force.name]
    if
      not local_state
      or not (local_state.catalog.accepts[entity.name] or local_state.catalog.allowed[entity.name])
    then
      return
    end
    pool.received = pool.received + 1
    if not local_state.paused and audible(local_state, kind, force, event.force) then
      record(local_state, entity.position, tick, kind)
    end
    return
  end
  pool.received = pool.received + 1
  for _, state in pairs(states) do
    if not state.paused and audible(state, kind, force, event.force) then
      record(state, entity.position, tick, kind)
    end
  end
end

function signals.loss(event)
  if storage.colony and storage.colony.react and event.entity.valid then
    emit(event, event.entity.type == "unit-spawner" and "loss" or "combat")
  end
end

function signals.damage(event)
  if
    not storage.colony
    or not storage.colony.react
    or not event.entity.valid
    or event.final_damage_amount <= 0
  then
    return
  end
  if event.damage_type.name == "explosion" then
    emit(event, "explosion")
  elseif event.entity.type ~= "unit-spawner" then
    emit(event, "defence")
  end
end

local function remember(home, sound, tick, opts)
  local old = home.interest
  local intensity = 1
  if old and tick < old.expires and D.distance(sound.point, old.point) <= 20 ^ 2 then
    intensity = math.min(4, old.intensity + 1)
  end
  home.interest = {
    point = sound.point,
    kind = sound.kind,
    tick = tick,
    intensity = intensity,
    expires = tick + opts.memory,
  }
  if home.circle and sound.kind ~= "pollution" and home.circle.kind ~= sound.kind then
    home.circle.cancelled = true
  end
end

local function approaching(vehicle, origin)
  local speed = vehicle.speed
  if math.abs(speed) < 0.01 then
    return false
  end
  local angle = vehicle.orientation * 2 * math.pi
  local p = vehicle.position
  local forward = (origin.x - p.x) * math.sin(angle) - (origin.y - p.y) * math.cos(angle)
  return forward * speed > 0.01
end

local function sense(state, home, tick, opts)
  local nest = home.nest
  local origin, surface = nest.position, nest.surface
  local local_pollution = surface.get_pollution(origin)
  local previous = home.pollution
  home.pollution = local_pollution
  local best, distance
  for _, vehicle in
    ipairs(surface.find_entities_filtered({
      position = origin,
      radius = opts.radius,
      type = vehicles,
      force = state.rule.targets,
      limit = 4,
    }))
  do
    if vehicle.valid and approaching(vehicle, origin) then
      local d = D.distance(origin, vehicle.position)
      if not distance or d < distance then
        best, distance = vehicle, d
      end
    end
  end
  if best then
    return { point = best.position, kind = "vehicle" }
  end
  if previous and local_pollution > previous + math.max(1, previous * 0.1) then
    local point, high = origin, local_pollution
    for i = 1, 4 do
      local p = D.point(origin, i * 2 - 1, math.min(32, opts.radius))
      if surface.is_chunk_generated({ math.floor(p.x / 32), math.floor(p.y / 32) }) then
        local value = surface.get_pollution(p)
        if value > high then
          point, high = p, value
        end
      end
    end
    return { point = point, kind = "pollution" }
  end
end

function signals.observe(state, home, tick)
  local opts = state.options.colony
  if not opts or not opts.react then
    return
  end
  if home.interest and tick >= home.interest.expires then
    home.interest = nil
  end
  local heard
  local recent = state.sounds
  if recent then
    for i = #recent, 1, -1 do
      local sound = recent[i]
      if tick - sound.tick > freshness or sound.tick <= (home.heard or -1) then
        break
      end
      if D.distance(home.nest.position, sound.point) <= opts.radius ^ 2 then
        if not heard or sound.kind == "loss" then
          heard = sound
        end
      end
    end
    home.heard = recent[#recent].tick
    if tick - recent[#recent].tick > freshness then
      state.sounds = nil
    end
  end
  if not heard and tick >= (home.listen or 0) then
    home.listen = tick + 240 - opts.level * 30
    heard = sense(state, home, tick, opts)
  end
  if home.warning then
    if not heard and state.options.sharing and tick - home.warning.tick <= freshness then
      heard = home.warning
    end
    home.warning = nil
  end
  if heard then
    remember(home, heard, tick, opts)
    if
      state.options.sharing
      and tick >= (home.relay or 0)
      and (heard.kind == "explosion" or heard.kind == "vehicle" or heard.kind == "loss")
    then
      home.relay = tick + 1200
      local peer = hive.neighbours(state, home, nil, tick, 1)[1]
      if peer then
        peer.warning = { kind = "warning", tick = tick, point = home.nest.position }
      end
    end
  end
end

function signals.bias(home, point, tick, patrol)
  local hint = home.interest
  if not hint or tick >= hint.expires then
    return 0
  end
  if not patrol and hint.kind ~= "defence" and hint.kind ~= "pollution" then
    return 0
  end
  local fade = (hint.expires - tick) / (hint.expires - hint.tick)
  return 4 * hint.intensity * fade / (1 + D.distance(point, hint.point) / 512)
end

return signals
