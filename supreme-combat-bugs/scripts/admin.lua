local D = require("scripts.decisions")
local S = require("scripts.strategy")
local raids = require("scripts.raids")
local worlds = require("scripts.worlds")
local admin = {}

local name = "bug-advanced"
local range = 256
local attempts = 4
local interval = 60

local function text(key, ...)
  return { "scb-admin." .. key, ... }
end

local function parse(input, player)
  if #input > 256 then
    return
  end
  local action, arg = input:match("^%s*(%S*)%s*(.-)%s*$")
  if action == "" or action == "help" then
    return
  end
  if action == "status" or action == "recall" then
    return action, arg
  end
  if action ~= "raid" then
    return
  end
  if arg == "" then
    return action, ""
  end
  if arg == "here" and player then
    return action, "", player.physical_position
  end
  local first, second, surface = arg:match("^(%S+)%s+(%S+)%s*(.*)$")
  if not first or not first:match("^[+-]?%d+$") or not second:match("^[+-]?%d+$") then
    return
  end
  local x, y = tonumber(first), tonumber(second)
  if math.abs(x) <= 1000000 and math.abs(y) <= 1000000 then
    return action, surface, { x = x, y = y }
  end
end

local function available(state, hostile)
  local options = state.options
  if storage.reservation_check == false then
    return "reservations"
  end
  if state.surface.peaceful_mode or not hostile() then
    return "peaceful"
  end
  if options.level == 0 or not options.raids or not (options.scout or options.patrol) then
    return "disabled"
  end
  if state.paused or #state.order == 0 then
    return "discovering"
  end
end

local function candidates(state, point, tick)
  local list = {}
  for _, id in ipairs(state.order) do
    local home = state.homes[id]
    local nest = home.nest
    if
      nest.valid
      and nest.surface == state.surface
      and nest.force.name == "enemy"
      and state.catalog.accepts[nest.name]
      and raids.ready(home, tick, state.options, point)
    then
      local distance = point and D.distance(nest.position, point) or 0
      if distance <= range ^ 2 then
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

local function launch(state, point, tick)
  if point and not S.area_open(state.fronts, point, tick) then
    return text("recovering")
  end
  local primary = storage.recon
  if tick < (primary.next_request or 0) then
    return text("wait")
  end
  primary.next_request = tick + interval
  local list = candidates(state, point, tick)
  if #list == 0 then
    return point and text("no-nest", range) or text("no-report")
  end

  -- Route probes belong to the scheduled update, even when an admin starts a raid.
  local previous = state.probes
  state.probes = 0
  local request = { point = point }
  for i = 1, math.min(#list, attempts) do
    local sent, count = raids.dispatch(state, list[i].home, tick, state.options, request)
    if sent then
      state.probes = previous
      return text("started", count)
    end
  end
  state.probes = previous
  return text("unavailable", S.min_party, state.options.reserve)
end

local function current(state)
  for _, raid in ipairs(state.raids) do
    if raid.manual then
      return raid
    end
  end
end

local function run(event, player, hostile)
  local action, location, point = parse(event.parameter or "", player)
  if not action then
    return text("help")
  end
  local planet = game.planets.nauvis
  local surface = player and player.physical_surface or planet and planet.surface
  if location ~= "" then
    surface = game.surfaces[location]
  end
  local state = surface and surface.valid and worlds.find(surface)
  if not state then
    return text("surface")
  end
  local raid = current(state)
  local returning = raid and (raid.recalled or raid.phase == "withdraw" or raid.phase == "regroup")
  if action == "recall" then
    if not raid or returning then
      return text(returning and "returning" or "none")
    end
    raid.recalled = true
    return text("recalled")
  end
  local blocked = available(state, hostile)
  local _, room, count = worlds.capacity(state)
  if action == "status" then
    local phase = raid and (returning and "returning" or raid.phase) or blocked or "none"
    return text("status", text(phase), count, state.options.limits.fronts)
  end
  if blocked or raid or not room then
    return text(blocked or (raid and "busy" or "limit"))
  end
  if point then
    local chunk = { math.floor(point.x / 32), math.floor(point.y / 32) }
    if
      not surface.is_chunk_generated(chunk)
      or player and not player.force.is_chunk_charted(surface, chunk)
    then
      return text("uncharted")
    end
  end
  return launch(state, point, event.tick)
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
