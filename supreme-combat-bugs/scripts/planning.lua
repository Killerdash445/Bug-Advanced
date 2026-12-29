local D = require("scripts.decisions")
local planning = {}

local function stronger(a, b)
  if a.health == b.health then
    return a.unit_number < b.unit_number
  end
  return a.health > b.health
end

function planning.ranged(name, role)
  if role then
    return role == "ranged" or role == "siege"
  end
  return name and name:sub(-8) == "-spitter"
end

function planning.rank(units, roles)
  local front, support = {}, {}
  for _, unit in ipairs(units) do
    if unit.health >= unit.max_health * 0.8 then
      local role = roles and roles[unit.name]
      local group = planning.ranged(unit.name, role) and support or front
      group[#group + 1] = unit
    end
  end
  table.sort(front, function(a, b)
    if roles and (roles[a.name] == "heavy") ~= (roles[b.name] == "heavy") then
      return roles[a.name] == "heavy"
    end
    return stronger(a, b)
  end)
  table.sort(support, stronger)
  local ranked = {}
  local melee, ranged = 1, 1
  for i = 1, #front + #support do
    if support[ranged] and (not front[melee] or i % 3 == 2) then
      ranked[i], ranged = support[ranged], ranged + 1
    else
      ranked[i], melee = front[melee], melee + 1
    end
  end
  return ranked
end

function planning.breach(site, report, origin, priorities)
  if not report.observer then
    return 0
  end
  local p = site.point
  local x, y = p.x - origin.x, p.y - origin.y
  local length = math.sqrt(x * x + y * y)
  if length < 1 then
    return 0
  end
  local best = 0
  for _, next_site in ipairs(report.sites) do
    local value = priorities[next_site.type]
    if value and next_site.health and next_site.kind == "industry" then
      local dx, dy = next_site.point.x - p.x, next_site.point.y - p.y
      local depth, side = (x * dx + y * dy) / length, math.abs(x * dy - y * dx) / length
      if depth >= 1 and side <= 3 and dx * dx + dy * dy <= 81 then
        best = math.max(best, value * 0.7 - side * 3 - depth * 0.6)
      end
    end
  end
  return best
end

function planning.redirect(raid, options, tick, count, strength)
  return options.planning
    and options.level >= 4
    and options.targeting
    and not raid.legacy
    and not raid.redirected
    and not raid.front.inside
    and not raid.partner
    and not raid.front.donors
    and not raid.losses
    and count == #raid.members
    and count >= 2
    and count >= raid.started
    and strength >= count * 0.8
    and tick >= (raid.hit_until or 0)
    and tick + 180 < raid.deadline
end

function planning.approach(members, site, observer)
  local nearest = D.distance(site.point, observer)
  for _, member in ipairs(members) do
    local position = member.unit.position
    local range = D.distance(site.point, position)
    if range < nearest then
      nearest, observer = range, position
    end
  end
  return observer
end

function planning.alternative(site, objective, position, repaired)
  if not site.health or site.kind == "turret" then
    return false
  end
  local distance = D.distance(site.point, objective.point)
  if distance < 0.01 or distance > 6 ^ 2 or D.distance(site.point, position) > D.sight ^ 2 then
    return false
  end
  if repaired then
    return site.kind == "wall" and site.health <= repaired * 0.75
  end
  return site.kind == "wall" or site.kind == "industry"
end

return planning
