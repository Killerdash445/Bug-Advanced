local D = require("scripts.decisions")
local intel = require("scripts.intelligence")
local missions = require("scripts.missions")
local raids = require("scripts.raids")
local S = require("scripts.strategy")

local nest_names = { "biter-spawner", "spitter-spawner" }

local function options(surface)
  local s = settings.global
  local level = s["scb-intelligence-level"].value
  local automatic = level > 0 and s["scb-evolution"].value
  if automatic and surface then
    local factor = game.forces.enemy.get_evolution_factor(surface)
    level = D.level(factor, s["scb-minimum-level"].value, s["scb-maximum-level"].value)
  end
  return {
    automatic = automatic,
    sharing = level >= 4 and s["scb-sharing"].value,
    assistance = level >= 4 and s["scb-assistance"].value and s["scb-patrols"].value,
    adaptive = level == 5 and s["scb-adaptive"].value,
    memory = s["scb-memory"].value * 3600,
    scout = s["scb-scouts"].value,
    patrol = s["scb-patrols"].value,
    radius = s["scb-patrol-radius"].value,
    distance = s["scb-scout-range"].value,
    reserve = s["scb-defenders"].value,
    cap = s["scb-active-limit"].value,
    raids = s["scb-raids"].value,
    level = level,
    targeting = level >= 3 and s["scb-targeting"].value,
    coordination = level >= 3 and s["scb-coordination"].value,
    flanking = level >= 3 and s["scb-flanking"].value,
    sieges = level >= 3 and s["scb-sieges"].value,
    reinforcements = level >= 4 and s["scb-reinforcements"].value,
    navigation = level >= 2 and s["scb-navigation"].value,
    recovery = level >= 2 and s["scb-recovery"].value,
    budget = s["scb-route-budget"].value,
    limits = S.limits(s),
  }
end

local function refresh(state, surface, tick)
  local old = state.options
  local current = options(surface)
  state.options = current
  if not current.assistance then
    state.distress = nil
  end
  state.check_level = tick + 600
  if
    old
    and (
      old.sharing ~= current.sharing
      or old.adaptive ~= current.adaptive
      or old.memory ~= current.memory
    )
  then
    for _, id in ipairs(state.order or {}) do
      intel.expire(state.homes[id], current, tick)
    end
  end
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
  local planet = game.planets.nauvis
  refresh(state, planet and planet.surface, game.tick)
end

local function territory()
  local planet = game.planets.nauvis
  local surface = planet and planet.surface
  if not surface or surface.peaceful_mode then
    return
  end
  local enemy, player = game.forces.enemy, game.forces.player
  if
    enemy.is_enemy(player)
    and player.is_enemy(enemy)
    and not enemy.get_friend(player)
    and not player.get_friend(enemy)
  then
    return surface
  end
end

local function remove_home(state, index)
  local id = table.remove(state.order, index)
  state.homes[id] = nil
end

local function register(state, nest, tick)
  if
    not nest.valid
    or nest.force.name ~= "enemy"
    or (nest.name ~= nest_names[1] and nest.name ~= nest_names[2])
  then
    return
  end
  local id = nest.unit_number
  if state.homes[id] then
    return state.homes[id]
  end
  if #state.order >= D.home_limit then
    local i = (state.replace - 1) % #state.order + 1
    state.replace = i + 1
    local old = state.homes[state.order[i]]
    if old.active or old.raid or old.guard or tick < old.protected_until or old.pending then
      return
    end
    remove_home(state, i)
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
  return home
end

local function notice(nest, alarm)
  local state = storage.recon
  if not state or state.paused or not nest or not nest.valid or state.options.level == 0 then
    return
  end
  if not alarm and state.homes[nest.unit_number] then
    return
  end
  if nest.surface ~= territory() then
    return
  end
  local home = register(state, nest, game.tick)
  if home and alarm then
    home.alarm = game.tick + 1800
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

