local species = require("scripts.species")
local arsenal = {}

function arsenal.ignored(item)
  return item.scb_ignore or item.cmo_ignore
end

function arsenal.extra()
  return settings.startup["scb-modded-combat"].value
    and settings.startup["scb-extra-species"].value
    and not mods["combat-mechanics-overhaul"]
end

local function group(kind, name)
  local tokens = "-" .. name:gsub("_", "-") .. "-"
  if kind == "unit-spawner" then
    return "nest"
  elseif kind == "turret" and tokens:find("-worm-", 1, true) then
    return "worm"
  elseif kind == "unit" then
    if tokens:find("-spitter-", 1, true) then
      return "spitter"
    elseif tokens:find("-biter-", 1, true) then
      return "biter"
    end
  end
end

function arsenal.roster()
  local list, seen = {}, {}
  local function include(kind, name, role, size, variant)
    local unit = data.raw[kind] and data.raw[kind][name]
    if unit and not seen[name] and not arsenal.ignored(unit) then
      seen[name] = true
      list[#list + 1] = { unit = unit, role = role, size = size, variant = variant }
    end
  end
  local function family(variant)
    for _, size in ipairs(species.sizes) do
      local prefix = variant and size .. "-" .. variant.kind or size
      include("unit", prefix .. "-biter", "biter", size, variant)
      include("unit", prefix .. "-spitter", "spitter", size, variant)
      include("turret", prefix .. "-worm-turret", "worm", size, variant)
    end
  end
  family()
  include("unit-spawner", "biter-spawner", "nest")
  include("unit-spawner", "spitter-spawner", "nest")
  if settings.startup["scb-modded-combat"].value then
    for _, variant in ipairs(species.families) do
      if mods[variant.mod] then
        family(variant)
        include("unit-spawner", variant.nest, "nest")
      end
    end
  end
  if arsenal.extra() then
    for _, kind in ipairs({ "unit", "turret", "unit-spawner" }) do
      for name in pairs(data.raw[kind] or {}) do
        local role = group(kind, name)
        if role then
          include(kind, name, role)
        end
      end
    end
  end
  return list
end

return arsenal
