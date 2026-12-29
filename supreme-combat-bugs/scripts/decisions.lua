local D = {
  interval = 10,
  home_limit = 192,
  job_batch = 6,
  discovery_batch = 4,
  home_radius = 16,
  sight = 12,
  relay_radius = 96,
  handoff_radius = 42,
  report_life = 10800,
  verify_after = 3600,
  relay_delay = 600,
  report_limit = 4,
  cooldown = 1800,
  chase_time = 240,
  return_time = 1800,
  stall_time = 360,
}

local diagonal = math.sqrt(0.5)
local bearings = {
  { 1, 0 },
  { diagonal, diagonal },
  { 0, 1 },
  { -diagonal, diagonal },
  { -1, 0 },
  { -diagonal, -diagonal },
  { 0, -1 },
  { diagonal, -diagonal },
}

function D.level(factor, minimum, maximum)
  local level = 1 + math.floor(factor * 5)
  return math.min(maximum, math.max(minimum, level))
end

function D.aggression(base, target, evolution, threshold)
  local percent = base
  if evolution then
    local progress = math.min(1, math.max(0, evolution * 100 / threshold))
    percent = math.floor(base + (target - base) * progress + 0.5)
  end
  local caution = math.max(0, 100 - percent)
  local boldness = math.max(0, percent - 100)
  local delay = 100 + caution - boldness / 2
  return {
    percent = percent,
    scaled = evolution ~= nil,
    pollution = delay / 100,
    recon_wait = D.cooldown * delay / 100,
    minimum_score = 20 + (16 * caution - 8 * boldness) / 100,
    recovery_percent = 100 + caution,
  }
end

local standard = D.aggression(100)

function D.policy(options, request)
  return not request and options.aggression or standard
end

function D.stale(report, options, tick)
  local delay = math.max(0, D.policy(options).recon_wait - D.cooldown)
  return tick - report.seen >= D.verify_after + delay
end

function D.distance(a, b)
  local x, y = a.x - b.x, a.y - b.y
  return x * x + y * y
end

function D.point(origin, bearing, radius)
  local direction = bearings[(bearing - 1) % 8 + 1]
  return { x = origin.x + direction[1] * radius, y = origin.y + direction[2] * radius }
end

function D.confidence(report, tick)
  local remaining = report.seen + D.report_life - tick
  return math.max(0, remaining / D.report_life) * (report.shared and 0.6 or 1)
end

function D.expire(reports, tick)
  for i = #reports, 1, -1 do
    if D.confidence(reports[i], tick) == 0 then
      table.remove(reports, i)
    end
  end
end

function D.remember(reports, report, tick)
  if D.confidence(report, tick) == 0 then
    return false
  end
  D.expire(reports, tick)
  for i, old in ipairs(reports) do
    if D.distance(old.point, report.point) <= 12 ^ 2 then
      if old.seen >= report.seen then
        return false
      end
      table.remove(reports, i)
      break
    end
  end
  if #reports >= D.report_limit then
    local weakest = 1
    for i = 2, #reports do
      if D.confidence(reports[i], tick) < D.confidence(reports[weakest], tick) then
        weakest = i
      end
    end
    if D.confidence(report, tick) < D.confidence(reports[weakest], tick) then
      return false
    end
    table.remove(reports, weakest)
  end
  reports[#reports + 1] = report
  return true
end

function D.score(point, pollution, reports, tick, patrol)
  local value = math.min(8, math.sqrt(math.max(0, pollution)))
  for _, report in ipairs(reports) do
    local confidence = D.confidence(report, tick)
    local weight = 1 / (1 + D.distance(point, report.point) / 1024)
    if report.kind == "turret" then
      value = value - 18 * confidence * weight
    elseif patrol and report.kind == "intruder" then
      value = value + 12 * confidence * weight
    elseif report.kind == "industry" or report.kind == "wall" then
      value = value + (5 - 11 * confidence) * weight * confidence
    else
      value = value - 5 * confidence * weight
    end
  end
  return value
end

function D.pursuit_allowed(home, point, radius, tick, deadline)
  return tick < deadline and D.distance(home, point) <= radius * radius
end

function D.notify(mode, role, tick, due)
  return tick >= (due or 0) and (mode == "all" or (mode == "scouts" and role == "scout"))
end

return D
