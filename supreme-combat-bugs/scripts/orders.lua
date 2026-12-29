local D = require("scripts.decisions")
local species = require("scripts.species")
local orders = {}
local regroup_ticks = 180
local vanilla = species.catalog(false)

function orders.resting(ai, nest)
  if ai.spawner and ai.spawner ~= nest then
    return false
  end
  if not ai.has_command then
    return true
  end
  local command = ai.command
  if ai.spawner ~= nest or not command then
    return false
  end
  -- Factorio wraps nest wander in a one-step compound order on spawn.
  if command.type == defines.command.compound and #command.commands == 1 then
    command = command.commands[1]
  end
  return command.type == defines.command.wander
    and command.radius == 10
    and command.distraction == defines.distraction.by_enemy
    and not command.destination
    and not command.ticks_to_wait
    and not command.wander_in_group
end

function orders.blocked(unit, nest, state)
  if not unit.active or not unit.unit_number or state.busy[unit.unit_number] then
    return "busy"
  end
  local ai = unit.commandable
  if not ai or not nest or ai.spawner ~= nest or unit.force ~= nest.force then
    return "home"
  end
  if ai.parent_group or ai.distraction_command or not orders.resting(ai, nest) then
    return "orders"
  end
  if not species.unclaimed(unit.unit_number) then
    return "reserved"
  end
end

function orders.gather(home, state, reserve, raid, scan)
  local nest = home.nest
  local found = {}
  local list = state.catalog or vanilla
  if
    not nest.valid
    or nest.force.name ~= (state.source or "enemy")
    or state.surface and nest.surface ~= state.surface
  then
    return found
  end
  local units = list.automatic and list.pools[nest.name] or list.units
  if not list.accepts[nest.name] or #units == 0 then
    return found
  end
  local nearby = scan and scan.nest == nest and scan.units
  if not nearby then
    nearby = nest.surface.find_entities_filtered({
      position = nest.position,
      radius = D.home_radius,
      force = nest.force,
      name = units,
      limit = 40,
    })
    if scan then
      scan.nest, scan.units = nest, nearby
    end
  end
  for _, unit in ipairs(nearby) do
    if unit.valid and not orders.blocked(unit, nest, state) then
      found[#found + 1] = unit
      if
        not raid
        and #found > reserve
        and (#found > 1 or found[1].unit_number ~= home.last)
        and (not list.adaptive or #found >= reserve + 6)
      then
        break
      end
    elseif raid and unit.valid and unit.commandable and unit.commandable.parent_group then
      local group = unit.commandable.parent_group
      local command = group.command
      if
        group.is_script_driven ~= false
        and command
        and (command.type == defines.command.attack or command.type == defines.command.attack_area)
      then
        return {}
      end
    end
  end
  return found
end

local function with_hold(job, command)
  local duration = regroup_ticks + job.id % 23
  local hold = {
    type = defines.command.stop,
    ticks_to_wait = duration,
    distraction = defines.distraction.none,
  }
  job.regroup = duration
  return {
    type = defines.command.compound,
    structure_type = defines.compound_command.return_last,
    commands = { command, hold },
  }
end

function orders.walk(job, point, phase, tick, radius, hold)
  local command = {
    type = defines.command.go_to_location,
    destination = point,
    radius = radius,
    distraction = defines.distraction.none,
  }
  job.walk_radius = radius
  job.regroup = nil
  if phase == "adjust" or hold then
    command = with_hold(job, command)
  end
  job.unit.commandable.set_command(command)
  job.phase, job.goal, job.target = phase, point, nil
  job.best = D.distance(job.unit.position, point)
  job.progress = tick
end

function orders.owns(job)
  local unit = job.unit
  if
    not unit.valid
    or not unit.active
    or unit.force.name ~= (job.team or "enemy")
    or unit.surface ~= job.surface
  then
    return false
  end
  local ai = unit.commandable
  if
    not ai
    or ai.parent_group
    or ai.distraction_command
    or (ai.spawner and ai.spawner ~= job.nest)
    or not species.unclaimed(job.id)
  then
    return false
  end
  if orders.resting(ai, job.nest) then
    return true
  end
  local command = ai.command
  if not command then
    return false
  end
  if job.regroup then
    if
      command.type ~= defines.command.compound
      or command.structure_type ~= defines.compound_command.return_last
    then
      return false
    end
    local steps = command.commands
    local hold = steps[#steps]
    if
      not hold
      or hold.type ~= defines.command.stop
      or hold.ticks_to_wait ~= job.regroup
      or hold.distraction ~= defines.distraction.none
    then
      return false
    end
    if #steps == 1 then
      return true, true
    end
    if #steps ~= 2 or steps[1].distraction ~= defines.distraction.none then
      return false
    end
    command = steps[1]
  end
  if job.phase == "chase" then
    -- A destroyed target can leave an attack with a nil target until the next AI update.
    return command.type == defines.command.attack
      and command.distraction == defines.distraction.none
      and (command.target == job.target or (not command.target and not job.target.valid))
  end
  return command.type == defines.command.go_to_location
    and command.distraction == defines.distraction.none
    and (not job.walk_radius or command.radius == job.walk_radius)
    and command.destination
    and D.distance(command.destination, job.goal) < 0.0001
end

function orders.stop(job)
  if orders.owns(job) and not orders.resting(job.unit.commandable, job.nest) then
    job.unit.commandable.set_command({
      type = defines.command.stop,
      ticks_to_wait = 1,
      distraction = defines.distraction.none,
    })
  end
end

function orders.attack(job, target, regroup)
  local attack = {
    type = defines.command.attack,
    target = target,
    distraction = defines.distraction.none,
  }
  job.regroup = nil
  if regroup then
    attack = with_hold(job, attack)
  end
  job.unit.commandable.set_command(attack)
  job.phase, job.target = "chase", target
end

return orders
