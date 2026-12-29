local catalog = require("scripts.catalog")
local orders = require("scripts.orders")
local worlds = require("scripts.worlds")
local diagnostics = {}
local page_size = 8

local function label(key, ...)
  return { "scb-diagnostics." .. key, ... }
end

local function role(list, name)
  return label(list.roles[name] or "standard")
end

local function summary(list)
  return label(
    "summary",
    label(list.mode),
    #list.nests,
    #list.units,
    #list.skipped,
    list.limited and label("limited") or "",
    storage.reservation_check == false and label("unavailable") or ""
  )
end

local function page(list, request)
  local names = request.ignored and list.skipped or list.units
  local pages = math.max(1, math.ceil(#names / page_size))
  local index = request.page
  if index > pages then
    return label("pages", pages)
  end
  local header = request.ignored and "ignored" or "species"
  local result = { "", label(header, index, pages) }
  for i = (index - 1) * page_size + 1, math.min(#names, index * page_size) do
    local name = names[i]
    local detail = request.ignored and label(list.ignored[name]) or role(list, name)
    result[#result + 1] = label("entry", name, detail)
  end
  return result
end

local function teams()
  local config = storage.factions
  local result = { "", label("teams") }
  for _, rule in ipairs(config.list) do
    local targets = table.concat(rule.targets, ", ", 1, math.min(#rule.targets, 8))
    if #rule.targets > 8 then
      targets = targets .. " …"
    end
    local status = rule.reason or #rule.targets == 0 and "peace"
    result[#result + 1] = label("team", rule.name, status and label(status) or targets)
  end
  if config.too_long or config.ignored > 0 then
    result[#result + 1] = label(config.too_long and "long" or "limit")
  end
  return result
end

local function reason(list, unit, state, hostile)
  if not state then
    local rule = storage.factions and storage.factions.by_name[unit.force.name]
    if unit.force ~= game.forces.enemy and (not rule or rule.reason) then
      return "force"
    end
    return "surface"
  end
  if list.ignored[unit.name] then
    return list.ignored[unit.name]
  end
  local nest_type = unit.type == "unit-spawner"
  if not (nest_type and list.accepts[unit.name] or list.allowed[unit.name]) then
    return "unknown"
  end
  if storage.reservation_check == false then
    return "unavailable"
  end
  if
    state.paused
    or state.options.level == 0
    or unit.surface.peaceful_mode
    or not hostile(state)
  then
    return "paused"
  end
  if nest_type then
    return state.homes[unit.unit_number] and "tracked" or "waiting"
  end
  local ai = unit.commandable
  local nest = ai and ai.spawner
  if
    not nest
    or not nest.valid
    or nest.force ~= unit.force
    or nest.surface ~= unit.surface
    or not catalog.matches(list, nest.name, unit.name)
  then
    return "home"
  end
  return orders.blocked(unit, nest, state) or "available"
end

local function inspect(list, player, hostile)
  local unit = player and player.selected
  if not unit or not unit.valid or (unit.type ~= "unit" and unit.type ~= "unit-spawner") then
    return label("select")
  end
  local position = unit.position
  local chunk = { math.floor(position.x / 32), math.floor(position.y / 32) }
  if not player.force.is_chunk_visible(unit.surface, chunk) then
    return label("select")
  end
  local name = unit.force.name
  local result = reason(list, unit, worlds.find(unit.surface, name), hostile)
  if unit.type == "unit-spawner" then
    return label("inspect", unit.name, label("nest"), label(result), name)
  end
  if not list.allowed[unit.name] or result == "force" then
    return label("inspect", unit.name, label("outside"), label(result), name)
  end
  return label("inspect", unit.name, role(list, unit.name), label(result), name)
end

function diagnostics.run(request, player, hostile)
  local list = storage.catalog
  if request.action == "compatibility" then
    return summary(list)
  elseif request.action == "factions" then
    return teams()
  elseif request.action == "species" then
    return page(list, request)
  end
  return inspect(list, player, hostile)
end

return diagnostics
