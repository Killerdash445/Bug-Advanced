local D = require("scripts.decisions")
local colonies = require("scripts.colonies")
local factions = require("scripts.factions")
local hive = require("scripts.hive")
local species = require("scripts.catalog")
local S = require("scripts.strategy")
local missions = require("scripts.missions")
local raids = require("scripts.raids")
local worlds = {}

function worlds.selected(primary, names, surfaces)
  local list, seen = {}, {}
  if primary then
    list[1], seen[primary.index] = primary, true
  end
  local extra = 0
  if #names > 512 then
    return list
  end
  for value in names:gmatch("[^,]+") do
    local name = value:match("^%s*(.-)%s*$")
    local surface = name ~= "" and surfaces[name]
    if surface and not surface.platform and not seen[surface.index] then
      list[#list + 1], seen[surface.index] = surface, true
      extra = extra + 1
      if extra == 3 then
        break
      end
    end
  end
  return list
end

function worlds.find(surface, source)
  source = source or "enemy"
  if storage.by_surface then
    local map = storage.by_surface[surface.index]
    local state = map and map[source]
    if state and state.surface == surface then
      return state
    end
    return
  end
  for _, state in ipairs(storage.worlds) do
    if state.surface == surface and (state.source or "enemy") == source then
      return state
    end
  end
end

function worlds.pause(state, tick)
  if state.paused then
    return
  end
  colonies.clear(state)
  raids.cancel(state, tick)
  for i = #state.jobs, 1, -1 do
    missions.release(state, i, tick)
  end
  state.distress = nil
  state.scout_result = nil
  state.homes, state.order, state.grid = {}, {}, nil
  state.chunks, state.discovered, state.paused = nil, false, true
end

local function excluded(job, catalog)
  return not job.nest.valid
    or not catalog.accepts[job.nest.name]
    or (job.unit.valid and not species.matches(catalog, job.nest.name, job.unit.name))
end

function worlds.remove_home(state, index)
  local id = table.remove(state.order, index)
  colonies.clear(state, state.homes[id])
  hive.remove(state, state.homes[id])
  state.homes[id] = nil
  if state.distress == id then
    state.distress = nil
  end
end

local function revise_species(state, catalog, tick)
  local old = state.catalog
  state.catalog = catalog
  if not old then
    if #catalog.nests > 2 or #catalog.units > 8 then
      state.chunks, state.discovered = nil, false
    end
    return
  end
  if old == catalog then
    return
  end
  if table.concat(old.nests, "\0") ~= table.concat(catalog.nests, "\0") then
    state.chunks, state.discovered = nil, false
  elseif
    not catalog.automatic and table.concat(old.units, "\0") == table.concat(catalog.units, "\0")
  then
    return
  end
  raids.cancel(state, tick, function(raid)
    for _, member in ipairs(raid.members) do
      if excluded(member, catalog) then
        return true
      end
    end
  end)
  for i = #state.jobs, 1, -1 do
    local job = state.jobs[i]
    local guard = state.homes[job.guard]
    if
      excluded(job, catalog)
      or (guard and (not guard.nest.valid or not catalog.accepts[guard.nest.name]))
    then
      missions.release(state, i, tick)
    end
  end
  for i = #state.order, 1, -1 do
    local nest = state.homes[state.order[i]].nest
    if not nest.valid or not catalog.accepts[nest.name] then
      worlds.remove_home(state, i)
    end
  end
end

function worlds.expire(tick)
  for index, history in pairs(storage.histories) do
    S.expire(history.fronts, tick)
    if not history.surface.valid or (not history.active and #history.fronts == 0) then
      storage.histories[index] = nil
    end
  end
end

local function prepare(primary, surface, rule, tick)
  local source = rule.name
  local original = source == "enemy" and surface == primary
  local state = original and storage.recon or worlds.find(surface, source)
  if not state then
    state = {
      order = {},
      homes = {},
      jobs = {},
      busy = {},
      raids = {},
      home_cursor = 1,
      job_cursor = 1,
      raid_cursor = 1,
      replace = 1,
    }
  end
  if state.surface and state.surface ~= surface then
    worlds.pause(state, tick)
    state.fronts = {}
  elseif factions.lost(state.rule, rule) then
    worlds.pause(state, tick)
  end
  local key = source == "enemy" and surface.index or surface.index .. ":" .. source
  local history = storage.histories[key]
  if not history or history.surface ~= surface then
    history = { surface = surface, fronts = state.fronts or {}, source = source }
    storage.histories[key] = history
  end
  history.active = true
  state.surface, state.fronts = surface, history.fronts
  state.source, state.rule = source, rule
  state.alerts = storage.recon.alerts
  return state
end

function worlds.configure(primary, surfaces, catalog, refresh, tick, rules)
  local list, retained, lookup = {}, {}, {}
  for _, history in pairs(storage.histories) do
    history.active = false
  end
  for _, surface in ipairs(surfaces) do
    local map = {}
    lookup[surface.index] = map
    for _, rule in ipairs(rules or { { name = "enemy", targets = {}, allowed = {} } }) do
      if not rule.reason then
        local state = prepare(primary, surface, rule, tick)
        revise_species(state, catalog, tick)
        refresh(state, surface, tick)
        map[rule.name] = state
        retained[state] = true
        list[#list + 1] = state
      end
    end
  end
  for _, state in ipairs(storage.worlds) do
    if not retained[state] then
      worlds.pause(state, tick)
    end
  end
  storage.worlds, storage.by_surface = list, lookup
  worlds.expire(tick)
end

function worlds.remove_force(name, tick)
  for _, state in ipairs(storage.worlds) do
    if state.source == name then
      worlds.pause(state, tick)
      state.fronts = {}
    end
  end
  for key, history in pairs(storage.histories) do
    if history.source == name then
      storage.histories[key] = nil
    end
  end
end

function worlds.clear(surface, tick)
  for _, state in ipairs(storage.worlds) do
    if state.surface == surface then
      worlds.pause(state, tick)
      state.fronts = {}
    end
  end
  for key, history in pairs(storage.histories) do
    if history.surface == surface then
      storage.histories[key] = nil
    end
  end
end

local function can_replace(home, tick)
  return not home.active
    and not home.raid
    and not home.guard
    and not home.pending
    and tick >= home.protected_until
end

function worlds.make_room(state, tick)
  local count, largest = 0, state
  for _, other in ipairs(storage.worlds) do
    count = count + #other.order
    if #other.order > #largest.order then
      largest = other
    end
  end
  if count < D.home_limit then
    return true
  end
  local donor = #state.order * #storage.worlds < D.home_limit and largest or state
  local index = (donor.replace - 1) % #donor.order + 1
  donor.replace = index + 1
  if can_replace(donor.homes[donor.order[index]], tick) then
    worlds.remove_home(donor, index)
    return true
  end
end

local function choose(cursor, field)
  local list = storage.worlds
  for _ = 1, #list do
    local index = ((storage[cursor] or 1) - 1) % #list + 1
    storage[cursor] = index + 1
    local state = list[index]
    if not state.paused and (field and #state[field] > 0 or not field and not state.discovered) then
      return state
    end
  end
end

local function priority_slot(start, tick, scarce)
  local target = storage.route_slot
  if not target or scarce and tick < (storage.route_due or 0) then
    return
  end
  local list, before = storage.worlds, 0
  for i = 1, start - 1 do
    before = before + #list[i].jobs
  end
  local position = 0
  for offset = 0, #list - 1 do
    local state = list[(start + offset - 1) % #list + 1]
    if offset + start == #list + 1 then
      before = 0
    end
    local count = #state.jobs
    if target > before and target <= before + count then
      local slot = position + (target - before - state.job_cursor) % count + 1
      return slot <= D.job_batch and slot or nil
    end
    position, before = position + count, before + count
  end
  storage.route_slot = 1
end

local function review_jobs(tick, budget, completed, start, slot)
  local remaining = D.job_batch
  local list = storage.worlds
  for offset = 0, #list - 1 do
    local index = (start + offset - 1) % #list + 1
    local state = list[index]
    if #state.jobs > 0 then
      state.probes = budget
      local count = math.min(#state.jobs, remaining)
      for n = 1, count do
        if slot == D.job_batch - remaining + n then
          state.probes = state.probes + 1
        end
        local i = (state.job_cursor - 1) % #state.jobs + 1
        local job = state.jobs[i]
        if missions.step(state, job, tick, state.options) then
          state.job_cursor = i + 1
        else
          missions.release(state, i, tick)
          if job.manual then
            completed(state, job, tick)
          end
          state.job_cursor = i
        end
      end
      remaining, budget = remaining - count, state.probes
      if remaining == 0 then
        storage.job_world = index + 1
        break
      end
    end
  end
  return budget, D.job_batch - remaining
end

function worlds.capacity(source)
  local jobs, active, fronts = 0, 0, 0
  for _, state in ipairs(storage.worlds) do
    jobs, active = jobs + #state.jobs, active + #state.raids
  end
  for _, history in pairs(storage.histories) do
    fronts = fronts + #history.fronts
  end
  local launch = active < source.options.limits.fronts and fronts < S.history_limit
  return jobs - #source.jobs, launch, active
end

function worlds.update(tick, budget, discover, inspect, completed)
  if tick % 60 == 0 then
    worlds.expire(tick)
  end
  local party = choose("raid_world", "raids")
  local start = ((storage.job_world or 1) - 1) % #storage.worlds + 1
  local slot = priority_slot(start, tick, party and budget == 1)
  local reserved = slot and 1 or 0
  if party then
    party.probes = budget - (storage.raid_exhausted and reserved or 0)
    raids.update(party, party.surface, tick)
    budget = party.probes + (storage.raid_exhausted and reserved or 0)
  end
  storage.raid_exhausted = budget == 0
  if budget == 0 then
    slot, reserved = nil, 0
  end
  local available, reviewed = review_jobs(tick, budget - reserved, completed, start, slot)
  if available > 0 or reviewed == 0 then
    storage.route_slot = nil
  elseif slot then
    storage.route_slot = storage.route_slot + 1
    storage.route_due = tick + D.interval * 5
  else
    storage.route_slot = storage.route_slot or 1
  end
  local scan = choose("scan_world")
  if scan then
    local chunks = math.max(1, D.discovery_batch - math.floor(reviewed / 2) - (party and 1 or 0))
    discover(scan, scan.surface, tick, chunks)
  end
  local source = choose("home_world", "order")
  if source then
    source.probes = available
    inspect(source, source.surface, tick, worlds.capacity(source))
    available = source.probes
  end
  colonies.update(tick, available)
end

return worlds
