local D = require("scripts.decisions")
local hive = require("scripts.hive")
local memory = require("scripts.memory")
local survey = {}

local function recent(home, point, since)
  for _, report in ipairs(home.reports) do
    if not report.shared and report.seen > since then
      local observer = report.observer or report.kind == "clear" and report.point
      if observer and D.distance(observer, point) <= D.sight ^ 2 then
        return true
      end
    end
  end
end

local function lead(home, options, tick)
  local origin = home.nest.position
  local best, priority
  local function consider(record, value)
    if record.checked or priority and priority >= value then
      return
    end
    local distance = D.distance(origin, record.point)
    if
      distance >= 16 ^ 2
      and distance <= (options.distance + 6) ^ 2
      and not recent(home, record.point, record.seen or record.tick)
    then
      best, priority = record, value
    end
  end
  if options.hive and home.signal and home.signal.check and D.confidence(home.signal, tick) > 0 then
    consider(home.signal, home.signal.kind == "turret" and 7 or 5)
  end
  for i = #home.reports, 1, -1 do
    local report = home.reports[i]
    if report.kind ~= "clear" and report.kind ~= "intruder" and D.confidence(report, tick) > 0 then
      if memory.needs_check(home, options, report.point, report, tick) then
        consider(report, 6)
      elseif D.stale(report, options, tick) then
        consider(report, report.kind == "industry" and 4 or 3)
      end
    end
  end
  if options.adaptive and home.lessons then
    for i = #home.lessons, 1, -1 do
      local lesson = home.lessons[i]
      if
        lesson.reason
        and not lesson.shared
        and tick < lesson.tick + options.memory
        and tick > lesson.tick + D.relay_delay
      then
        consider(lesson, lesson.reason == "breach" and 2 or 1)
      end
    end
  end
  return best
end

local function usable(home, point, radius)
  return D.distance(home.nest.position, point) <= radius ^ 2
    and home.nest.surface.is_chunk_generated({ math.floor(point.x / 32), math.floor(point.y / 32) })
end

function survey.destination(state, home, tick)
  local options = state.options
  local record = lead(home, options, tick)
  if not record or options.hive and hive.covered(hive.sectors(state, home), record.point) then
    return
  end
  local origin, p = home.nest.position, record.point
  local length = math.sqrt(D.distance(origin, p))
  local dx, dy = (p.x - origin.x) / length, (p.y - origin.y) / length
  local guarded = record.kind == "turret"
    or record.reason == "guarded"
    or memory.danger(home, options, p, tick) > 4
  local back, side = guarded and 10 or 7, guarded and 3 or 5
  local previous = record.observer or record.route
  local best, cost
  for sign = -1, 1, 2 do
    local point = {
      x = p.x - back * dx - sign * side * dy,
      y = p.y - back * dy + sign * side * dx,
    }
    if usable(home, point, options.distance) then
      local risk = memory.danger(home, options, point, tick)
      if previous then
        risk = risk - math.min(4, D.distance(point, previous) / 25)
      end
      if not cost or risk < cost then
        best, cost = point, risk
      end
    end
  end
  return best, record
end

local function direction(job, observation, x, y)
  local wall, nearest, score = nil, nil, 0
  local start = job.unit.position
  for _, site in ipairs(observation.sites) do
    if site.kind == "wall" then
      local p = site.point
      local distance = D.distance(start, p)
      if not nearest or distance < nearest then
        wall, nearest = p, distance
      end
      local side = (p.x - start.x) * x + (p.y - start.y) * y
      if math.abs(side) > 0.5 then
        score = score + (side > 0 and 1 or -1)
      end
    end
  end
  if not wall then
    return
  end
  if job.perimeter then
    return job.perimeter, math.sqrt(nearest)
  end
  for _, site in ipairs(observation.sites) do
    if site.kind == "wall" and site.point ~= wall then
      local p = site.point
      local distance = D.distance(p, wall)
      if distance > 0 and distance <= 1.5 then
        local scale = math.sqrt(distance)
        local a, b = (p.x - wall.x) / scale, (p.y - wall.y) / scale
        local dot = a * x + b * y
        if math.abs(dot) >= 0.7 then
          x, y = dot > 0 and a or -a, dot > 0 and b or -b
          break
        end
      end
    end
  end
  local sign = score == 0 and (job.id % 2 == 0 and 1 or -1) or (score < 0 and 1 or -1)
  return { x = x * sign, y = y * sign }, math.sqrt(nearest)
end

function survey.edge(job, contact, x, y, options)
  if job.manual or not options.survey or not contact or not contact.sites then
    return
  end
  local step, distance = direction(job, contact, -y, x)
  if not step then
    return
  end
  local p = job.unit.position
  local adjust = math.min(2, math.max(-1, distance - 9))
  return { x = p.x + step.x * 8 + x * adjust, y = p.y + step.y * 8 + y * adjust }, step
end

return survey
