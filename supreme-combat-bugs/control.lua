local admin = require("scripts.admin")
local catalog = require("scripts.catalog")
local colonies = require("scripts.colonies")
local D = require("scripts.decisions")
local factions = require("scripts.factions")
local hive = require("scripts.hive")
local intel = require("scripts.intelligence")
local missions = require("scripts.missions")
local raids = require("scripts.raids")
local S = require("scripts.strategy")
local raid_scaling = require("scripts.scaling")
local signals = require("scripts.signals")
local species = require("scripts.species")
local worlds = require("scripts.worlds")

local function options(surface, source)
  local s = settings.global
  local level = s["scb-intelligence-level"].value
  local automatic = level > 0 and s["scb-evolution"].value
  local scaling = s["scb-aggression-scaling"].value
  local factor
  if surface and (automatic or scaling) then
    factor = game.forces[source].get_evolution_factor(surface)
  end
  if automatic and factor then
    level = D.level(factor, s["scb-minimum-level"].value, s["scb-maximum-level"].value)
  end
  local navigation = level >= 2 and s["scb-navigation"].value
  local coordination = level >= 3 and s["scb-coordination"].value
  local sharing = level >= 4 and s["scb-sharing"].value
  local scout = s["scb-scouts"].value
  local limits = S.limits(s)
  local hive_limit = s["scb-hive-limit"].value
  if s["scb-raid-pressure"].value == "custom" then
    hive_limit = math.min(hive_limit, limits.size)
  end
  return {
    colony = colonies.settings(s),
    automatic = automatic,
    aggression = D.aggression(
      s["scb-aggression"].value,
      s["scb-aggression-target"].value,
      scaling and factor or nil,
      s["scb-aggression-threshold"].value
    ),
    sharing = sharing,
    hive = sharing and s["scb-hive-intelligence"].value,
    survey = level >= 4 and scout and s["scb-advanced-scouting"].value,
    assistance = level >= 4 and s["scb-assistance"].value and s["scb-patrols"].value,
    adaptive = level == 5 and s["scb-adaptive"].value,
    memory = s["scb-memory"].value * 3600,
    scout = scout,
    patrol = s["scb-patrols"].value,
    radius = s["scb-patrol-radius"].value,
    distance = s["scb-scout-range"].value,
    reserve = s["scb-defenders"].value,
    cap = s["scb-active-limit"].value,
    raids = s["scb-raids"].value,
    planning = level >= 3 and s["scb-raid-planning"].value,
    level = level,
    positioning = level >= 2 and s["scb-spitter-positioning"].value,
    spacing = level >= 2 and s["scb-melee-spacing"].value,
    openings = level >= 3 and s["scb-breach-awareness"].value,
    abandon = s["scb-abandon-targets"].value,
    disengage = s["scb-disengage"].value,
    wounded = s["scb-wounded-retreat"].value,
    targeting = level >= 3 and s["scb-targeting"].value,
    coordination = coordination,
    scale = coordination and raid_scaling.settings(s) or nil,
    attacker_limit = s["scb-dynamic-raids"].value and s["scb-attacker-limit"].value or nil,
    hive_limit = coordination and hive_limit or nil,
    flanking = level >= 3 and s["scb-flanking"].value,
    sieges = level >= 3 and s["scb-sieges"].value,
    reinforcements = level >= 4 and s["scb-reinforcements"].value,
    navigation = navigation,
    avoid_hazards = navigation and s["scb-avoid-hazards"].value,
    recovery = level >= 2 and s["scb-recovery"].value,
    budget = s["scb-route-budget"].value,
    limits = limits,
  }
end

local function refresh(state, surface, tick)
  local old = state.options
  local current = options(surface, state.source)
  state.options = current
  if not current.assistance then
    state.distress = nil
  end
  state.check_level = tick + 600
  if
    old
    and (
      old.sharing ~= current.sharing
      or old.hive ~= current.hive
      or old.survey ~= current.survey
      or old.assistance ~= current.assistance
      or old.adaptive ~= current.adaptive
      or old.memory ~= current.memory
    )
  then
    for _, id in ipairs(state.order or {}) do
      intel.expire(state.homes[id], current, tick)
    end
  end
end

