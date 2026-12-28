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
local species = require("scripts.species")
local include_mods = settings.startup["scb-modded-combat"].value
if not mods["combat-mechanics-overhaul"] then
  local balance = require("scripts.balance")
  local pools = require("scripts.pools")
  balance(include_mods)
  pools(include_mods)
  cover.shotguns()
end

local spitters, worms = enabled("spitter"), enabled("worm")

local function matches(name, size, family, variant)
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
  if not matches(delivery.stream, size, family, variant) then
    return
  end
  local offset = delivery.source_offset
  if family == "worm" then
    if not offset or offset[1] ~= 0.15 or offset[2] ~= -0.5 then
      return
    end
  elseif offset then
    return
  end

  local stream = data.raw.stream and data.raw.stream[delivery.stream]
  if
    not stream
    or stream.action
    or (not variant and stream.target_initial_position_only ~= true)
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

local changes = {}
local function prepare(unit, size, family, variant)
  if not unit then
    return
  end
  local stream = get_stream(unit.attack_parameters, size, family, variant)
  local prefix = variant and size .. "-" .. variant.kind or size
  local name = "scb-" .. prefix .. (family == "worm" and "-worm-spit" or "-spit")
  if not stream or data.raw.projectile[name] then
    log("Bug Advanced: skipping unsupported " .. unit.name .. " attack")
    return
  end
  local projectile = make_projectile(name, stream)
  if variant then
    projectile.localised_name = unit.localised_name or { "entity-name." .. unit.name }
  end
  changes[#changes + 1] = {
    unit = unit,
    projectile = projectile,
    attack = make_attack(unit.attack_parameters, stream, name),
  }
end

local function prepare_family(variant)
  for _, size in ipairs(species.sizes) do
    local prefix = variant and size .. "-" .. variant.kind or size
    if spitters and data.raw.unit then
      prepare(data.raw.unit[prefix .. "-spitter"], size, "spitter", variant)
    end
    if worms and data.raw.turret then
      prepare(data.raw.turret[prefix .. "-worm-turret"], size, "worm", variant)
    end
  end
end

prepare_family()
if include_mods then
  for _, variant in ipairs(species.families) do
    if variant.stream and mods[variant.mod] then
      prepare_family(variant)
    end
  end
end
cover.apply(changes)
