local D = require("scripts.decisions")
local hive = {}

local function insert(list, distances, home, distance, limit)
  local i = #list + 1
  while i > 1 do
    local prior = distances[i - 1]
    if prior < distance or prior == distance and list[i - 1].id < home.id then
      break
    end
    if i <= limit then
      list[i], distances[i] = list[i - 1], prior
    end
    i = i - 1
  end
  if i <= limit then
    list[i], distances[i] = home, distance
  end
end

function hive.neighbours(state, home, eligible, tick)
  local nest, list, distances = home.nest, {}, {}
  local limit = state.options and state.options.hive and 3 or 1
  local origin = nest.position
  for _, id in ipairs(state.order) do
    local other = state.homes[id]
    local peer = other.nest
    if peer ~= nest and peer.valid and (not eligible or eligible(other, tick)) then
      local distance = D.distance(origin, peer.position)
      if
        distance <= D.relay_radius ^ 2
        and peer.surface == nest.surface
        and peer.force == nest.force
      then
        insert(list, distances, other, distance, limit)
      end
    end
  end
  return list
end

local function known(home, report)
  for _, local_report in ipairs(home.reports) do
    if
      local_report.seen >= report.seen
      and D.distance(local_report.point, report.point) <= D.sight ^ 2
    then
      return true
    end
  end
end

function hive.broadcast(peers, report, options, tick)
  if not options or not options.hive or D.confidence(report, tick) == 0 then
    return
  end
  local assigned = false
  for i = 2, #peers do
    local peer = peers[i]
    local old = peer.signal
    if (not old or old.seen < report.seen) and not known(peer, report) then
      if report.kind == "clear" then
        if old and D.distance(old.point, report.point) <= D.sight ^ 2 then
          peer.signal = nil
        end
      elseif report.kind ~= "intruder" then
        local check = not assigned
          and not report.confirmation
          and options.survey
          and not peer.raid
          and tick >= peer.alarm
          and D.distance(peer.nest.position, report.point) >= 16 ^ 2
          and D.distance(peer.nest.position, report.point) <= (options.distance + 6) ^ 2
        peer.signal =
          { point = report.point, seen = report.seen, kind = report.kind, check = check }
        if check then
          assigned = true
        end
      end
    end
  end
end

function hive.expire(home, options, tick)
  local signal = home.signal
  if signal then
    if not options.hive or D.confidence(signal, tick) == 0 or known(home, signal) then
      home.signal = nil
    elseif not options.survey then
      signal.check = nil
    end
  end
  if not options.hive or not options.assistance or tick >= (home.defending or 0) then
    home.defending = nil
  end
end

function hive.covered(state, home, point)
  if not state.options.hive then
    return false
  end
  for _, job in ipairs(state.jobs) do
    if
      job.role == "scout"
      and job.phase == "out"
      and job.sector
      and D.distance(point, job.sector) <= 16 ^ 2
      and job.nest.valid
      and job.nest.surface == home.nest.surface
      and job.nest.force == home.nest.force
      and D.distance(job.nest.position, home.nest.position) <= D.relay_radius ^ 2
    then
      return true
    end
  end
  return false
end

return hive