local function configure(rebuild)
  local settings_map = settings.global
  local planet = game.planets.nauvis
  local primary = planet and planet.surface
  local names = settings_map["scb-extra-surfaces"].value
  local selected = worlds.selected(primary, names, game.surfaces)
  if rebuild or not storage.catalog then
    storage.catalog = catalog.build(settings_map, script.active_mods, prototypes)
    if settings_map["scb-log-species"].value then
      local list = storage.catalog
      log(
        ("Bug Advanced [%s] %d nests, %d units, %d skipped, capped=%s"):format(
          list.mode,
          #list.nests,
          #list.units,
          #list.skipped,
          tostring(list.limited == true)
        )
      )
    end
  end
  storage.factions = factions.build(
    settings_map["scb-ai-forces"].value,
    settings_map["scb-enemy-all-targets"].value,
    game.forces
  )
  storage.recheck_forces = nil
  worlds.configure(primary, selected, storage.catalog, refresh, game.tick, storage.factions.list)
  colonies.configure(rebuild)
end

local function initialise()
  storage.recon = storage.recon
    or {
      version = 1,
      homes = {},
      order = {},
      jobs = {},
      busy = {},
      alerts = {},
      job_cursor = 1,
      home_cursor = 1,
      replace = 1,
    }
  local state = storage.recon
  if state.version == 1 then
    state.raids, state.fronts, state.raid_cursor = {}, {}, 1
    state.version = 2
  end
  if state.version == 2 then
    local old = state.options and state.options.level
    state.version = 3
    if type(old) == "number" and old >= 1 and old <= 5 and old % 1 == 0 then
      settings.global["scb-intelligence-level"] = { value = old }
    end
  end
  if state.version == 3 then
    for _, raid in ipairs(state.raids or {}) do
      raid.legacy = true
    end
    state.version = 4
  end
  if state.version == 4 then
    state.version = 5
  end
  if state.version == 5 then
    state.version = 6
  end
  if state.version == 6 then
    state.version = 7
  end
  if state.version == 7 then
    state.version = 8
  end
  if state.version == 8 then
    state.version = 9
  end
  storage.worlds = storage.worlds or {}
  storage.histories = storage.histories or {}
  storage.reservation_check = species.check_api(script.active_mods["bug-api"], remote)
  if storage.reservation_check == false then
    log("Bug Advanced: Bug API reservation checks unavailable, skipping recruitment")
  end
  configure(true)
end

local function hostile(state)
  return not storage.recheck_forces and factions.hostile(state)
end

