local priority = {}
local originals, eligible = {}, {}
local protected = false
local enabled = mods["combat-mechanics-overhaul"]

local function option(key)
  local value = settings.startup[key]
  return value and value.value
end

function priority.capture()
  for _, entry in ipairs(require("scripts.arsenal").roster()) do
    local unit = entry.unit
    local attack = unit.attack_parameters or {}
    local ammo = attack.ammo_type
    local action = ammo and ammo.action
    local delivery = action and action.action_delivery
    originals[unit] = {
      health = unit.max_health,
      speed = unit.movement_speed,
      range = attack.range,
      prepare = attack.prepare_range,
      cooldown = attack.cooldown,
      warmup = attack.warmup,
      minimum = attack.min_attack_distance,
      target = ammo and ammo.target_type,
      delivery = attack.type == "stream" and delivery and table.deepcopy(delivery) or nil,
    }
  end

  -- Other mods may copy our opt-out with a projectile before final fixes.
  local ammo = require("scripts.ammunition")
  local extra = require("scripts.arsenal").extra()
  for _, shot in pairs(data.raw.projectile) do
    if extra and not ammo.protected(shot) then
      eligible[shot] = true
    end
    if ammo.family(shot) then
      shot.cmo_ignore = { scb_priority = true, previous = shot.cmo_ignore }
      protected = true
    end
  end
end

function priority.release()
  if not protected then
    return
  end
  for _, shot in pairs(data.raw.projectile) do
    local marker = shot.cmo_ignore
    if type(marker) == "table" and marker.scb_priority then
      shot.cmo_ignore = marker.previous
      eligible[shot] = true
    end
  end
end

function priority.projectile(shot)
  local copy = table.deepcopy(shot)
  if not eligible[shot] or shot.force_condition ~= "not-friend" then
    return copy
  end
  local mask = shot.hit_collision_mask
  local layers = mask and mask.layers
  if
    not layers
    or not mask.not_colliding_with_itself
    or not (layers.player and layers.train and layers.flying and layers.projectile)
    or table_size(layers) ~= 4
    or table_size(mask) ~= 2
  then
    return copy
  end

  -- The overhaul also rewrites direct spitter ammunition shared by other attacks.
  copy.hit_collision_mask, copy.force_condition = nil, nil
  local box = copy.collision_box
  local a, b = box and box[1], box and box[2]
  if a and b and a[1] == -0.05 and a[2] == -0.25 and b[1] == 0.05 and b[2] == 0.25 then
    copy.collision_box = nil
  end
  return copy
end

function priority.attack(unit)
  local attack = unit.attack_parameters
  local before = originals[unit]
  local source = before and before.delivery
  if not source or not source.stream or not attack or attack.type ~= "projectile" then
    return attack
  end
  local ammo = attack.ammo_type
  local action = ammo and ammo.action
  local delivery = action and action.action_delivery
  if
    not delivery
    or delivery.type ~= "projectile"
    or delivery.projectile ~= source.stream .. "-blockable"
    or not data.raw.projectile[delivery.projectile]
  then
    return attack
  end
  local copy = table.deepcopy(attack)
  copy.type = "stream"
  copy.min_attack_distance = copy.min_attack_distance or before.minimum
  copy.ammo_type.target_type = before.target
  copy.ammo_type.action.action_delivery = source
  return copy
end

local function scaled(before, scale)
  return before and before * scale
end

local function restore(current, before, expected)
  if current == expected then
    return before
  end
  return current
end

local health_keys = { worm = "worm-health", nest = "spawner-health" }

function priority.stats(entry)
  if not enabled then
    return true
  end
  local unit, role = entry.unit, entry.role
  local before = originals[unit]
  if not before then
    return false
  end
  local health = option(health_keys[role] or "unit-health")
  local speed = option("unit-speed")
  local reach = option(role == "worm" and "worm-range" or "unit-range")
  if not health or not speed or not reach then
    return false
  end

  -- Only undo recognised multipliers. Leave later edits by other mods intact.
  if before.health and before.health > 0 then
    local expected = math.ceil(before.health * (health / 100))
    unit.max_health = restore(unit.max_health, before.health, expected)
  end
  if role == "spitter" or role == "biter" then
    local original = before.speed
    unit.movement_speed = restore(unit.movement_speed, original, scaled(original, speed / 100))
  end
  if (role == "worm" or role == "spitter") and before.range and unit.attack_parameters then
    local attack = table.deepcopy(unit.attack_parameters)
    local expected = before.range * (reach / 100)
    attack.range = restore(attack.range, before.range, expected)
    if role == "worm" then
      local prepare = math.max((before.prepare or 0) * (reach / 100), expected * 1.1 + 5)
      attack.prepare_range = restore(attack.prepare_range, before.prepare, prepare)
    elseif option("spitter-spit-blockable") then
      attack.cooldown = restore(attack.cooldown, before.cooldown, scaled(before.cooldown, 0.75))
      attack.warmup = restore(attack.warmup, before.warmup, scaled(before.warmup, 0.75))
    end
    unit.attack_parameters = attack
  end
  return true
end

return priority
