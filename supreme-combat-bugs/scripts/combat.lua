local D = require("scripts.decisions")
local orders = require("scripts.orders")
local combat = {}

local cover, firing_cover, include_nature

local function barriers()
  if cover then
    return cover
  end
  cover = { "stone-wall", "gate" }
  if settings.startup["scb-modded-walls"].value then
    local types = { { filter = "type", type = "wall" }, { filter = "type", type = "gate" } }
    for name, entity in pairs(prototypes.get_entity_filtered(types)) do
      if
        name ~= "stone-wall"
        and name ~= "gate"
        and entity.collision_mask.layers.scb_spitter_cover
      then
        cover[#cover + 1] = name
      end
    end
  end
  local shield = prototypes.entity["shield-projector-barrier"]
  if shield and shield.collision_mask.layers.scb_spitter_cover then
    cover[#cover + 1] = shield.name
  end
  return cover
end

local function sight_lines()
  if firing_cover then
    return firing_cover, include_nature
  end
  local types = {}
  local nature = settings.startup["scb-natural-cover"].value
  if nature then
    types[#types + 1] = { filter = "type", type = "tree" }
    types[#types + 1] = { filter = "type", type = "simple-entity" }
  end
  if settings.startup["scb-extended-weapons"].value then
    for _, id in ipairs({ "ammo-turret", "electric-turret", "fluid-turret", "artillery-turret" }) do
      types[#types + 1] = { filter = "type", type = id }
    end
  end
  firing_cover, include_nature = barriers(), nature
  if #types > 0 then
    local names = {}
    for _, name in ipairs(firing_cover) do
      names[#names + 1] = name
    end
    for name, entity in pairs(prototypes.get_entity_filtered(types)) do
      local layers = entity.collision_mask.layers
      if layers.scb_natural_cover or layers.projectile then
        names[#names + 1] = name
      end
    end
    firing_cover = names
  end
  return firing_cover, include_nature
end

local cover_limit = 20
local side_steps = { 2, -2, 4, -4 }
local firing_steps = { 3, -3, 5, -5 }

local function interval(start, delta, low, high)
  low, high = low - 0.22, high + 0.22
  if delta == 0 then
    if start < low or start > high then
      return 1, 0
    end
    return 0, 1
  end
  local a, b = (low - start) / delta, (high - start) / delta
  return math.min(a, b), math.max(a, b)
end

local function obstructed(origin, target, walls, goal)
  local dx, dy = target.x - origin.x, target.y - origin.y
  local length = dx * dx + dy * dy
  for _, wall in ipairs(walls) do
    if wall ~= goal and (wall.type ~= "gate" or not wall.is_opened()) then
      if wall.name == "stone-wall" or wall.name == "gate" then
        local point = wall.position
        local x, y = point.x - origin.x, point.y - origin.y
        local along = x * dx + y * dy
        if along > 0 and along < length and (x * dy - y * dx) ^ 2 <= length * 0.5 then
          return true
        end
      else
        local box = wall.bounding_box
        local x1, x2 = interval(origin.x, dx, box.left_top.x, box.right_bottom.x)
        local y1, y2 = interval(origin.y, dy, box.left_top.y, box.right_bottom.y)
        if math.max(0, x1, y1) <= math.min(1, x2, y2) then
          return true
        end
      end
    end
  end
  return false
end

local structures = { "wall", "gate" }

function combat.open_lane(surface, first, breach, goal)
  local walls = surface.find_entities_filtered({
    type = structures,
    area = {
      { math.min(first.x, breach.x, goal.x) - 0.5, math.min(first.y, breach.y, goal.y) - 0.5 },
      { math.max(first.x, breach.x, goal.x) + 0.5, math.max(first.y, breach.y, goal.y) + 0.5 },
    },
    limit = cover_limit,
  })
  if #walls >= cover_limit then
    return false
  end
  for _, wall in ipairs(walls) do
    if D.distance(wall.position, first) < 0.5 or D.distance(wall.position, breach) < 0.5 then
      return false
    end
  end
  return not obstructed(first, breach, walls) and not obstructed(breach, goal, walls)
end

local function crowded(raid, member, point, distance)
  for _, other in ipairs(raid.members) do
    if other ~= member and not other.returning and not other.ranged and not other.joining then
      local p = other.shift and other.goal or other.unit.position
      if D.distance(point, p) < 2.25 then
        if not distance then
          return true
        end
        local ahead = D.distance(p, raid.objective.point)
        if ahead < distance or (ahead == distance and other.id < member.id) then
          return true
        end
      end
    end
  end
  return false
end

local function sidestep(state, raid, member, origin, goal, distance)
  local surface = member.surface
  local names, nature = barriers(), false
  if member.ranged then
    names, nature = sight_lines()
  end
  local rule = state.rule
  local forces = rule and rule.targets or "player"
  if nature then
    forces = rule and rule.cover or { "player", "neutral" }
  end
  local walls = surface.find_entities_filtered({
    name = names,
    position = origin,
    radius = D.sight,
    force = forces,
    limit = cover_limit,
  })
  if #walls >= cover_limit then
    return
  end
  if member.ranged and not obstructed(origin, goal, walls, raid.target) then
    return
  end
  local dx, dy = (goal.x - origin.x) / distance, (goal.y - origin.y) / distance
  local ahead = member.ranged and 0 or math.min(3, distance - 1.5)
  local direction = member.id % 2 == 0 and 1 or -1
  for _, offset in ipairs(member.ranged and firing_steps or side_steps) do
    local side = direction * offset
    local point = {
      x = origin.x + dx * ahead - dy * side,
      y = origin.y + dy * ahead + dx * side,
    }
    if
      D.distance(point, goal) <= D.sight ^ 2
      and not obstructed(origin, point, walls)
      and not obstructed(point, goal, walls, raid.target)
      and (member.ranged or not crowded(raid, member, point))
      and surface.is_chunk_generated({ math.floor(point.x / 32), math.floor(point.y / 32) })
      and not surface.entity_prototype_collides(member.unit.name, point, false)
    then
      return point
    end
  end
end

local function needs_move(raid, member, options, tick)
  if member.returning or member.joining or member.shift then
    return
  end
  if tick < (member.next_move or 0) or (member.moves or 0) >= 2 then
    return
  end
  local p, goal = member.unit.position, raid.objective.point
  local distance = D.distance(p, goal)
  if member.holding then
    if member.retry_at and tick >= member.retry_at and (member.retries or 0) < 2 then
      return not member.ranged
        and options.spacing
        and distance >= 0.5 ^ 2
        and distance <= 7 ^ 2
        and "spacing"
    end
    return
  end
  if distance < 2 ^ 2 or distance > D.sight ^ 2 then
    return
  end
  if member.ranged then
    if not options.positioning then
      return
    end
    local size = member.unit.name:match("^(.+)%-spitter$")
    return size and prototypes.entity["scb-" .. size .. "-spit"] and "positioning"
  end
  if options.spacing and distance <= 7 ^ 2 and crowded(raid, member, p, distance) then
    return "spacing"
  end
end

function combat.position(state, raid, tick)
  local options = state.options
  if not (options.spacing or options.positioning) or state.probes <= 0 then
    return
  end
  local count = #raid.members
  for _ = 1, count do
    raid.cursor = (raid.cursor or 0) % count + 1
    local member = raid.members[raid.cursor]
    local kind = needs_move(raid, member, options, tick)
    if kind then
      state.probes = state.probes - 1
      local p, goal = member.unit.position, raid.objective.point
      local point = sidestep(state, raid, member, p, goal, math.sqrt(D.distance(p, goal)))
      member.next_move = tick + 90
      if point then
        if member.holding then
          member.holding, member.retry_at = nil, nil
          member.retries = (member.retries or 0) + 1
        end
        member.shift, member.until_tick = kind, tick + (member.ranged and 180 or 90)
        member.moves = (member.moves or 0) + 1
        orders.walk(member, point, "adjust", tick, 0.5)
      end
      return
    end
  end
end

function combat.resume(member, raid, options, tick)
  if
    member.holding
    or tick >= member.until_tick
    or not options[member.shift]
    or D.distance(member.unit.position, member.goal) <= (member.ranged and 0.36 or 1)
  then
    member.shift, member.until_tick = nil, nil
    member.next_move = tick + 90
    orders.attack(member, raid.target, raid.coordinated)
  end
end

function combat.watch(raid, report, entities, tick)
  if raid.legacy or raid.objective.kind ~= "wall" or not report.observer then
    return
  end
  local gaps = {}
  for i, site in ipairs(report.sites) do
    if
      site.kind == "wall"
      and entities[i] ~= raid.target
      and D.distance(site.point, raid.objective.point) <= 4 ^ 2
    then
      gaps[#gaps + 1] = { wall = entities[i], point = site.point }
      if #gaps == 4 then
        break
      end
    end
  end
  if #gaps > 0 then
    raid.gaps, raid.check_gap = gaps, tick + 60
  end
end

function combat.opening(raid, lead, tick)
  if not raid.gaps or tick < raid.check_gap then
    return
  end
  raid.check_gap = tick + 60
  for i = #raid.gaps, 1, -1 do
    local gap = raid.gaps[i]
    if D.distance(lead.unit.position, gap.point) <= D.sight ^ 2 and not gap.wall.valid then
      table.remove(raid.gaps, i)
      return gap.point
    end
  end
end

return combat
