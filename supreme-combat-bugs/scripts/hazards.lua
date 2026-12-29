local D = require("scripts.decisions")
local hazards = {}

local function applies(rule, source, target)
  if rule == "enemy" then
    return source.is_enemy(target)
  elseif rule == "ally" then
    return not source.is_enemy(target)
  elseif rule == "friend" then
    return source.is_friend(target)
  elseif rule == "not-friend" then
    return not source.is_friend(target)
  elseif rule == "same" then
    return source == target
  elseif rule == "not-same" then
    return source ~= target
  end
  return rule == "all"
end

local function matches(mask, targets)
  if not mask or not next(mask) then
    return true
  end
  for name in pairs(mask) do
    if targets[name] then
      return true
    end
  end
  return false
end

local function harmful(damage, resistances)
  if not damage or damage.amount <= 0 then
    return false
  end
  local resistance = resistances and resistances[damage.type]
  return not resistance or resistance.percent < 1
end

local function hurts(action, fire, unit, resistances)
  if action.type ~= "direct" or action.probability == 0 or not action.action_delivery then
    return false
  end
  if action.filter_enabled then
    if not applies(action.force, fire.force, unit.force) then
      return false
    end
    if not matches(action.trigger_target_mask, unit.prototype.trigger_target_mask) then
      return false
    end
  end
  local deliveries = action.action_delivery
  for i = 1, math.min(4, #deliveries) do
    local delivery = deliveries[i]
    if delivery.type == "instant" then
      local effects = delivery.target_effects
      for j = 1, math.min(8, #effects) do
        local effect = effects[j]
        if
          effect.type == "damage"
          and effect.probability > 0
          and harmful(effect.damage, resistances)
        then
          return true
        end
      end
    end
  end
  return false
end

local function dangerous(fire, unit, resistances)
  local prototype = fire.prototype
  if harmful(prototype.damage_per_tick, resistances) then
    return true
  end
  local actions = prototype.on_damage_tick_effect
  if actions then
    for i = 1, math.min(4, #actions) do
      if hurts(actions[i], fire, unit, resistances) then
        return true
      end
    end
  end
  return false
end

function hazards.nearby(unit, origin)
  local found = unit.surface.find_entities_filtered({
    position = origin,
    radius = D.sight,
    type = "fire",
    limit = 12,
  })
  if #found == 0 then
    return
  end
  local resistances = unit.prototype.resistances
  local patches
  for _, fire in ipairs(found) do
    if fire.valid and dangerous(fire, unit, resistances) then
      if not patches then
        local edge = unit.prototype.collision_box.right_bottom
        local margin = math.min(1.5, math.max(edge.x, edge.y))
        patches = { clearance = (2 + margin) ^ 2 }
      end
      patches[#patches + 1] = fire.position
    end
  end
  return patches
end

function hazards.crossing(patches, start, goal, radius)
  local length = math.sqrt(D.distance(start, goal))
  if length <= radius then
    return
  end
  local dx, dy = (goal.x - start.x) / length, (goal.y - start.y) / length
  local reach = math.min(9, length - radius)
  local nearest
  for _, point in ipairs(patches) do
    local x, y = point.x - start.x, point.y - start.y
    local ahead = x * dx + y * dy
    if ahead > 0 and (not nearest or ahead < nearest) then
      local past = math.max(0, ahead - reach)
      if (x * dy - y * dx) ^ 2 + past ^ 2 < patches.clearance then
        nearest = ahead
      end
    end
  end
  return nearest
end

return hazards