local function discover(state, surface, tick)
  if state.discovered then
    return
  end
  if not state.chunks then
    state.chunks = surface.get_chunks()
  end
  for _ = 1, D.discovery_batch do
    local chunk = state.chunks.valid and state.chunks()
    if not chunk then
      state.chunks, state.discovered = nil, true
      return
    end
    if surface.is_chunk_generated(chunk) then
      for _, nest in
        ipairs(surface.find_entities_filtered({
          area = chunk.area,
          name = nest_names,
          force = "enemy",
          limit = 12,
        }))
      do
        register(state, nest, tick)
      end
    end
  end
end

local function inspect_home(state, surface, tick)
  if #state.order == 0 then
    return
  end
  local index = (state.home_cursor - 1) % #state.order + 1
  local home = state.homes[state.order[index]]
  local nest = home.nest
  if not nest.valid or nest.surface ~= surface or nest.force.name ~= "enemy" then
    remove_home(state, index)
    return
  end
  state.home_cursor = index + 1
  intel.expire(home, state.options, tick)
  if state.options.sharing then
    intel.share(state, home, tick)
  end
  if state.options.assistance then
    local defended = state.homes[state.distress] or home
    state.distress = nil
    if
      tick < defended.alarm
      and defended.nest.valid
      and defended.nest.surface == surface
      and defended.nest.force.name == "enemy"
    then
      missions.assist(state, defended, tick)
    end
  end
  if home.active or home.raid or tick < home.due then
    return
  end
  if raids.dispatch(state, home, tick, state.options) then
    return
  end
  if #state.jobs < state.options.cap then
    home.due = tick + 600
    missions.dispatch(state, home, tick, state.options)
    if home.active then
      home.protected_until = math.max(home.protected_until, tick + 3600)
    end
  else
    home.due = tick + 60
  end
end

local function pause(state, tick)
  if state.paused then
    return
  end
  raids.cancel(state, tick)
  for i = #state.jobs, 1, -1 do
    missions.release(state, i, tick)
  end
  state.distress = nil
  state.homes, state.order, state.alerts = {}, {}, {}
  state.chunks, state.discovered, state.paused = nil, false, true
end

local function update(event)
  local state = storage.recon
  local config, tick = state.options, event.tick
  local surface = config.level > 0 and (config.scout or config.patrol) and territory()
  if not surface then
    pause(state, tick)
    return
  end
  if config.automatic and (state.paused or tick >= state.check_level) then
    refresh(state, surface, tick)
    config = state.options
  end
  state.paused = false
  state.probes = config.budget
  raids.update(state, surface, tick)
  for _ = 1, math.min(#state.jobs, D.job_batch) do
    local index = (state.job_cursor - 1) % #state.jobs + 1
    if missions.step(state, state.jobs[index], tick, config) then
      state.job_cursor = index + 1
    else
      missions.release(state, index, tick)
      state.job_cursor = index
    end
  end
  discover(state, surface, tick)
  inspect_home(state, surface, tick)
end

script.on_init(initialise)
script.on_configuration_changed(initialise)
script.on_nth_tick(D.interval, update)

script.on_event(defines.events.on_runtime_mod_setting_changed, function(event)
  if event.setting_type == "runtime-global" and event.setting:sub(1, 4) == "scb-" then
    local state = storage.recon
    local planet = game.planets.nauvis
    refresh(state, planet and planet.surface, event.tick)
    if state.options.level == 0 then
      pause(state, event.tick)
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
  if event.force == game.forces.player then
    notice(event.entity, true)
  end
end, { { filter = "type", type = "unit-spawner" } })

script.on_event(
  { defines.events.on_pre_surface_deleted, defines.events.on_pre_surface_cleared },
  function(event)
    local planet = game.planets.nauvis
    if planet and planet.surface and planet.surface.index == event.surface_index then
      pause(storage.recon, event.tick)
    end
  end
)

script.on_event(
  { defines.events.on_player_removed, defines.events.on_player_changed_force },
  function(event)
    storage.recon.alerts[event.player_index] = nil
  end
)
