local function enabled(family)
  if not settings.startup["scb-" .. family .. "-cover"].value then
    return false
  end
  local overhaul = settings.startup[family .. "-spit-blockable"]
  if mods["combat-mechanics-overhaul"] and (not overhaul or overhaul.value) then
    log("Bug Advanced: leaving " .. family .. " attacks to Combat Mechanics Overhaul")
    return false
  end
  return true
end

local cover = require("scripts.cover")
local arsenal = require("scripts.arsenal")
local ammunition = require("scripts.ammunition")
local battlefield = require("scripts.battlefield")
local roster = arsenal.roster()
local include_mods = settings.startup["scb-modded-combat"].value
if not mods["combat-mechanics-overhaul"] then
  local balance = require("scripts.balance")
  local pools = require("scripts.pools")
  battlefield.apply()
  balance(roster)
  pools(include_mods)
end

local spitters, worms = enabled("spitter"), enabled("worm")

local function matches(name, size, family, variant)
  if not size then
    return true
  end
  if not variant then
    return name == "acid-stream-" .. family .. "-" .. size
  end
  local suffix = family == "worm" and "-t" or ""
  for _, scale in ipairs({ "small", "big" }) do
    local base = variant.stream .. "-stream-" .. scale
    if name == base .. suffix or (variant.kind == "toxic" and name == base) then
      return true
    end
    if variant.cluster and name == variant.cluster .. "-projectile-" .. scale .. suffix then
      return true
    end
  end
  return false
end

local function get_stream(attack, size, family, variant)
  if not attack or attack.type ~= "stream" then
    return
  end
  if attack.fluids or attack.fluid_consumption or attack.gun_barrel_length then
    return
  end

  local ammo = attack.ammo_type
  if attack.gun_center_shift or not ammo or ammo.target_type == "direction" then
    return
  end
  local action = ammo.action
  local delivery = action and action.action_delivery
  if not action or action.type ~= "direct" or not delivery or delivery.type ~= "stream" then
    return
  end
  if not delivery.stream or not matches(delivery.stream, size, family, variant) then
    return
  end
  local offset = delivery.source_offset
  if family == "worm" then
    if (size and not offset) or (offset and (offset[1] ~= 0.15 or offset[2] ~= -0.5)) then
      return
    end
  elseif offset then
    return
  end

  local stream = data.raw.stream and data.raw.stream[delivery.stream]
  if
    not stream
    or stream.action
    or arsenal.ignored(stream)
    or (size and not variant and stream.target_initial_position_only ~= true)
  then
    return
  end
  if stream.initial_action and stream.particle and stream.particle_horizontal_speed then
    return stream
  end
end

local function make_projectile(name, stream)
  return {
    type = "projectile",
    name = name,
    flags = { "not-on-map" },
    hidden = true,
    acceleration = 0,
    animation = table.deepcopy(stream.particle),
    shadow = table.deepcopy(stream.shadow),
    action = table.deepcopy(stream.initial_action),
  }
end

local function make_attack(original, stream, name)
  local attack = table.deepcopy(original)
  attack.type = "projectile"
  -- Stream muzzle offsets can put the projectile on the far side of a wall.
  attack.projectile_creation_parameters = nil
  attack.projectile_creation_distance = 0.5
  attack.apply_projection_to_projectile_creation_position = false
  attack.ammo_type.target_type = "position"
  -- A point on the ground keeps the acid dodgeable after launch.
  local action = attack.ammo_type.action
  action.type = "area"
  action.target_entities = false
  action.radius = 0
  local delivery = action.action_delivery
  delivery.type = "projectile"
  delivery.stream, delivery.source_offset = nil, nil
  delivery.projectile = name
  delivery.starting_speed = stream.particle_horizontal_speed
  return attack
end

local function from_projectile(original, name)
  if not original or original.type ~= "projectile" then
    return
  end
  local ammo = original.ammo_type
  local action = ammo and ammo.action
  local delivery = action and action.action_delivery
  if not delivery or action.type ~= "direct" or delivery.type ~= "projectile" then
    return
  end
  local shot = data.raw.projectile[delivery.projectile]
  if not shot or ammunition.protected(shot) or not shot.action then
    return
  end
  local attack, copy = table.deepcopy(original), table.deepcopy(shot)
  copy.name, copy.hidden = name, true
  attack.ammo_type.target_type = "position"
  attack.ammo_type.action.action_delivery.projectile = name
  return copy, attack
end

local changes = {}
local function prepare(entry)
  local unit, family = entry.unit, entry.role
  local prefix = entry.size
  if entry.variant then
    if not entry.variant.stream then
      return
    end
    prefix = prefix .. "-" .. entry.variant.kind
  end
  local suffix = family == "worm" and "-worm-spit" or "-spit"
  local name = prefix and "scb-" .. prefix .. suffix or "scb-shot-" .. unit.name
  if data.raw.projectile[name] then
    return
  end
  local original = unit.attack_parameters
  local stream = get_stream(original, entry.size, family, entry.variant)
  local projectile, attack
  if stream then
    projectile = make_projectile(name, stream)
    attack = make_attack(original, stream, name)
  elseif arsenal.extra() then
    projectile, attack = from_projectile(original, name)
  end
  if not projectile then
    log("Bug Advanced: skipping unsupported " .. unit.name .. " attack")
    return
  end
  if entry.variant or not prefix then
    projectile.localised_name = unit.localised_name or { "entity-name." .. unit.name }
  end
  if family == "spitter" and settings.startup["scb-point-blank"].value then
    attack.min_attack_distance = nil
  end
  if ammunition.hostile() == "not-same" then
    local payload = projectile.action
    local impacts = payload.type and { payload } or payload
    for i = 1, #impacts do
      local impact = impacts[i]
      if impact.type == "area" and not impact.trigger_target_mask then
        local hit = battlefield.natural_hit(impact)
        if hit then
          impacts[#impacts + 1] = hit
          projectile.action = impacts
        end
      end
    end
  end
  changes[#changes + 1] = { unit = unit, projectile = projectile, attack = attack }
end

for _, entry in ipairs(roster) do
  if (spitters and entry.role == "spitter") or (worms and entry.role == "worm") then
    prepare(entry)
  end
end
cover.apply(changes)
