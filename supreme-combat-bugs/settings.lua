local function switch(id, order, scope, enabled)
  return {
    type = "bool-setting",
    name = "scb-" .. id,
    setting_type = scope or "runtime-global",
    default_value = enabled ~= false,
    order = order,
  }
end

local function names(id, order)
  return {
    type = "string-setting",
    name = "scb-" .. id,
    setting_type = "runtime-global",
    default_value = "",
    allow_blank = true,
    order = order,
  }
end

local function number(id, order, default, low, high, scope)
  return {
    type = "int-setting",
    name = "scb-" .. id,
    setting_type = scope or "runtime-global",
    default_value = default,
    minimum_value = low,
    maximum_value = high,
    order = order,
  }
end

data:extend({
  switch("spitter-cover", "a", "startup"),
  switch("worm-cover", "b", "startup", false),
  switch("modded-walls", "c1", "startup", false),
  switch("shield-cover", "c2", "startup", false),
  switch("modded-combat", "c3", "startup", false),
  switch("extra-species", "c4", "startup", false),
  switch("point-blank", "c5", "startup", false),
  switch("natural-cover", "c6", "startup", false),
  switch("rocket-cover", "d1", "startup", false),
  switch("safe-shotguns", "d2", "startup", false),
  switch("extended-weapons", "d3", "startup", false),
  switch("flight", "d4", "startup", false),
  switch("pool-defences", "e1", "startup", false),
  switch("pool-factory", "e2", "startup", false),
  switch("pool-robots", "e3", "startup", false),
  switch("pool-air", "e4", "startup", false),
  switch("pool-nature", "e5", "startup", false),
  switch("pool-infrastructure", "e6", "startup", false),
  switch("walk-trees", "h1", "startup", false),
  switch("walk-pipes", "h2", "startup", false),
  switch("terrain", "h3", "startup", false),
  {
    type = "string-setting",
    name = "scb-combat-profile",
    setting_type = "startup",
    allowed_values = { "unchanged", "hardened", "custom" },
    default_value = "unchanged",
    order = "f",
  },
  number("unit-health", "g1", 100, 50, 300, "startup"),
  number("unit-speed", "g2", 100, 50, 200, "startup"),
  number("spitter-range", "g3", 100, 75, 150, "startup"),
  number("spitter-rate", "g4", 100, 50, 200, "startup"),
  number("worm-health", "g5", 100, 50, 300, "startup"),
  number("worm-range", "g6", 100, 75, 150, "startup"),
  number("nest-health", "g7", 100, 50, 300, "startup"),

  {
    type = "string-setting",
    name = "scb-intelligence",
    setting_type = "runtime-global",
    hidden = true,
    default_value = "adaptive",
  },
  number("intelligence-level", "a1", 3, 0, 5),
  switch("evolution", "a2", "runtime-global", false),
  number("minimum-level", "a3", 1, 1, 5),
  number("maximum-level", "a4", 5, 1, 5),
  switch("adaptive", "a5"),
  number("memory", "a6", 10, 1, 30),

  number("aggression", "a61", 100, 0, 200),
  switch("aggression-scaling", "a62", "runtime-global", false),
  number("aggression-target", "a63", 150, 0, 200),
  number("aggression-threshold", "a64", 100, 1, 100),

  switch("modded-bugs", "a7", "runtime-global", false),
  switch("detect-species", "a71", "runtime-global", false),
  switch("adaptive-roles", "a72"),
  switch("recruit-bosses", "a73", "runtime-global", false),
  names("exclude-units", "a74"),
  names("exclude-nests", "a75"),
  switch("log-species", "a76", "runtime-global", false),
  names("extra-surfaces", "a8"),
  names("ai-forces", "a81"),
  switch("enemy-all-targets", "a82", "runtime-global", false),

  switch("scouts", "b1"),
  number("scout-range", "b2", 64, 32, 128),
  switch("patrols", "b3"),
  number("patrol-radius", "b4", 32, 16, 48),
  switch("advanced-scouting", "b5"),

  number("defenders", "c1", 3, 0, 20),
  switch("sharing", "c2"),
  switch("assistance", "c3"),
  switch("hive-intelligence", "c4"),

  switch("raids", "d1"),
  switch("targeting", "d2"),
  switch("coordination", "d3"),
  switch("flanking", "d4"),
  switch("sieges", "d5"),
  switch("reinforcements", "d6"),
  switch("raid-planning", "d7", "runtime-global", false),

  switch("spitter-positioning", "e1"),
  switch("melee-spacing", "e2"),
  switch("breach-awareness", "e3"),
  switch("abandon-targets", "e4"),
  switch("disengage", "e5"),
  switch("wounded-retreat", "e6"),

  {
    type = "string-setting",
    name = "scb-raid-pressure",
    setting_type = "runtime-global",
    allowed_values = { "relaxed", "standard", "intense", "custom" },
    default_value = "standard",
    order = "f1",
  },
  number("raid-size", "f2", 4, 2, 8),
  number("raid-recovery", "f3", 3, 1, 30),
  number("raid-fronts", "f4", 2, 1, 4),
  number("hive-limit", "f5", 16, 2, 24),

  switch("navigation", "g1"),
  switch("avoid-hazards", "g11"),
  switch("recovery", "g2"),
  number("active-limit", "g3", 12, 1, 32),
  number("route-budget", "g4", 3, 1, 8),

  {
    type = "string-setting",
    name = "scb-contact-alerts",
    setting_type = "runtime-per-user",
    allowed_values = { "off", "scouts", "all" },
    default_value = "off",
    order = "a",
  },
})
