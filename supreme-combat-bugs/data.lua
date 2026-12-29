data:extend({ { type = "mod-data", name = "scb-species", data = {} } })

local function register(kind, names)
  local missing = {}
  for _, name in ipairs(names) do
    if not (data.raw[kind] and data.raw[kind][name]) then
      missing[#missing + 1] = { type = kind, name = name }
    end
  end
  if #missing > 0 then
    data:extend(missing)
  end
end

local function selected(id)
  return settings.startup["scb-" .. id].value
end

if selected("extended-weapons") then
  register("collision-layer", { "projectile", "vehicle", "flying" })
  register("trigger-target-type", {
    "biological",
    "mechanical",
    "ground-static",
    "flying",
    "rock",
    "tree",
  })
end
if selected("walk-pipes") or selected("walk-trees") then
  register("collision-layer", { "vehicle" })
end
if selected("flight") then
  register("collision-layer", { "flying" })
  register("trigger-target-type", { "flying" })
end
if selected("natural-cover") then
  register("collision-layer", { "scb_natural_cover" })
end
if selected("pool-nature") or selected("natural-cover") then
  register("trigger-target-type", { "tree", "rock" })
end
if selected("pool-air") then
  register("trigger-target-type", { "scb-air" })
end
if selected("pool-robots") then
  register("trigger-target-type", { "scb-robot" })
end
