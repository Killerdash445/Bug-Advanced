local masks = require("collision-mask-util")
local layer = "scb_spitter_cover"
local cover = {}

local function solid(entity)
  local box = entity.collision_box
  local mask = masks.get_mask(entity)
  if not box or not mask.layers.player or mask.colliding_with_tiles_only then
    return false
  end
  local a, b = box.left_top or box[1], box.right_bottom or box[2]
  return a and b and (a.x or a[1]) < (b.x or b[1]) and (a.y or a[2]) < (b.y or b[2])
end

local function barriers()
  local result = {}
  local modded = settings.startup["scb-modded-walls"].value
  for _, kind in ipairs({ "wall", "gate" }) do
    for name, entity in pairs(data.raw[kind] or {}) do
      if (name == "stone-wall" or name == "gate" or modded) and solid(entity) then
        result[#result + 1] = entity
      end
    end
  end
  if mods["shield-projector"] and settings.startup["scb-shield-cover"].value then
    local barrier = data.raw.car and data.raw.car["shield-projector-barrier"]
    if barrier then
      result[#result + 1] = barrier
    end
  end
  return result
end

local function rockets()
  local result = {}
  if not mods["combat-mechanics-overhaul"] and settings.startup["scb-rocket-cover"].value then
    for _, name in ipairs({ "rocket", "explosive-rocket" }) do
      local shot = data.raw.projectile[name]
      if
        shot
        and not shot.hit_collision_mask
        and not shot.force_condition
        and not shot.collision_box
      then
        result[#result + 1] = shot
      end
    end
  end
  return result
end

function cover.block(shot)
  shot.force_condition = "enemy"
  shot.hit_collision_mask = { layers = { [layer] = true } }
  shot.hit_at_collision_position = true
  -- Bridge the 0.42 tile gap between adjacent stone wall collision boxes.
  shot.collision_box = { { -0.22, -0.22 }, { 0.22, 0.22 } }
end

function cover.apply(changes)
  local missiles = rockets()
  if #changes == 0 and #missiles == 0 then
    return
  end
  local targets = barriers()
  if #targets == 0 or data.raw["collision-layer"][layer] then
    log("Bug Advanced: cover unavailable, preserving projectiles")
    return
  end
  data:extend({ { type = "collision-layer", name = layer } })
  for _, entity in ipairs(targets) do
    local mask = table.deepcopy(masks.get_mask(entity))
    mask.layers[layer] = true
    entity.collision_mask = mask
  end
  for _, shot in ipairs(missiles) do
    cover.block(shot)
  end
  for _, change in ipairs(changes) do
    cover.block(change.projectile)
    data:extend({ change.projectile })
    change.unit.attack_parameters = change.attack
  end
end

function cover.shotguns()
  if not settings.startup["scb-safe-shotguns"].value then
    return
  end
  for _, name in ipairs({ "shotgun-pellet", "piercing-shotgun-pellet" }) do
    local pellet = data.raw.projectile[name]
    if pellet and not pellet.force_condition and not pellet.hit_collision_mask then
      pellet.force_condition = "enemy"
    end
  end
end

return cover
