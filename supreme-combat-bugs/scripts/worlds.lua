local D = require("scripts.decisions")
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

function worlds.find(surface)
  for _, state in ipairs(storage.worlds) do
    if state.surface == surface then
      return state
    end
  end
end

function worlds.pause(state, tick)
  if state.paused then
    return
  end
  raids.cancel(state, tick)
  for i = #state.jobs, 1, -1 do
    missions.release(state, i, tick)
  end
  state.distress = nil
  state.scout_result = nil
  state.homes, state.order = {}, {}
  state.chunks, state.discovered, state.paused = nil, false, true
end

local function excluded(job, catalog)
  return not job.nest.valid
    or not catalog.accepts[job.nest.name]
    or (job.unit.valid and not species.matches(catalog, job.nest.name, job.unit.name))
end

function worlds.remove_home(state, index)
  local id = table.remove(state.order, index)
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

function worlds.configure(primary, surfaces, catalog, refresh, tick)
  local list, retained = {}, {}
  for _, surface in ipairs(surfaces) do
    local state = surface == primary and storage.recon or worlds.find(surface)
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
    end
    local index = surface.index
    local history = storage.histories[index]
    if not history or history.surface ~= surface then
      history = { surface = surface, fronts = state.fronts or {} }
      storage.histories[index] = history
    end
    history.active = true
    state.surface, state.fronts = surface, history.fronts
    state.alerts = storage.recon.alerts
    revise_species(state, catalog, tick)
    refresh(state, surface, tick)
    retained[state] = true
    list[#list + 1] = state
  end
  for _, state in ipairs(storage.worlds) do
    if not retained[state] then
      worlds.pause(state, tick)
      if state.surface.valid then
        local history = storage.histories[state.surface.index]
        if history then
          history.active = false
        end
      end
    end
  end
  storage.worlds = list
  worlds.expire(tick)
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

local function review_jobs(tick, budget, completed)
  local remaining = D.job_batch
  local list = storage.worlds
  local start = ((storage.job_world or 1) - 1) % #list + 1
  for offset = 0, #list - 1 do
    local index = (start + offset - 1) % #list + 1
    local state = list[index]
    if #state.jobs > 0 then
      state.probes = budget
      local count = math.min(#state.jobs, remaining)
      for _ = 1, count do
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
  return budget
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
  if party then
    party.probes = budget
    raids.update(party, party.surface, tick)
    budget = party.probes
  end
  budget = review_jobs(tick, budget, completed)
  local scan = choose("scan_world")
  if scan then
    discover(scan, scan.surface, tick)
  end
  local source = choose("home_world", "order")
  if source then
    source.probes = budget
    inspect(source, source.surface, tick, worlds.capacity(source))
  end
end

return worlds
