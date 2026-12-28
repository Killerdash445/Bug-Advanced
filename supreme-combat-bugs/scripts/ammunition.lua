local masks = require("collision-mask-util")
local arsenal = require("scripts.arsenal")
local ammo = {}

local standalone = not mods["combat-mechanics-overhaul"]
local function option(id)
  return standalone and settings.startup["scb-" .. id].value
end

ammo.extended = option("extended-weapons")
local rockets = option("rocket-cover")
local safe = option("safe-shotguns")
local scenery = option("natural-cover")
local aircraft = option("flight")
local excluded = {
  "artillery",
  "atomic",
  "nuclear",
  "antimatter",
  "shockwave",
  "cluster",
  "wave",
  "fragment",
  "dummy",
  "proxy",
  "capsule",
  "smoke",
  "flare",
  "script",
  "invisible",
}
local weapons = {
  "shell",
  "bullet",
  "cannon",
  "bomb",
  "round",
  "rounds",
  "ammo",
  "magazine",
  "missile",
}

local function matches(name, keys)
  for _, key in ipairs(keys) do
    if name:find("-" .. key .. "-", 1, true) then
      return true
    end
  end
end

function ammo.protected(shot)
  local name = "-" .. shot.name:gsub("_", "-") .. "-"
  return arsenal.ignored(shot)
    or matches(name, excluded)
    or shot.hit_collision_mask
    or shot.force_condition
    or shot.direction_only and not shot.collision_box
end

local function family(shot)
  if ammo.protected(shot) then
    return
  end
  local id = shot.name
  local name = "-" .. id:gsub("_", "-") .. "-"
  local extra = ammo.extended
  if id == "rocket" or id == "explosive-rocket" or extra and name:find("-rocket-", 1, true) then
    if rockets and (extra or not shot.collision_box) then
      return "rocket"
    end
  elseif
    id == "shotgun-pellet"
    or id == "piercing-shotgun-pellet"
    or extra and name:find("-pellet-", 1, true)
  then
    return "pellet"
  elseif extra and matches(name, weapons) then
    return "weapon"
  end
end

function ammo.layers(shot)
  local layers = shot.hit_collision_mask.layers
  if ammo.extended then
    layers.projectile, layers.player, layers.train = true, true, true
  end
  if scenery then
    layers.scb_natural_cover = true
  end
  if aircraft then
    layers.flying = true
  end
end

function ammo.hostile()
  return scenery and "not-same" or "enemy"
end

function ammo.apply(cover_layer)
  if not standalone or not (ammo.extended or safe or rockets or aircraft or scenery) then
    return
  end
  for _, shot in pairs(data.raw.projectile) do
    local kind = family(shot)
    if kind then
      if kind == "rocket" or ammo.extended or aircraft or scenery then
        local mask = shot.collision_box and masks.get_default_mask("projectile/hit")
          or { layers = {} }
        if cover_layer then
          mask.layers[cover_layer] = true
        end
        shot.hit_collision_mask = mask
        ammo.layers(shot)
        if not shot.collision_box then
          shot.collision_box = { { -0.22, -0.22 }, { 0.22, 0.22 } }
          shot.hit_at_collision_position = true
        end
      end
      if kind ~= "pellet" then
        shot.force_condition = ammo.hostile()
      elseif safe then
        shot.force_condition = "enemy"
      end
    end
  end
end

return ammo
