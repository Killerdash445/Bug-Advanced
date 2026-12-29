local species = require("scripts.species")
local catalog = {}

local max_units, max_nests, max_pool, max_ignored = 512, 256, 64, 512
local roles = { melee = true, fast = true, heavy = true, ranged = true, siege = true }
local filters = {
  ["scb-modded-bugs"] = true,
  ["scb-detect-species"] = true,
  ["scb-adaptive-roles"] = true,
  ["scb-recruit-bosses"] = true,
  ["scb-exclude-units"] = true,
  ["scb-exclude-nests"] = true,
}

function catalog.changed(setting)
  return filters[setting]
end

local function exclusions(value)
  local names = {}
  for item in value:gmatch("[^,]+") do
    names[item:match("^%s*(.-)%s*$")] = true
  end
  return names
end

local function flagged(name, words)
  local tokens = "-" .. name:lower():gsub("[^%w]+", "-") .. "-"
  for _, word in ipairs(words) do
    if tokens:find("-" .. word .. "-", 1, true) then
      return true
    end
  end
  return false
end

local bosses = { "boss", "queen", "mother", "leviathan", "titan", "king", "overlord" }
local special = {
  "temporary",
  "summoned",
  "summon",
  "drone",
  "robot",
  "pet",
  "companion",
  "soldier",
  "worker",
  "settler",
  "suicide",
  "kamikaze",
  "premature",
  "pentapod",
}

local function role_for(prototype, override, allow_boss, known)
  local name = prototype.name
  if prototype.type ~= "unit" then
    return nil, "unsupported"
  end
  local ai = prototype.ai_settings
  local attack = prototype.attack_parameters
  local speed = prototype.speed
  local health = prototype.get_max_health()
  if not ai or not ai.join_attacks or ai.strafe_settings or not speed or speed <= 0 then
    return nil, "special"
  end
  if not attack or attack.range <= 0 or health <= 0 then
    return nil, "unarmed"
  end
  if not known then
    local layers = prototype.collision_mask.layers
    if layers.flying or not (layers.player or layers.object or layers.train) then
      return nil, "movement"
    end
    if (prototype.time_to_live or 0) > 0 or flagged(name, special) then
      return nil, "special"
    end
    if not allow_boss and (health >= 10000 or flagged(name, bosses)) then
      return nil, "boss"
    end
  end
  if roles[override] then
    return override
  elseif attack.range >= 20 then
    return "siege"
  elseif attack.range >= 4 then
    return "ranged"
  elseif health >= 350 then
    return "heavy"
  elseif speed >= 0.22 then
    return "fast"
  end
  return "melee"
end

local function ignore(list, name, reason)
  if not list.ignored[name] then
    if reason == "capacity" then
      list.limited = true
    end
    if #list.skipped >= max_ignored then
      list.limited = true
      return
    end
    list.skipped[#list.skipped + 1] = name
    list.ignored[name] = reason
  end
end

local function blocked(config, name, nest)
  if (nest and config.nests or config.units)[name] then
    return "excluded"
  end
  if config.overrides[name] == "ignore" then
    return "optout"
  end
end

local function include(list, config, name)
  if list.allowed[name] or list.ignored[name] then
    return list.allowed[name]
  end
  local reason = blocked(config, name, false)
  local role
  if not reason and list.automatic then
    local unit = config.entities[name]
    if not unit then
      return false
    end
    role, reason = role_for(unit, config.overrides[name], config.bosses, config.known.allowed[name])
  end
  if reason or #list.units >= max_units then
    ignore(list, name, reason or "capacity")
    return false
  end
  list.units[#list.units + 1] = name
  list.allowed[name] = true
  if list.adaptive then
    list.roles[name] = role
  end
  return true
end

local function discover(list, config, name)
  local reason = blocked(config, name, true)
  if not reason and not config.known.accepts[name] then
    if name == "gleba-spawner" or name == "gleba-spawner-small" or flagged(name, special) then
      reason = "special"
    elseif not config.bosses and flagged(name, bosses) then
      reason = "boss"
    end
  end
  if reason or #list.nests >= max_nests then
    ignore(list, name, reason or "capacity")
    return
  end
  local pool, seen = {}, {}
  for _, result in ipairs(config.entities[name].result_units or {}) do
    local unit = result.unit
    if not seen[unit] then
      if #pool >= max_pool then
        list.limited = true
        break
      end
      seen[unit] = true
      if include(list, config, unit) then
        pool[#pool + 1] = unit
      end
    end
  end
  if #pool == 0 then
    ignore(list, name, "empty")
    return
  end
  table.sort(pool)
  list.pools[name] = pool
  list.nests[#list.nests + 1] = name
  list.accepts[name] = true
end

function catalog.build(map, mods, source)
  local automatic = map["scb-detect-species"].value
  local extra = map["scb-modded-bugs"].value
  local known = species.catalog(automatic or extra, mods, source.entity)
  local data = source.mod_data and source.mod_data["scb-species"]
  local config = {
    entities = source.entity,
    overrides = data and data.data or {},
    known = known,
    units = exclusions(map["scb-exclude-units"].value),
    nests = exclusions(map["scb-exclude-nests"].value),
    bosses = map["scb-recruit-bosses"].value,
  }
  local list = {
    automatic = automatic,
    adaptive = automatic and map["scb-adaptive-roles"].value,
    mode = automatic and "automatic" or extra and "families" or "vanilla",
    nests = {},
    accepts = {},
    units = {},
    allowed = {},
    roles = {},
    pools = {},
    ignored = {},
    skipped = {},
    limited = false,
  }
  if automatic then
    for _, name in ipairs(known.nests) do
      discover(list, config, name)
    end
    local names = {}
    for name in pairs(source.get_entity_filtered({ { filter = "type", type = "unit-spawner" } })) do
      if not known.accepts[name] then
        names[#names + 1] = name
      end
    end
    table.sort(names)
    for _, name in ipairs(names) do
      discover(list, config, name)
    end
  else
    for _, name in ipairs(known.nests) do
      local reason = blocked(config, name, true)
      if reason then
        ignore(list, name, reason)
      else
        list.nests[#list.nests + 1] = name
        list.accepts[name] = true
      end
    end
    for _, name in ipairs(known.units) do
      include(list, config, name)
    end
  end
  table.sort(list.units)
  table.sort(list.skipped)
  return list
end

function catalog.matches(list, nest, unit)
  if not list.accepts[nest] or not list.allowed[unit] then
    return false
  end
  if not list.automatic then
    return true
  end
  for _, name in ipairs(list.pools[nest]) do
    if name == unit then
      return true
    end
  end
  return false
end

return catalog
