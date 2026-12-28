local D = require("scripts.decisions")
local orders = {}
local regroup_ticks = 180

local names = {}
for _, size in ipairs({ "small", "medium", "big", "behemoth" }) do
  names[#names + 1] = size .. "-biter"
  names[#names + 1] = size .. "-spitter"
end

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
    and not command.ticks_to_wait
    and not command.wander_in_group
end

local function available(unit, nest, state)
  if not unit.active or state.busy[unit.unit_number] then
    return false
  end
  local ai = unit.commandable
  return ai
    and ai.spawner == nest
    and not ai.parent_group
    and not ai.distraction_command
    and orders.resting(ai, nest)
end

function orders.gather(home, state, reserve, raid)
  local nest = home.nest
  local found = {}
  for _, unit in
    ipairs(nest.surface.find_entities_filtered({
      position = nest.position,
      radius = D.home_radius,
      force = nest.force,
      name = names,
      limit = 40,
    }))
  do
    if available(unit, nest, state) then
      found[#found + 1] = unit
      if not raid and #found > reserve and (#found > 1 or found[1].unit_number ~= home.last) then
        break
      end
    elseif raid and unit.commandable and unit.commandable.parent_group then
      local group = unit.commandable.parent_group
      local command = group.command
      if
        command
        and (command.type == defines.command.attack or command.type == defines.command.attack_area)
      then
        return {}
      end
    end
  end
  return found
end

function orders.walk(job, point, phase, tick, radius)
  job.unit.commandable.set_command({
    type = defines.command.go_to_location,
    destination = point,
    radius = radius,
    distraction = defines.distraction.none,
  })
  job.phase, job.goal, job.target = phase, point, nil
  job.best = D.distance(job.unit.position, point)
  job.progress = tick
end

function orders.owns(job)
  local unit = job.unit
  if
    not unit.valid
    or not unit.active
    or unit.force.name ~= "enemy"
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
  if job.phase == "chase" then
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
    -- A destroyed target can leave an attack with a nil target until the next AI update.
    return command.type == defines.command.attack
      and (command.target == job.target or (not command.target and not job.target.valid))
  end
  return command.type == defines.command.go_to_location
    and command.destination
    and D.distance(command.destination, job.goal) < 0.01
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
  if regroup then
    regroup = regroup_ticks + job.id % 23
    local wait = {
      type = defines.command.stop,
      ticks_to_wait = regroup,
      distraction = defines.distraction.none,
    }
    attack = {
      type = defines.command.compound,
      structure_type = defines.compound_command.return_last,
      commands = { attack, wait },
    }
  end
  job.unit.commandable.set_command(attack)
  job.phase, job.target, job.regroup = "chase", target, regroup
end

return orders
