local species = {}

local families = {
  {
    mod = "Cold_biters",
    nest = "cb-cold-spawner",
    kind = "cold",
    stream = "cb-cold",
    cluster = "cb-cluster-cold",
  },
  { mod = "Toxic_biters", nest = "toxic-biter-spawner", kind = "toxic", stream = "tb-fire" },
  {
    mod = "Explosive_biters",
    nest = "explosive-biter-spawner",
    kind = "explosive",
    stream = "eb-fire",
    cluster = "eb-cluster-fire",
  },
  { mod = "ArmouredBiters-2_1-update", nest = "armoured-biter-spawner", kind = "armoured" },
}
local sizes = { "small", "medium", "big", "behemoth" }

species.families = families
species.sizes = sizes

local function add_nest(list, name, entities)
  if entities and (not entities[name] or entities[name].type ~= "unit-spawner") then
    return
  end
  list.nests[#list.nests + 1] = name
  list.accepts[name] = true
end

local function add_unit(list, name, entities)
  if entities then
    local prototype = entities[name]
    if not prototype or prototype.type ~= "unit" or not prototype.attack_parameters then
      return
    end
  end
  list.units[#list.units + 1] = name
  list.allowed[name] = true
end

local function add_family(list, family, entities)
  add_nest(list, family.nest, entities)
  for _, size in ipairs(sizes) do
    for _, role in ipairs({ "biter", "spitter" }) do
      add_unit(list, size .. "-" .. family.kind .. "-" .. role, entities)
    end
  end
end

function species.catalog(enabled, mods, entities)
  local list = { nests = {}, accepts = {}, units = {}, allowed = {} }
  add_nest(list, "biter-spawner", entities)
  add_nest(list, "spitter-spawner", entities)
  for _, size in ipairs(sizes) do
    add_unit(list, size .. "-biter", entities)
    add_unit(list, size .. "-spitter", entities)
  end
  if enabled then
    for _, family in ipairs(families) do
      if mods[family.mod] then
        add_family(list, family, entities)
      end
    end
  end
  return list
end

function species.check_api(active, api)
  if not active then
    return nil
  end
  local methods = api.interfaces["bug-api"]
  if not methods or not methods.get_capabilities or not methods.get_unit then
    return false
  end
  local ok, result = pcall(api.call, "bug-api", "get_capabilities", 1)
  return ok
    and type(result) == "table"
    and result.ok == true
    and result.api_version == 1
    and type(result.features) == "table"
    and result.features.get_unit == true
end

function species.unclaimed(id)
  local check = storage and storage.reservation_check
  if check == nil then
    return true
  end
  if not check then
    return false
  end
  local ok, result = pcall(remote.call, "bug-api", "get_unit", id)
  if not ok or type(result) ~= "table" then
    return false
  end
  if result.ok == false then
    return result.error == "unit_not_found"
  end
  return result.ok == true
    and type(result.unit) == "table"
    and result.unit.id == id
    and result.unit.reserved == false
end

return species
