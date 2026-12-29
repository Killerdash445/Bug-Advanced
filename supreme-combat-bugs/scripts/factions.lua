local factions = { limit = 12, max_length = 512 }

local function hostile(a, b)
  return a ~= b and a.is_enemy(b) and b.is_enemy(a) and not a.get_friend(b) and not b.get_friend(a)
end

local function rule(name, all, forces)
  local source = forces[name]
  local entry = { name = name, all = all, targets = {}, allowed = {}, cover = { "neutral" } }
  if not source then
    entry.reason = "missing"
  elseif name == "neutral" or name == "player" or name ~= "enemy" and #source.players > 0 then
    entry.reason = "protected"
  else
    if all then
      for _, other in pairs(forces) do
        if other.name ~= "neutral" and hostile(source, other) then
          entry.targets[#entry.targets + 1] = other.name
        end
      end
      table.sort(entry.targets)
    elseif hostile(source, forces.player) then
      entry.targets[1] = "player"
    end
    for _, target in ipairs(entry.targets) do
      entry.allowed[target] = true
      entry.cover[#entry.cover + 1] = target
    end
  end
  return entry
end

function factions.build(names, all, forces)
  local result = { list = {}, by_name = {}, ignored = 0 }
  local function add(name, expanded)
    local entry = rule(name, expanded, forces)
    result.list[#result.list + 1] = entry
    result.by_name[name] = entry
  end
  add("enemy", all)
  if #names > factions.max_length then
    result.too_long = true
    return result
  end
  for value in names:gmatch("[^,]+") do
    local name = value:match("^%s*(.-)%s*$")
    if name ~= "" and not result.by_name[name] then
      if #result.list <= factions.limit then
        add(name, true)
      else
        result.ignored = result.ignored + 1
      end
    end
  end
  return result
end

function factions.lost(previous, current)
  if previous then
    if previous.all and not current.all then
      return true
    end
    for _, name in ipairs(previous.targets) do
      if not current.allowed[name] then
        return true
      end
    end
  end
  return false
end

function factions.hostile(state)
  if state.rule then
    return #state.rule.targets > 0
  end
  return hostile(game.forces.enemy, game.forces.player)
end

function factions.opponent(state, force)
  if state.rule then
    return state.rule.allowed[force.name] == true
  end
  return force.name == "player"
end

function factions.for_unit(unit)
  return storage and storage.factions and storage.factions.by_name[unit.force.name]
end

return factions
