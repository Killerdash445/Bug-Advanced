if not settings.startup["scb-spitter-cover"].value then
  return
end

local overhaul = settings.startup["spitter-spit-blockable"]
if mods["combat-mechanics-overhaul"] and (not overhaul or overhaul.value) then
  log("Bug Advanced: leaving spitter attacks to Combat Mechanics Overhaul")
  return
end

local masks = require("collision-mask-util")
local layer = "scb_spitter_cover"
local sizes = { "small", "medium", "big", "behemoth" }
local wall = data.raw.wall and data.raw.wall["stone-wall"]
local gate = data.raw.gate and data.raw.gate.gate

if not (wall or gate) or data.raw["collision-layer"][layer] then
  log("Bug Advanced: cover unavailable, preserving spitter attacks")
  return
end

local function get_stream(attack, size)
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
  if delivery.source_offset or delivery.stream ~= "acid-stream-spitter-" .. size then
    return
  end

  local stream = data.raw.stream and data.raw.stream[delivery.stream]
  if not stream or stream.action or stream.target_initial_position_only ~= true then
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
    force_condition = "enemy",
    hit_collision_mask = { layers = { [layer] = true } },
    hit_at_collision_position = true,
    -- A vanilla wall extends 0.29 tiles from its centre. Cover the seam between adjacent walls.
    collision_box = { { -0.22, -0.22 }, { 0.22, 0.22 } },
    animation = table.deepcopy(stream.particle),
    shadow = table.deepcopy(stream.shadow),
    action = table.deepcopy(stream.initial_action),
  }
end

local function make_attack(original, stream, name)
  local attack = table.deepcopy(original)
  attack.type = "projectile"
  -- Stream muzzle offsets put larger spitters' shots beside the wall in ground coordinates.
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
  delivery.stream = nil
  delivery.projectile = name
  delivery.starting_speed = stream.particle_horizontal_speed
  return attack
end

local function add_cover(entity)
  local mask = table.deepcopy(masks.get_mask(entity))
  mask.layers[layer] = true
  entity.collision_mask = mask
end

local changes = {}
for _, size in ipairs(sizes) do
  local unit = data.raw.unit and data.raw.unit[size .. "-spitter"]
  local stream = unit and get_stream(unit.attack_parameters, size)
  local name = "scb-" .. size .. "-spit"
  if stream and not (data.raw.projectile and data.raw.projectile[name]) then
    changes[#changes + 1] = {
      unit = unit,
      projectile = make_projectile(name, stream),
      attack = make_attack(unit.attack_parameters, stream, name),
    }
  else
    log("Bug Advanced: skipping unsupported " .. size .. " spitter attack")
  end
end

if #changes == 0 then
  return
end

data:extend({ { type = "collision-layer", name = layer } })
if wall then
  add_cover(wall)
end
if gate then
  add_cover(gate)
end
for _, change in ipairs(changes) do
  data:extend({ change.projectile })
  change.unit.attack_parameters = change.attack
end
