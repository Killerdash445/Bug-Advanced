local masks = require("collision-mask-util")
local arsenal = require("scripts.arsenal")
local battlefield = {}

local function selected(id)
  return settings.startup["scb-" .. id].value
end

local extended = selected("extended-weapons")
local flight = selected("flight")
local trees = selected("walk-trees")
local pipes = selected("walk-pipes")
local terrain = selected("terrain")
local nature = selected("natural-cover")
local air_pool = selected("pool-air")
local robot_pool = selected("pool-robots")
local wild_pool = selected("pool-nature")
local defaults = data.raw["utility-constants"].default.default_trigger_target_mask_by_type

local function has(list, name)
  for _, value in ipairs(list) do
    if name == value then
      return true
    end
  end
  return false
end

function battlefield.tag(entity, name)
  local current = entity.trigger_target_mask or defaults[entity.type] or { "common" }
  if not next(current) or has(current, name) then
    return
  end
  local mask = table.deepcopy(current)
  mask[#mask + 1] = name
  entity.trigger_target_mask = mask
end

function battlefield.natural_hit(action)
  local delivery = action.action_delivery
  if action.force ~= "enemy" or not delivery or delivery.type ~= "instant" then
    return
  end
  local effects = delivery.target_effects
  if not effects then
    return
  end
  local damage = {}
  for _, effect in ipairs(effects.type and { effects } or effects) do
    if effect.type == "damage" then
      local copy = table.deepcopy(effect)
      copy.apply_damage_to_trees = true
      damage[#damage + 1] = copy
    end
  end
  if #damage > 0 then
    local hit = table.deepcopy(action)
    hit.force = "not-same"
    hit.trigger_target_mask = { "tree", "rock" }
    hit.action_delivery = { type = "instant", target_effects = damage }
    return hit
  end
end

local function visit(types, update)
  for _, kind in ipairs(types) do
    for _, entity in pairs(data.raw[kind] or {}) do
      if not arsenal.ignored(entity) then
        update(entity, kind)
      end
    end
  end
end

local function collision(entity)
  local mask = table.deepcopy(masks.get_mask(entity))
  entity.collision_mask = mask
  return mask
end

local function environment(entity, kind)
  local tree = kind == "tree"
  local rock = kind == "simple-entity" and entity.name:find("rock", 1, true)
  local pipe = kind == "pipe" or kind == "pipe-to-ground"
  if tree or rock then
    if extended or wild_pool or nature then
      battlefield.tag(entity, tree and "tree" or "rock")
    end
    if extended and tree then
      battlefield.tag(entity, "biological")
    end
    if nature and entity.collision_box then
      collision(entity).layers.scb_natural_cover = true
    end
  end
  if tree and trees or pipe and pipes then
    local current = masks.get_mask(entity).layers
    local converted = mods["combat-mechanics-overhaul"] and current.vehicle and current.is_object
    if current.player or converted then
      local layers = collision(entity).layers
      layers.player, layers.is_object, layers.vehicle = nil, nil, true
    end
  end
  if terrain and tree then
    collision(entity).layers.resource = true
    local box = entity.collision_box
    if box and box[1] and box[2] then
      local x, y = box[1][1], box[1][2]
      if x and x == y and x < 0 and x >= -0.081 and box[2][1] == -x and box[2][2] == -x then
        entity.collision_box = { { -0.4, -0.4 }, { 0.4, 0.4 } }
      end
    end
  end
end

local function mobile(entity, kind)
  if entity.name:find("proxy", 1, true) then
    return
  end
  local robot = kind:sub(-6) == "-robot"
  local layers = masks.get_mask(entity).layers
  local tags = entity.trigger_target_mask or {}
  local air = robot
    or layers.flying
    or has(tags, "flying")
    or kind ~= "spider-vehicle" and not next(layers)
  if air then
    if (flight or extended) and not entity.trigger_target_mask then
      local current = defaults[kind]
      if current and has(current, "ground-unit") then
        local airborne = { "flying" }
        for _, tag in ipairs(current) do
          if tag ~= "ground-unit" and tag ~= "flying" then
            airborne[#airborne + 1] = tag
          end
        end
        entity.trigger_target_mask = airborne
      end
    end
    if flight then
      local mask = collision(entity)
      mask.layers.flying = true
      mask.not_colliding_with_itself = true
    end
    if robot and robot_pool then
      battlefield.tag(entity, "scb-robot")
    elseif not robot and air_pool then
      battlefield.tag(entity, "scb-air")
    end
  elseif kind == "car" and layers.player and (trees or pipes or extended) then
    collision(entity).layers.vehicle = true
  end
  if extended then
    battlefield.tag(entity, air and "flying" or "ground-unit")
    local living = kind == "character"
      or kind == "fish"
      or kind == "unit" and (entity.name:find("biter") or entity.name:find("spitter"))
    if not has(tags, "biological") and not has(tags, "mechanical") then
      battlefield.tag(entity, living and "biological" or "mechanical")
    end
  end
end

local function placement()
  local water = data.raw.tile.water
  local fill = data.raw.tile.landfill
  if water and fill and not arsenal.ignored(fill) and masks.get_mask(water).layers.resource then
    collision(fill).layers.resource = true
  end
  for name, tile in pairs(data.raw.tile) do
    if tile.fluid == "water" and name:find("water", 1, true) and not arsenal.ignored(tile) then
      collision(tile).layers.item = true
    end
  end
  visit({ "spider-leg" }, function(leg)
    if masks.get_mask(leg).layers.player then
      collision(leg).layers.object = true
    end
  end)
end

function battlefield.apply()
  if extended or trees or pipes or flight or robot_pool or air_pool then
    visit({
      "unit",
      "car",
      "character",
      "spider-vehicle",
      "construction-robot",
      "combat-robot",
      "logistic-robot",
      "capture-robot",
      "locomotive",
      "artillery-wagon",
      "cargo-wagon",
      "fluid-wagon",
      "fish",
    }, mobile)
  end
  if extended or trees or pipes or nature or wild_pool or terrain then
    visit({ "tree", "simple-entity", "pipe", "pipe-to-ground" }, environment)
  end
  if terrain then
    placement()
  end
  if extended then
    visit({
      "turret",
      "ammo-turret",
      "electric-turret",
      "fluid-turret",
      "artillery-turret",
      "unit-spawner",
    }, function(entity, kind)
      local biological = kind == "turret" or kind == "unit-spawner"
      battlefield.tag(entity, biological and "biological" or "mechanical")
      collision(entity).layers.projectile = true
    end)
  end
end

return battlefield
