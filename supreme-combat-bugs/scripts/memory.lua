local D = require("scripts.decisions")
local memory = {}

local limit = 8
local function fade(record, tick, options)
  return math.max(0, 1 - (tick - record.tick) / options.memory)
end

function memory.trim(home, options, tick)
  if not options.adaptive then
    home.lessons, home.losses, home.pending_lesson = nil, nil, nil
    return
  end
  if home.lessons then
    for i = #home.lessons, 1, -1 do
      local record = home.lessons[i]
      if
        (record.shared and not options.sharing)
        or (record.regional and not options.hive)
        or fade(record, tick, options) <= 0
      then
        table.remove(home.lessons, i)
      end
    end
  end
  if home.losses then
    for bearing, record in pairs(home.losses) do
      if fade(record, tick, options) <= 0 then
        home.losses[bearing] = nil
      end
    end
  end
end

function memory.recon(home, job, options, tick)
  if not options or not options.adaptive or job.role ~= "scout" then
    return
  end
  local bearing = job.bearing % 8
  if job.returned and not job.stalled then
    if home.losses then
      home.losses[bearing] = nil
    end
  elseif not job.unit.valid or job.stalled then
    home.losses = home.losses or {}
    local old = home.losses[bearing]
    local count = old and old.count * fade(old, tick, options) or 0
    home.losses[bearing] = { tick = tick, count = math.min(3, count + 1) }
  end
end

local function store(home, record, options, tick)
  if fade(record, tick, options) <= 0 then
    return
  end
  local lessons = home.lessons or {}
  home.lessons = lessons
  for i = #lessons, 1, -1 do
    local old = lessons[i]
    if D.distance(old.point, record.point) <= 8 ^ 2 then
      if
        old.tick >= record.tick
        or record.shared and not old.shared and fade(old, tick, options) > 0.5
      then
        return
      end
      if not record.shared and not old.shared and record.value < 0 and old.value < 0 then
        record.value = math.max(-44, record.value + old.value * fade(old, tick, options))
        record.repeated = true
      end
      table.remove(lessons, i)
    end
  end
  if #lessons == limit then
    table.remove(lessons, 1)
  end
  lessons[#lessons + 1] = record
end

local function result(raid, returned, success, costly)
  if success then
    return "breach"
  elseif returned and raid.repaired_at then
    return "repairs"
  elseif returned and (raid.guns or 0) > 0 then
    return "guarded"
  elseif costly then
    return "losses"
  end
  return "withdrawal"
end

function memory.outcome(home, raid, tick, options)
  if not options.adaptive or raid.recalled then
    return
  end
  local sent = raid.committed or raid.started
  local costly = (raid.losses or 0) * 2 >= sent
  local returned = raid.returns and raid.returns[home.id]
  local success = returned and raid.complete and not costly
  if not returned and not costly then
    return
  end
  local record = {
    point = returned and raid.front.breach or raid.front.point,
    route = returned and raid.fallback or nil,
    tick = tick,
    value = success and 14 or costly and -28 or -18,
    reason = result(raid, returned, success, costly),
  }
  store(home, record, options, tick)
  if options.sharing and returned and not raid.partner and not raid.front.donors then
    home.pending_lesson = record
  end
end

function memory.share(home, record, options, tick, regional)
  store(home, {
    tick = record.tick,
    point = record.point,
    route = record.route,
    value = record.value * 0.6,
    shared = true,
    regional = regional,
    reason = record.reason,
    repeated = record.repeated,
  }, options, tick)
end

function memory.needs_check(home, options, point, report, tick)
  local warning = options.hive and home.signal
  if
    warning
    and warning.kind == "turret"
    and warning.seen > report.seen
    and D.confidence(warning, tick) > 0
    and D.distance(warning.point, point) <= D.sight ^ 2
  then
    return true
  end
  if not options.adaptive or not home.lessons then
    return false
  end
  for _, lesson in ipairs(home.lessons) do
    if
      (lesson.repeated or lesson.reason == "guarded" or lesson.reason == "repairs")
      and (report.shared or report.seen <= lesson.tick)
      and D.distance(point, lesson.point) <= D.sight ^ 2
      and fade(lesson, tick, options) > 0
    then
      return true
    end
  end
  return false
end

function memory.bias(home, options, point, tick, bearing)
  if not options or not options.adaptive then
    return 0
  end
  local loss = bearing and home.losses and home.losses[bearing]
  local score = loss and -8 * loss.count * fade(loss, tick, options) or 0
  if home.lessons then
    local radius = bearing and 40 or 20
    for _, record in ipairs(home.lessons) do
      local weight = 1 - D.distance(point, record.point) / radius ^ 2
      if weight > 0 then
        score = score + record.value * weight * fade(record, tick, options)
      end
    end
  end
  return math.max(-44, math.min(16, score))
end

function memory.danger(home, options, point, tick)
  local cost = 0
  local warning = options.hive and home.signal
  if warning and warning.kind == "turret" then
    cost = math.max(0, 22 - math.sqrt(D.distance(warning.point, point)))
      * D.confidence(warning, tick)
  end
  if options.adaptive and home.lessons then
    for _, record in ipairs(home.lessons) do
      if record.route and record.value < 0 then
        local weight = 1 - D.distance(record.route, point) / 16 ^ 2
        if weight > 0 then
          cost = math.max(cost, -record.value * weight * fade(record, tick, options))
        end
      end
    end
  end
  return cost
end

return memory
