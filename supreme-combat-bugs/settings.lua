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
  switch("spitter-cover", "a1", "startup"),
  switch("worm-cover", "a2", "startup", false),
  switch("modded-walls", "a3", "startup", false),
  switch("shield-cover", "a4", "startup", false),
  switch("natural-cover", "a5", "startup", false),

  switch("modded-combat", "b1", "startup", false),
  switch("extra-species", "b2", "startup", false),
  switch("point-blank", "b3", "startup", false),

  {
    type = "string-setting",
    name = "scb-combat-profile",
    setting_type = "startup",
    allowed_values = { "unchanged", "hardened", "custom" },
    default_value = "unchanged",
    order = "c1",
  },
  number("unit-health", "c2", 100, 50, 300, "startup"),
  number("unit-speed", "c3", 100, 50, 200, "startup"),
  number("spitter-range", "c4", 100, 75, 150, "startup"),
  number("spitter-rate", "c5", 100, 50, 200, "startup"),
  number("worm-health", "c6", 100, 50, 300, "startup"),
  number("worm-range", "c7", 100, 75, 150, "startup"),
  number("nest-health", "c8", 100, 50, 300, "startup"),

  switch("rocket-cover", "d1", "startup", false),
  switch("safe-shotguns", "d2", "startup", false),
  switch("extended-weapons", "d3", "startup", false),
  switch("flight", "d4", "startup", false),

  switch("pool-defences", "e1", "startup", false),
  switch("pool-factory", "e2", "startup", false),
  switch("pool-infrastructure", "e3", "startup", false),
  switch("pool-robots", "e4", "startup", false),
  switch("pool-air", "e5", "startup", false),
  switch("pool-nature", "e6", "startup", false),

  switch("walk-trees", "f1", "startup", false),
  switch("walk-pipes", "f2", "startup", false),
  switch("terrain", "f3", "startup", false),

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

  number("aggression", "b1", 100, 0, 200),
  switch("aggression-scaling", "b2", "runtime-global", false),
  number("aggression-target", "b3", 150, 0, 200),
  number("aggression-threshold", "b4", 100, 1, 100),

  switch("raids", "c1"),
  switch("coordination", "c2"),
  number("defenders", "c3", 3, 0, 20),
  number("hive-limit", "c4", 16, 2, 24),

  {
    type = "string-setting",
    name = "scb-raid-pressure",
    setting_type = "runtime-global",
    allowed_values = { "relaxed", "standard", "intense", "custom" },
    default_value = "standard",
    order = "d1",
  },
  number("raid-size", "d2", 4, 2, 8),
  number("raid-recovery", "d3", 3, 1, 30),
  number("raid-fronts", "d4", 2, 1, 4),

  switch("dynamic-raids", "e1", "runtime-global", false),
  switch("raid-recon", "e2"),
  number("raid-minimum", "e3", 6, 2, 250),
  number("raid-maximum", "e4", 100, 2, 250),
  number("raid-nests", "e5", 8, 1, 16),
  number("raid-per-nest", "e6", 15, 1, 32),
  number("attacker-limit", "e7", 250, 2, 500),

  switch("reinforcements", "f1"),
  number("raid-waves", "f2", 3, 0, 5),
  number("raid-reserve", "f3", 25, 0, 50),

  switch("targeting", "g1"),
  switch("flanking", "g2"),
  switch("sieges", "g3"),
  switch("raid-planning", "g4", "runtime-global", false),

  switch("scouts", "h1"),
  number("scout-range", "h2", 64, 32, 128),
  switch("advanced-scouting", "h3"),

  switch("patrols", "i1"),
  number("patrol-radius", "i2", 32, 16, 48),
  switch("disengage", "i3"),

  switch("sharing", "j1"),
  switch("hive-intelligence", "j2"),
  switch("assistance", "j3"),

  number("colony-activity", "j4", 2, 0, 5),
  switch("colony-reactions", "j5"),
  switch("colony-gatherings", "j6"),
  number("colony-memory", "j7", 3, 1, 10),
  number("colony-radius", "j8", 48, 16, 96),
  number("colony-size", "j9", 5, 2, 8),
  number("colony-limit", "ja", 40, 1, 80),

  switch("spitter-positioning", "k1"),
  switch("melee-spacing", "k2"),
  switch("breach-awareness", "k3"),
  switch("abandon-targets", "k4"),
  switch("wounded-retreat", "k5"),

  switch("navigation", "l1"),
  switch("avoid-hazards", "l2"),
  switch("recovery", "l3"),

  number("active-limit", "m1", 12, 1, 32),
  number("route-budget", "m2", 3, 1, 8),

  names("extra-surfaces", "n1"),
  names("ai-forces", "n2"),
  switch("enemy-all-targets", "n3", "runtime-global", false),

  switch("modded-bugs", "o1", "runtime-global", false),
  switch("detect-species", "o2", "runtime-global", false),
  switch("adaptive-roles", "o3"),
  switch("recruit-bosses", "o4", "runtime-global", false),
  names("exclude-units", "o5"),
  names("exclude-nests", "o6"),
  switch("log-species", "o7", "runtime-global", false),

  {
    type = "string-setting",
    name = "scb-contact-alerts",
    setting_type = "runtime-per-user",
    allowed_values = { "off", "scouts", "all" },
    default_value = "off",
    order = "a",
  },
})
