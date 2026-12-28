local species = require("scripts.species")
local arsenal = require("scripts.arsenal")
local battlefield = require("scripts.battlefield")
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

local infrastructure = {
  "rail-signal",
  "rail-chain-signal",
  "train-stop",
  "straight-rail",
  "curved-rail-a",
  "curved-rail-b",
  "legacy-straight-rail",
  "legacy-curved-rail",
  "half-diagonal-rail",
  "constant-combinator",
  "decider-combinator",
  "arithmetic-combinator",
  "selector-combinator",
  "lamp",
  "power-switch",
  "programmable-speaker",
  "land-mine",
}

local function tag(types, layer)
  for _, kind in ipairs(types) do
    for _, entity in pairs(data.raw[kind] or {}) do
      if entity.max_health and not arsenal.ignored(entity) then
        battlefield.tag(entity, layer)
      end
    end
  end
end

local function categories()
  if settings.startup["scb-extended-weapons"].value then
    tag(defences, "ground-static")
    tag(factory, "ground-static")
    tag(infrastructure, "ground-static")
    tag({
      "unit-spawner",
      "turret",
      "simple-entity",
      "simple-entity-with-force",
      "simple-entity-with-owner",
      "tree",
      "market",
      "burner-generator",
      "heat-interface",
      "electric-energy-interface",
      "infinity-pipe",
      "infinity-container",
    }, "ground-static")
  end
  local groups = {}
  if settings.startup["scb-pool-defences"].value then
    groups[#groups + 1] = defences
  end
  if settings.startup["scb-pool-factory"].value then
    groups[#groups + 1] = factory
  end
  if settings.startup["scb-pool-infrastructure"].value then
    groups[#groups + 1] = infrastructure
  end
  if #groups == 0 or data.raw["trigger-target-type"][structure_layer] then
    return false
  end
  data:extend({ { type = "trigger-target-type", name = structure_layer } })
  for _, types in ipairs(groups) do
    tag(types, structure_layer)
  end
  return true
end

return function(include_mods)
  local buildings = categories()
  local robots = settings.startup["scb-pool-robots"].value
  local aircraft = settings.startup["scb-pool-air"].value
  local natural = settings.startup["scb-pool-nature"].value
  if not robots and not buildings and not aircraft and not natural then
    return
  end
  local function extend(name)
    local pool = data.raw.fire[name]
    local effect = pool and pool.on_damage_tick_effect
    if
      not effect
      or effect.type ~= "direct"
      or effect.force ~= "enemy"
      or arsenal.ignored(pool)
    then
      return
    end
    local mask = effect.trigger_target_mask
    if not mask or mask[1] ~= "ground-unit" then
      return
    end
    local flying = settings.startup["pools-affect-flying"]
    local broad = mods["combat-mechanics-overhaul"] and flying and flying.value
    if #mask ~= 1 and not (broad and #mask == 2 and mask[2] == "flying") then
      return
    end
    effect = table.deepcopy(effect)
    mask = effect.trigger_target_mask
    if broad and (robots or aircraft) then
      mask[2] = nil
    end
    if buildings then
      mask[#mask + 1] = structure_layer
    end
    if robots then
      mask[#mask + 1] = "scb-robot"
    end
    if aircraft then
      mask[#mask + 1] = "scb-air"
    end
    local obstacles = natural and battlefield.natural_hit(effect)
    if obstacles then
      obstacles.trigger_target_mask = { "rock" }
      -- Fire ticks skip trees. Apply one local splash when the pool forms.
      local splash = {
        type = "area",
        radius = 0.9,
        force = "not-same",
        trigger_target_mask = { "tree" },
        action_delivery = table.deepcopy(obstacles.action_delivery),
      }
      local initial = table.deepcopy(pool.created_effect or {})
      if initial.type then
        initial = { initial }
      end
      initial[#initial + 1] = splash
      pool.created_effect = initial
      pool.on_damage_tick_effect = { effect, obstacles }
    else
      pool.on_damage_tick_effect = effect
    end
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
  if arsenal.extra() then
    for name in pairs(data.raw.fire) do
      if name:find("acid-splash", 1, true) then
        extend(name)
      end
    end
  end
end
