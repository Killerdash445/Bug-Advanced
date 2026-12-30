local S = require("scripts.strategy")
local scaling = require("scripts.scaling")
local requests = {}

local function options(request, args)
  local seen = {}
  for token in args:gmatch("%S+") do
    local key, value = token:match("^(%a+)=(%w+)$")
    if token == "immediate" or token == "siege" then
      key, value = "mode", token
    end
    if not key or seen[key] then
      return false
    end
    seen[key] = true
    if key == "size" and value:match("^%d+$") then
      request.size = tonumber(value)
      if request.size < S.min_party or request.size > scaling.maximum then
        return false
      end
    elseif key == "mode" and (value == "immediate" or value == "siege") then
      request[value] = true
    elseif key == "strength" and value:match("^%d+$") then
      request.strength = tonumber(value)
      if request.strength < 25 or request.strength > 200 then
        return false
      end
    elseif key == "focus" and (value == "wall" or value == "industry" or value == "turret") then
      request.focus = value
    elseif key == "then" and value == "raid" and request.scout then
      request.chain = true
    else
      return false
    end
  end
  if request.size and request.strength or request.scout and request.immediate then
    return false
  end
  return not request.scout
    or request.chain
    or not (request.size or request.focus or request.strength or request.siege)
end

local function target(request, arg, player)
  if arg == "here" and player then
    request.point = player.physical_position
    return true
  end
  if arg == "" then
    return not request.scout
  end
  local first, second, surface = arg:match("^(%S+)%s+(%S+)%s*(.*)$")
  if not first or not first:match("^[+-]?%d+$") or not second:match("^[+-]?%d+$") then
    return false
  end
  local x, y = tonumber(first), tonumber(second)
  if math.abs(x) > 1000000 or math.abs(y) > 1000000 then
    return false
  end
  request.point = { x = x, y = y }
  request.surface = surface
  return true
end

function requests.parse(input, player)
  if #input > 256 then
    return
  end
  local action, arg = input:match("^%s*(%S*)%s*(.-)%s*$")
  if (action == "compatibility" or action == "inspect" or action == "factions") and arg == "" then
    return { action = action, diagnostic = true }
  end
  if action == "species" then
    local ignored = arg == "ignored" or arg:match("^ignored%s+") ~= nil
    local value = ignored and arg:gsub("^ignored%s*", "") or arg
    if value == "" or value:match("^[1-9]%d?%d?$") then
      return { action = action, diagnostic = true, ignored = ignored, page = tonumber(value) or 1 }
    end
    return
  end
  local source
  local before, name = (" " .. arg):match("^(.-)%s+force=(.*)$")
  if before then
    if name == "" or name:find("=") then
      return
    end
    arg, source = before:match("^%s*(.-)%s*$"), name
  end
  if action == "status" or action == "recall" then
    return { action = action, surface = arg, source = source }
  end
  if action ~= "raid" and action ~= "scout" then
    return
  end
  local request = { action = action, scout = action == "scout", surface = "", source = source }
  local start = arg:find("%S*=")
  local prefix = arg:sub(1, start and start - 1 or #arg)
  local last = prefix:match("(%S+)%s*$")
  if last == "siege" or last == "immediate" then
    local surface = prefix:match("^%S+%s+%S+%s+(.+)$")
    if not surface or not game or not game.surfaces[surface:gsub("%s+$", "")] then
      start = prefix:find(last .. "%s*$")
    end
  end
  if start then
    if not options(request, arg:sub(start)) then
      return
    end
    arg = arg:sub(1, start - 1):gsub("%s+$", "")
  end
  if target(request, arg, player) and (not request.immediate or request.point) then
    return request
  end
end

function requests.charted(player, surface, point)
  local chunk = { math.floor(point.x / 32), math.floor(point.y / 32) }
  return surface.is_chunk_generated(chunk)
    and (not player or player.force.is_chunk_charted(surface, chunk))
end

function requests.authorised(request, surface)
  local player = request.player
  if
    player
    and (
      not player.valid
      or not player.connected
      or not player.admin
      or player.force ~= request.force
    )
  then
    return false
  end
  return requests.charted(player, surface, request.point)
end

return requests