local function register(state, nest, tick)
  if not nest.valid or nest.force.name ~= state.source or not state.catalog.accepts[nest.name] then
    return
  end
  local id = nest.unit_number
  if state.homes[id] then
    return state.homes[id]
  end
  if not worlds.make_room(state, tick) then
    return
  end
  local home = {
    id = id,
    nest = nest,
    reports = {},
    due = tick + id % 120,
    bearing = id % 8,
    alarm = 0,
    protected_until = tick + 1800,
  }
  state.homes[id] = home
  state.order[#state.order + 1] = id
  hive.track(state, home)
  return home
end

local function notice(nest, attacker)
  if not nest or not nest.valid or not storage.worlds then
    return
  end
  local state = worlds.find(nest.surface, nest.force.name)
  if not state or state.paused or state.options.level == 0 then
    return
  end
  if not attacker and state.homes[nest.unit_number] then
    return
  end
  if nest.surface.peaceful_mode or not hostile(state) then
    return
  end
  if attacker and not factions.opponent(state, attacker) then
    return
  end
  local home = register(state, nest, game.tick)
  if home and attacker then
    home.alarm = game.tick + 1800
    if home.circle then
      home.circle.cancelled = true
    end
    home.patrol_next = true
    if
      state.options.assistance
      and not state.distress
      and not home.guard
      and game.tick >= (home.request_after or 0)
    then
      state.distress = home.id
    end
  end
end

local function discover(state, surface, tick, chunks)
  if state.discovered then
    return
  end
  if not state.chunks then
    state.chunks = surface.get_chunks()
  end
  local batch = #state.order == 0 and D.discovery_batch or chunks
  for _ = 1, batch do
    local chunk = state.chunks.valid and state.chunks()
    if not chunk then
      state.chunks, state.discovered = nil, true
      return
    end
    if surface.is_chunk_generated(chunk) then
      for _, nest in
        ipairs(surface.find_entities_filtered({
          area = chunk.area,
          name = state.catalog.nests,
          force = state.source,
          limit = 12,
        }))
      do
        register(state, nest, tick)
      end
    end
  end
end

local function inspect_home(state, surface, tick, other_jobs, launch)
  if #state.order == 0 then
    return
  end
  local index = (state.home_cursor - 1) % #state.order + 1
  local home = state.homes[state.order[index]]
  local nest = home.nest
  if not nest.valid or nest.surface ~= surface or nest.force.name ~= state.source then
    worlds.remove_home(state, index)
    return
  end
  state.home_cursor = index + 1
  hive.track(state, home)
  signals.observe(state, home, tick)
  if home.reports[1] or home.losses or home.lessons or home.signal or home.defending then
    intel.expire(home, state.options, tick)
  end
  if state.options.sharing and (home.pending or home.pending_lesson) then
    intel.share(state, home, tick)
  end
  local capacity = state.options.cap - other_jobs
  if state.options.assistance and #state.jobs < capacity then
    local defended = state.homes[state.distress] or home
    state.distress = nil
    if
      tick < defended.alarm
      and defended.nest.valid
      and defended.nest.surface == surface
      and defended.nest.force.name == state.source
    then
      missions.assist(state, defended, tick)
    end
  end
  if home.active or home.raid or tick < (home.defending or 0) then
    return
  end
  if tick < home.due then
    colonies.visit(state, home, tick)
    return
  end
  local scan = launch and home.reports[1] and {}
  if scan and raids.automatic(state, home, tick, scan) then
    return
  end
  home.waiting = nil
  if #state.jobs < capacity then
    home.due = tick + 600
    missions.dispatch(state, home, tick, state.options, nil, scan)
    if home.active then
      home.protected_until = math.max(home.protected_until, tick + 3600)
    end
  else
    home.due = tick + 60
  end
  if not home.active then
    colonies.visit(state, home, tick)
  end
end

local function update(event)
  local tick = event.tick
  if storage.recheck_forces then
    configure()
  end
  local can_attack = storage.reservation_check ~= false
  local budget
  for _, state in ipairs(storage.worlds) do
    local config = state.options
    local surface = state.surface
    if
      not can_attack
      or not hostile(state)
      or #state.catalog.units == 0
      or #state.catalog.nests == 0
      or config.level == 0
      or not (config.scout or config.patrol)
      or not surface.valid
      or surface.peaceful_mode
      or surface.platform
    then
      worlds.pause(state, tick)
    else
      if
        (config.automatic or config.aggression.scaled)
        and (state.paused or tick >= state.check_level)
      then
        refresh(state, surface, tick)
      end
      state.paused = false
      budget = config.budget
    end
  end
  if budget then
    worlds.update(tick, budget, discover, inspect_home, admin.completed)
  end
end

admin.register(hostile)

script.on_init(initialise)
script.on_configuration_changed(initialise)
script.on_nth_tick(D.interval, update)

script.on_event(defines.events.on_runtime_mod_setting_changed, function(event)
  if not storage.worlds or not storage.histories then
    return
  end
  if event.setting_type == "runtime-global" and event.setting:sub(1, 4) == "scb-" then
    configure(catalog.changed(event.setting) or event.setting == "scb-log-species")
    for _, state in ipairs(storage.worlds) do
      if state.options.level == 0 or not (state.options.scout or state.options.patrol) then
        worlds.pause(state, event.tick)
      end
    end
  end
end)

script.on_event(defines.events.on_entity_spawned, function(event)
  notice(event.spawner, false)
end)

script.on_event(defines.events.on_biter_base_built, function(event)
  notice(event.entity, false)
end)

script.on_event(defines.events.on_entity_damaged, function(event)
  if event.entity.valid and event.entity.type == "unit-spawner" and event.force then
    notice(event.entity, event.force)
  end
  signals.damage(event)
end, {
  { filter = "type", type = "unit-spawner" },
  { filter = "damage-type", type = "explosion" },
  { filter = "type", type = "wall" },
  { filter = "type", type = "gate" },
  { filter = "turret" },
})

script.on_event(defines.events.on_entity_died, signals.loss, {
  { filter = "type", type = "unit-spawner" },
  { filter = "type", type = "unit" },
})

script.on_event(
  { defines.events.on_pre_surface_deleted, defines.events.on_pre_surface_cleared },
  function(event)
    if not storage.worlds then
      return
    end
    worlds.clear(game.surfaces[event.surface_index], event.tick)
  end
)

script.on_event({
  defines.events.on_surface_created,
  defines.events.on_surface_renamed,
  defines.events.on_surface_cleared,
  defines.events.on_surface_deleted,
  defines.events.on_surface_imported,
}, function()
  if storage.worlds then
    configure()
  end
end)

script.on_event(defines.events.on_forces_merging, function(event)
  if storage.worlds then
    worlds.remove_force(event.source.name, event.tick)
    storage.recheck_forces = true
  end
end)

script.on_event({
  defines.events.on_force_created,
  defines.events.on_forces_merged,
  defines.events.on_force_reset,
  defines.events.on_force_cease_fire_changed,
  defines.events.on_force_friends_changed,
  defines.events.on_player_created,
  defines.events.on_player_removed,
  defines.events.on_player_changed_force,
}, function(event)
  if storage.recon then
    storage.recheck_forces = true
    if event.player_index then
      storage.recon.alerts[event.player_index] = nil
    end
  end
end)
