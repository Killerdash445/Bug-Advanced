local D = require("scripts.decisions")
local diagnostics = require("scripts.diagnostics")
local S = require("scripts.strategy")
local raids = require("scripts.raids")
local worlds = require("scripts.worlds")
local missions = require("scripts.missions")
local requests = require("scripts.requests")
local scaling = require("scripts.scaling")
local admin = {}

local name = "bug-advanced"
local range = scaling.command_range
local interval = 60

local function text(key, ...)
  return { "scb-admin." .. key, ... }
end

local function available(state, hostile, request)
  local options = state.options
  if storage.reservation_check == false then
    return "reservations"
  end
  if state.surface.peaceful_mode or not hostile(state) then
    return "peaceful"
  end
  if request.scout and (not options.scout or options.level == 0) then
    return "scouts-off"
  end
  local needs_raid = not request.scout or request.chain
  if
    options.level == 0
    or needs_raid and not options.raids
    or not (options.scout or options.patrol)
  then
    return "disabled"
  end
  if state.paused or #state.order == 0 then
    return "discovering"
  end
end

local function candidates(state, point, tick, radius)
  local list = {}
  for _, id in ipairs(state.order) do
    local home = state.homes[id]
    local nest = home.nest
    if
      nest.valid
      and nest.surface == state.surface
      and nest.force.name == (state.source or "enemy")
      and state.catalog.accepts[nest.name]
      and raids.ready(home, tick, state.options, point)
    then
      local distance = point and D.distance(nest.position, point) or 0
      if distance <= radius ^ 2 then
        list[#list + 1] = { home = home, distance = distance }
      end
    end
  end
  table.sort(list, function(a, b)
    if a.distance ~= b.distance then
      return a.distance < b.distance
    end
    return a.home.id < b.home.id
  end)
  return list
end

local function hive(state, request, tick, list)
  if state.options.hive_limit and not state.options.scale and not request.size then
    if not request.point then
      list = candidates(state, list[1].home.nest.position, tick, S.assembly_gap)
    end
    return { nests = list or candidates(state, request.point, tick, range), scans = 0 }
  end
end

local function shortage(state)
  local info = state.shortage
  if info.room < info.minimum then
    return text("short-cap", info.minimum, info.room)
  end
  return text("short-party", info.total, info.minimum, info.wanted)
end

local function launch(state, request, tick)
  local point, opts = request.point, state.options
  local maximum = opts.scale and opts.scale.maximum or opts.limits.size
  if request.size and request.size > maximum then
    return text("size", maximum)
  end
  if request.focus == "turret" and not opts.targeting then
    return text("targeting")
  end
  if
    point
    and (not request.scout or request.chain)
    and not S.area_open(state.fronts, point, tick)
  then
    return text("recovering")
  end
  local primary = storage.recon
  if tick < (primary.next_request or 0) then
    return text("wait")
  end
  primary.next_request = tick + interval
  local radius = request.range or request.scout and missions.range(opts) or range
  local list = candidates(state, point, tick, radius)
  if #list == 0 then
    return point and text("no-nest", radius) or text("no-report")
  end

  -- Route probes belong to the scheduled update, even when an admin starts a raid.
  local previous = state.probes
  state.shortage = nil
  state.probes = 0
  local pool = not request.scout and hive(state, request, tick, list)
  for i = 1, math.min(#list, S.command_nests) do
    local home = list[i].home
    local sent, count, _, nests
    if request.scout then
      sent = missions.dispatch(state, home, tick, opts, request)
    else
      sent, count, _, nests = raids.dispatch(state, home, tick, opts, request, pool)
    end
    if sent then
      state.probes = previous
      state.scout_result = nil
      if request.scout then
        return text(request.chain and "scout-first" or "sent")
      end
      if nests and nests > 1 then
        return text("hive-started", count, nests)
      end
      return text("started", count)
    end
    local short = state.shortage
    if short and (short.total > 0 or short.room < short.minimum) then
      state.probes = previous
      return shortage(state)
    end
  end
  state.probes = previous
  if state.shortage then
    return shortage(state)
  end
  if request.scout then
    return text("no-scout", opts.reserve)
  end
  if pool and pool.short and not pool.ready then
    return text("hive-short", math.min(opts.hive_limit, S.hive_minimum), opts.reserve)
  end
  return text("unavailable", S.min_party, opts.reserve)
end

local function current(state)
  for _, job in ipairs(state.jobs) do
    if job.manual then
      return job, true
    end
  end
  for _, raid in ipairs(state.raids) do
    if raid.manual then
      return raid
    end
  end
end

local function follow(state, job, tick)
  local request, opts = job.manual, state.options
  local home = state.homes[job.home]
  local _, room = worlds.capacity(state)
  if
    not room
    or not home
    or not job.report
    or not job.report.sites
    or not opts.raids
    or not opts.scout
    or opts.level == 0
    or not requests.authorised(request, state.surface)
    or (request.scaled and not opts.scale)
    or (request.size and request.size > (opts.scale and opts.scale.maximum or opts.limits.size))
    or (request.focus == "turret" and not opts.targeting)
    or D.distance(home.nest.position, request.point) > (request.range or missions.range(opts)) ^ 2
  then
    return false
  end
  return raids.dispatch(state, home, tick, opts, {
    mark = request.point,
    report = job.report,
    size = request.size,
    focus = request.focus,
    siege = request.siege,
    strength = request.strength,
    range = request.range,
  }, hive(state, request, tick))
end

function admin.completed(state, job, tick)
  if not job.returned or job.recalled then
    state.scout_result = "ended"
  elseif not job.manual.chain then
    state.scout_result = "delivered"
  elseif not follow(state, job, tick) then
    state.scout_result = "no-follow"
  else
    state.scout_result = nil
  end
  state.result_until = tick + 3600
end

local function phase(operation, scout)
  if operation.recalled or operation.phase == "regroup" or operation.phase == "withdraw" then
    return "returning"
  end
  if scout then
    if operation.phase == "home" then
      return "inbound"
    end
    return operation.sweeping and "sweep" or "scouting"
  end
  return operation.rally and "rally" or operation.phase
end

local function details(state, operation, tick)
  local plan = operation and operation.scale
  if plan then
    return text("muster", plan.guns, plan.wanted, operation.committed, #plan.sources, plan.waves)
  end
  if not operation and state.shortage and tick < state.shortage.expires then
    return shortage(state)
  end
  local config = state.options.scale
  if config then
    return text("budget", config.maximum, scaling.room(state.options.attacker_limit))
  end
  return text("ordinary", state.options.hive_limit or state.options.limits.size)
end

local function run(event, player, hostile)
  local request = requests.parse(event.parameter or "", player)
  if not request then
    return text("help")
  end
  if request.diagnostic then
    return diagnostics.run(request, player, hostile)
  end
  local planet = game.planets.nauvis
  local surface = player and player.physical_surface or planet and planet.surface
  if request.surface ~= "" then
    surface = game.surfaces[request.surface]
  end
  local state = surface and surface.valid and worlds.find(surface, request.source)
  if not state then
    return text(request.source and "faction" or "surface")
  end
  local operation, scout = current(state)
  local stage = operation and phase(operation, scout)
  if request.action == "recall" then
    if not operation or stage == "returning" then
      return text(stage or "none")
    end
    operation.recalled = true
    return text(scout and "cancelled" or "recalled")
  end
  local config = state.options.scale
  if not config and (request.strength or request.siege) then
    return text("scaling-off")
  end
  if config and request.action == "raid" and request.point and not request.immediate then
    if config.recon or request.siege then
      request.scout, request.chain, request.range = true, true, range
    end
  end
  request.scaled = config ~= nil and request.chain
  local blocked = available(state, hostile, request)
  local other, room, count = worlds.capacity(state)
  if request.action == "status" then
    local recent = state.scout_result and event.tick < state.result_until and state.scout_result
    local policy = D.policy(state.options)
    return text(
      "status",
      text(stage or recent or blocked or "none"),
      count,
      state.options.limits.fronts,
      request.source and (surface.name .. " · " .. request.source) or surface.name,
      state.options.level,
      policy.percent,
      text(policy.scaled and "scaled" or "fixed"),
      details(state, operation, event.tick)
    )
  end
  if blocked or operation then
    return text(blocked or "busy")
  end
  for _, other_state in ipairs(storage.worlds) do
    if other_state ~= state and other_state.surface == surface and current(other_state) then
      return text("other-mission", other_state.source)
    end
  end
  if (not request.scout or request.chain) and not room then
    return text("limit")
  end
  if request.point and not requests.charted(player, surface, request.point) then
    return text("uncharted")
  end
  if request.scout then
    if #state.jobs + other >= state.options.cap then
      return text("scout-limit")
    end
    request.player, request.force = player, player and player.force
  end
  return launch(state, request, event.tick)
end

function admin.register(hostile)
  if commands.commands[name] or commands.game_commands[name] then
    log("Bug Advanced: /bug-advanced is already registered")
    return
  end
  commands.add_command(name, text("help"), function(event)
    if event.player_index then
      local player = game.get_player(event.player_index)
      if player and player.valid then
        player.print(player.admin and run(event, player, hostile) or text("denied"))
      end
    else
      local reply = run(event, nil, hostile)
      rcon.print(reply)
      localised_print(reply)
    end
  end)
end

return admin
