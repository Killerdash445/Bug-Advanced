local species = require("scripts.species")

local hardened = {
  ["unit-health"] = 150,
  ["unit-speed"] = 120,
  ["spitter-range"] = 105,
  ["spitter-rate"] = 133,
  ["worm-health"] = 150,
  ["worm-range"] = 110,
  ["nest-health"] = 100,
}

local function factor(key)
  if settings.startup["scb-combat-profile"].value == "hardened" then
    return hardened[key] / 100
  end
  return settings.startup["scb-" .. key].value / 100
end

local function health(entity, scale)
  if entity and entity.max_health and scale ~= 1 then
    entity.max_health = math.max(1, math.floor(entity.max_health * scale + 0.5))
  end
end

local function ranged(entity, reach, rate)
  if not entity or (reach == 1 and rate == 1) then
    return
  end
  local attack = entity.attack_parameters
  if not attack or not attack.range or not attack.cooldown then
    return
  end
  attack = table.deepcopy(attack)
  if reach ~= 1 then
    local minimum = math.max(attack.min_range or 0, attack.min_attack_distance or 0)
    attack.range = math.max(attack.range * reach, minimum + 0.1)
    if entity.prepare_range then
      entity.prepare_range = math.max(entity.prepare_range, attack.range)
    end
  end
  if rate ~= 1 then
    attack.cooldown = math.max(1, attack.cooldown / rate)
    if attack.warmup and attack.warmup > 0 then
      attack.warmup = math.max(1, math.floor(attack.warmup / rate + 0.5))
    end
  end
  entity.attack_parameters = attack
end

return function(include_mods)
  if settings.startup["scb-combat-profile"].value == "unchanged" then
    return
  end
  local roster = species.catalog(include_mods, mods)
  for _, name in ipairs(roster.nests) do
    health(data.raw["unit-spawner"][name], factor("nest-health"))
  end
  for _, name in ipairs(roster.units) do
    local unit = data.raw.unit[name]
    if unit then
      health(unit, factor("unit-health"))
      if unit.movement_speed then
        unit.movement_speed = unit.movement_speed * factor("unit-speed")
      end
      if name:match("%-spitter$") then
        ranged(unit, factor("spitter-range"), factor("spitter-rate"))
      end
    end
  end
  for _, size in ipairs(species.sizes) do
    local function worm(prefix)
      local turret = data.raw.turret[prefix .. "-worm-turret"]
      health(turret, factor("worm-health"))
      ranged(turret, factor("worm-range"), 1)
    end
    worm(size)
    if include_mods then
      for _, family in ipairs(species.families) do
        if mods[family.mod] then
          worm(size .. "-" .. family.kind)
        end
      end
    end
  end
end
