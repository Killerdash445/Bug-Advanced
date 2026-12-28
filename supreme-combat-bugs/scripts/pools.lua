local species = require("scripts.species")
local structure_layer = "scb-acid-structure"
local defences = {
  "wall",
  "gate",
  "ammo-turret",
  "electric-turret",
  "fluid-turret",
  "artillery-turret",
}

local factory = {
  "assembling-machine",
  "furnace",
  "mining-drill",
  "lab",
  "beacon",
  "inserter",
  "transport-belt",
  "underground-belt",
  "splitter",
  "loader",
  "loader-1x1",
  "container",
  "logistic-container",
  "roboport",
  "radar",
  "electric-pole",
  "accumulator",
  "solar-panel",
  "boiler",
  "generator",
  "reactor",
  "heat-pipe",
  "pipe",
  "pipe-to-ground",
  "pump",
  "offshore-pump",
  "storage-tank",
  "rocket-silo",
}

local function add(mask, name)
  for _, entry in ipairs(mask) do
    if entry == name then
      return
    end
  end
  mask[#mask + 1] = name
end

local function tag(types)
  local defaults = data.raw["utility-constants"].default.default_trigger_target_mask_by_type
  for _, kind in ipairs(types) do
    for _, entity in pairs(data.raw[kind] or {}) do
      local current = entity.trigger_target_mask or defaults[kind] or { "common" }
      if entity.max_health and next(current) then
        local mask = table.deepcopy(current)
        add(mask, structure_layer)
        entity.trigger_target_mask = mask
      end
    end
  end
end

local function register(defence, industry)
  if data.raw["trigger-target-type"][structure_layer] then
    return false
  end
  data:extend({ { type = "trigger-target-type", name = structure_layer } })
  if defence then
    tag(defences)
  end
  if industry then
    tag(factory)
  end
  return true
end

return function(include_mods)
  local robots = settings.startup["scb-pool-robots"].value
  local defence = settings.startup["scb-pool-defences"].value
  local industry = settings.startup["scb-pool-factory"].value
  local buildings = defence or industry
  if not robots and not buildings then
    return
  end
  local registered
  local function extend(name)
    local pool = data.raw.fire[name]
    local effect = pool and pool.on_damage_tick_effect
    if not effect or effect.type ~= "direct" or effect.force ~= "enemy" then
      return
    end
    local mask = effect.trigger_target_mask
    if not mask or #mask ~= 1 or mask[1] ~= "ground-unit" then
      return
    end
    effect = table.deepcopy(effect)
    if buildings then
      if registered == nil then
        registered = register(defence, industry)
      end
      if registered then
        add(effect.trigger_target_mask, structure_layer)
      end
    end
    if robots then
      add(effect.trigger_target_mask, "flying-robot")
    end
    pool.on_damage_tick_effect = effect
  end
  for _, size in ipairs(species.sizes) do
    extend("acid-splash-fire-worm-" .. size)
    extend("acid-splash-fire-spitter-" .. size)
  end
  if include_mods then
    for _, family in ipairs(species.families) do
      if family.stream and mods[family.mod] then
        extend(family.stream .. "-splash-small")
        extend(family.stream .. "-splash-big")
      end
    end
  end
end
