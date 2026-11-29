--!strict
-- Drones: small ships a pilot launches to work beside their own.
--
-- A drone is an item in its ship's drone bay until it is launched, and
-- then a ship of its own (a hull of class "drone", Data/Ships) that
-- belongs to the ship that launched it and flies with the orders
-- anybody's ship does. A hull can control so many at once, and a pilot
-- one for each level of the Drones skill, whichever is fewer; the bay
-- holds those and some spare. Drones go into the bay at a station.
--
-- What a drone does out of the bay follows from what it is for
-- (Data/Drones):
--   - a combat drone orbits what its owner pointed it at and fires on
--     it; with nothing pointed out, it goes for whatever is attacking
--     its owner's side; otherwise it keeps station on its owner;
--   - a mining drone cuts the rock it was pointed at, or the rock its
--     owner is cutting, and when its little hold is full flies back,
--     puts the ore in its owner's hold, and goes out again;
--   - a repair drone goes to whoever of its owner's side has lost most
--     of their armour and mends it, and otherwise keeps station.
--   - a sentry drone (Data/Drones' 'sentry') does as a combat drone does,
--     but from where it was put out: it does not move, and fires on what
--     is in reach of its gun.
-- Recalled, a drone comes back and is taken aboard, an item in the bay
-- again (a sentry, which cannot come back, is taken aboard if its
-- owner is within Drones.SCOOP of it, and waits there for them if not).
-- When its owner docks or warps, a drone near enough is taken
-- aboard and one that is not is lost.
--
-- What a drone destroys is its owner's doing (the bounty, and the
-- blame). A drone can be shot: some of the pirates on a grid go for the
-- drones rather than the ships (Tactical/Pirates), and one that is
-- destroyed leaves nothing behind.
--
-- A hired pilot's ship has its own, and its pilot sees to them
-- (Tactical/Fleet): everything here goes by the ship that launched a
-- drone, whoever flies it.
--
-- (Cut down to this. Not yet: bandwidth, drones that jam.)

local Combat = require("@lt/Core/Tactical/Combat")
local Kinds = require("@lt/Core/Data/Drones")
local Items = require("@lt/Core/Assets/Items")
local Mend = require("@lt/Core/Tactical/Mend")
local Mining = require("@lt/Core/Tactical/Mining")
local Modules = require("@lt/Core/Data/Modules")
local Pirates = require("@lt/Core/Tactical/Pirates")
local Rng = require("@lt/Core/Kernel/Rng")
local Ships = require("@lt/Core/Data/Ships")
local Space = require("@lt/Core/Tactical/Space")
local State = require("@lt/Core/Kernel/State")
local System = require("@lt/Core/Describe/System")
local Types = require("@lt/Core/Data/Types")
local Vitals = require("@lt/Core/Tactical/Vitals")

local Drones = {}

export type Event = { [string]: any }

-- How near its owner a drone has to be to be taken aboard when the
-- owner docks or warps, m. Farther off, it is lost.
Drones.SCOOP = 2500
-- How far clear of its ship's hull a drone is put out, m, and how fast
-- it is pushed away from it, m/s (mine).
local LAUNCH_CLEAR, LAUNCH_PUSH = 40, 60

-- How far off a drone orbits what it is fighting, and its owner.
local FIGHT, STATION = 800, 600

-- How many more a pilot has in hand for each level of the Fighters
-- skill, on a hull with a bay for them.
Drones.WING = 4

-- How many drones a ship can have out at once: what its hull controls,
-- or the pilot's Drones skill if that is less (a ship that is not the
-- pilot's is held only by its hull). On a hull with a bay for fighters
-- each level of the Fighters skill is four more in hand, fighters,
-- bombers or drones: a carrier controls more than Drones alone allows.
function Drones.Max(state: State.State, ship: number): number
  local record = state.ships[ship]
  local hull = if record then Ships.byId[record.type] else nil
  if record == nil or hull == nil then
    return 0
  end
  local levels = Items.Levels(state, ship)
  if levels == nil then
    return hull.drones or 0
  end
  local hand = math.max(0, levels.drones or 0)
  if Ships.CRAFT[hull.class] then
    hand += Drones.WING * math.max(0, levels.fighters or 0)
  end
  return math.min(hull.drones or 0, hand)
end

-- The drone bandwidth a ship's drones out use, Mbit/s, and what its
-- Fighter Pylons hold of it (Data/Ships' 'bandwidth'): a drone uses its
-- volume; a fighter or a bomber, out of a carrier's bay, none.
function Drones.Bandwidth(state: State.State, ship: number): number
  local used = 0
  for _, drone in Drones.Out(state, ship) do
    local kind = Kinds.byId[drone.type]
    if kind and kind.craft == nil and not kind.pylon then
      used += kind.volume
    end
  end
  for _, item in Items.Fitted(state, ship) do
    local pylon = Modules.byId[item.type].pylon
    used += if pylon then pylon.bandwidth else 0
  end
  return used
end

-- Why a ship cannot launch one of a kind, if it cannot: its hull has no
-- bay for it, whoever flies it has not the skill, or there is not the
-- bandwidth for it.
function Drones.Cannot(state: State.State, ship: number, type: Kinds.DroneType): string?
  local record = state.ships[ship]
  local hull = Ships.byId[record.type]
  local craft = type.craft
  if type.pylon then
    return `a {type.name} goes out only from its Fighter Pylon`
  end
  if craft == nil and Drones.Bandwidth(state, ship) + type.volume > (hull.bandwidth or 0) then
    return "not enough drone bandwidth"
  end
  if craft and not Ships.Carries(hull, craft) then
    return `this hull has no bay for a {string.lower(type.name)}`
  end
  local levels = Items.Levels(state, ship)
  local skill = type.skill or "drones"
  if levels and math.max(0, levels[skill] or 0) < type.level then
    local called = if skill == "fighters" then "Fighters" elseif skill == "variable.frames" then "Variable Frames" else "Drones"
    return `needs {called} {type.level} for what is in the bay`
  end
  return nil
end

-- The Drones skill of whoever flies a ship: the pilot's own, or a hired
-- pilot's grade.
function Drones.Skill(state: State.State, ship: number): number
  local levels = Items.Levels(state, ship)
  return if levels then math.max(0, levels.drones or 0) else 5
end

-- How far from its ship a ship's drones are worked (the owner's, 2026-11-20:
-- "Add a range"): so far, so much more for each level of the Drones skill,
-- and so much more for each Drone Link Augmentor fitted. A drone goes after
-- nothing farther than that from its ship. (The figures are mine.)
Drones.RANGE = 60000
Drones.RANGE_SKILL = 5000
function Drones.Reach(state: State.State, ship: number): number
  local reach = Drones.RANGE + Drones.RANGE_SKILL * Drones.Skill(state, ship)
  for _, item in Items.Fitted(state, ship) do
    local module = Modules.byId[item.type]
    reach += if module then module.droneRange or 0 else 0
  end
  return reach
end

-- Whether a ball is within a ship's drone control range.
local function inReach(state: State.State, owner: State.Ball, target: State.Ball): boolean
  return Space.Gap(owner :: any, target :: any) <= Drones.Reach(state, owner.id)
end

-- The drones a ship has out, in the order they were launched.
function Drones.Out(state: State.State, ship: number): { State.Drone }
  local found: { State.Drone } = {}
  for _, id in state.droneIds do
    if state.drones[id].owner == ship then
      table.insert(found, state.drones[id])
    end
  end
  return found
end

-- The drones in a ship's drone bay, as stacks.
local function carried(state: State.State, ship: number): { State.Item }
  local found: { State.Item } = {}
  for _, item in Items.In(state, ship, "dronebay") do
    if Kinds.byId[item.type] then
      table.insert(found, item)
    end
  end
  return found
end

-- Put what a drone has in its hold into its owner's, as much as fits.
-- Returns the units moved.
-- (Ore goes into its owner's ore hold first, where the owner has one.)
local function unload(state: State.State, drone: State.Drone): number
  local moved = 0
  for _, item in Items.In(state, drone.ship, "cargo") do
    local free = Items.ShipStats(state, drone.owner).cargo - Items.CargoUsed(state, drone.owner)
    local type = item.type
    local fits: number
    if Items.IsOre(type) then
      -- (taken out of the drone only as it is known to fit: what does
      -- not stays aboard the drone)
      local volume = Types.Info(type).volume
      local size, used = Items.OreHold(state, drone.owner)
      fits = math.min(item.quantity, math.floor((free + 1e-9) / volume) + math.floor((size - used + 1e-9) / volume))
      if fits > 0 then
        Items.Take(state, item, fits)
        Items.StowOre(state, drone.owner, type, fits, free)
      end
    else
      fits = math.min(item.quantity, math.floor((free + 1e-9) / Types.Info(type).volume))
      if fits > 0 then
        Items.Take(state, item, fits)
        Items.Add(state, type, fits, drone.owner, "cargo")
      end
    end
    moved += fits
  end
  return moved
end

-- Take a drone out of the game: its ball, what it carries, every record.
local function remove(state: State.State, id: number, reason: string, events: { Event })
  local ball = state.balls[id]
  if ball then
    Space.RemoveBall(state, ball)
    table.insert(events, { kind = "BallRemoved", ball = id, reason = reason })
  end
  for _, item in Items.In(state, id, nil) do
    Items.Take(state, item, item.quantity)
  end
  if state.ships[id] then
    state.ships[id] = nil
    State.RemoveId(state.shipIds, id)
  end
  state.drones[id] = nil
  State.RemoveId(state.droneIds, id)
end

-- Take a drone back aboard its owner: it is an item in the hold again
-- (a Trident: on its pylon again).
local function scoop(state: State.State, drone: State.Drone, events: { Event })
  local pylon = if drone.pylon then state.items[drone.pylon] else nil
  if pylon and pylon.holder == drone.owner then
    pylon.rounds = 1
    remove(state, drone.ship, "scooped", events)
    table.insert(events, { kind = "DroneScooped", owner = drone.owner, type = drone.type })
    return
  end
  -- (and what a mining drone was carrying comes aboard with it, if it fits)
  if Kinds.byId[drone.type].role == "mining" then
    unload(state, drone)
  end
  Items.Add(state, drone.type, 1, drone.owner, "dronebay")
  remove(state, drone.ship, "scooped", events)
  table.insert(events, { kind = "DroneScooped", owner = drone.owner, type = drone.type })
end

local function give(state: State.State, command: State.Command, events: { Event }): boolean
  local combat = command.kind == "LockTarget" or command.kind == "ActivateModule"
  if combat then
    if Combat.Validate(state, command) then
      Combat.Apply(state, command, events)
      return true
    end
  elseif Space.Validate(state, command) then
    Space.Apply(state, command, events)
    return true
  end
  return false
end

-- Put a drone of a kind out from a ship, beside it: from its bay, or
-- (with 'pylon', the item) a Trident from its Fighter Pylon, sent at
-- 'target'.
function Drones.Put(state: State.State, ship: State.Ship, ball: State.Ball, type: Kinds.DroneType, events: { Event },
  pylon: number?, target: number?)
  local drone = Space.NewShip(state, type.hull, type.name, ship.owner, 0)
  Items.Equip(state, drone.id, type.gun, if type.charge ~= "" then type.charge else nil)
  if type.charge ~= "" then
    Items.Add(state, type.charge, 4000, drone.id, "cargo")
  end
  -- (a variable frame's pack of swarm missiles, as many volleys loaded as
  -- it carries out, and none in its hold: refilled only by being taken
  -- aboard and launched again)
  if type.pack and type.packCharge then
    local pack = Items.Equip(state, drone.id, type.pack, type.packCharge)
    if pack then
      pack.rounds = math.min(pack.rounds, type.packRounds or 0)
    end
  end
  local n = #state.droneIds
  -- (a drone before it is launched, so that what it is counts in how it leaves: a Trident's bonus, Tactical/Vitals)
  state.drones[drone.id] = { ship = drone.id, owner = ship.id, type = type.id, target = target or 0, returning = false, near = true,
    pylon = pylon }
  -- (out of its ship's side, clear of its hull, not out of its middle: a
  -- carrier's fighters were put out inside it, a kilometre deep. Port and
  -- starboard by turns, spread along its length, a little above, going as
  -- it goes and pushed out from it. Its length is the way it is going;
  -- at rest, any way. The owner, 2026-11-28: launching "from the hull".)
  local speed = math.sqrt(ball.vx * ball.vx + ball.vy * ball.vy + ball.vz * ball.vz)
  local hx, hy, hz = if speed > 1 then ball.vx / speed else 0, if speed > 1 then ball.vy / speed else 0, if speed > 1 then ball.vz / speed else 1
  -- (its side: square to its length and to the world's up)
  local sx, sz = -hz, hx
  local across = math.sqrt(sx * sx + sz * sz)
  if across < 1e-3 then
    sx, sz, across = 1, 0, 1
  end
  sx, sz = sx / across, sz / across
  local side = if n % 2 == 0 then 1 else -1
  local out = ball.radius + LAUNCH_CLEAR
  local along = ((n // 2) % 5 - 2) * ball.radius * 0.18
  local launched = Space.Launch(state, drone, ball.system, ball.x + sx * side * out + hx * along, ball.y + hy * along + LAUNCH_CLEAR * 0.3,
    ball.z + sz * side * out + hz * along)
  -- (a sentry stays where it is put)
  if not type.sentry then
    launched.vx, launched.vy, launched.vz = ball.vx + sx * side * LAUNCH_PUSH, ball.vy, ball.vz + sz * side * LAUNCH_PUSH
  end
  table.insert(state.droneIds, drone.id)
  table.insert(events, { kind = "BallAdded", ball = launched.id })
  table.insert(events, { kind = "DroneLaunched", owner = ship.id, drone = drone.id })
end

function Drones.Validate(state: State.State, command: State.Command): (boolean, string?)
  local ship = state.ships[command.actor]
  local ball = state.balls[command.actor]
  if ship == nil then
    return false, "no such ship"
  elseif ball == nil then
    return false, "docked"
  elseif ball.warp and ball.warp.stage == "warp" then
    return false, "in warp"
  end
  local out = Drones.Out(state, ship.id)
  local kind = command.kind
  if kind == "LaunchDrones" then
    if #carried(state, ship.id) == 0 then
      return false, "no drones in the drone bay"
    elseif (Ships.byId[ship.type].drones or 0) == 0 then
      return false, "this hull controls no drones"
    elseif #out >= Drones.Max(state, ship.id) then
      return false, if Drones.Max(state, ship.id) == 0 then "needs Drones 1" else "as many drones are out as can be controlled"
    end
    -- (a tech 2 drone takes more of the skill than a plain one, and a
    -- fighter or a bomber a bay for it and a skill of its own: something
    -- in the bay has to be what this ship and its pilot can launch)
    local why: string? = nil
    for _, stack in carried(state, ship.id) do
      local cannot = Drones.Cannot(state, ship.id, Kinds.byId[stack.type])
      if cannot == nil then
        return true
      end
      why = why or cannot
    end
    return false, why
  elseif kind == "RecallDrones" then
    return #out > 0, if #out > 0 then nil else "no drones are out"
  elseif kind == "EngageDrones" then
    if #out == 0 then
      return false, "no drones are out"
    end
    -- (a rock, for the mining drones to cut)
    local rock = Space.Object(state, command.target or 0)
    if rock and Mining.Rock(rock) then
      if Space.SystemOf(state, rock.id) ~= ball.system or rock.site ~= ball.grid then
        return false, "target is not on grid"
      end
      return true
    end
    local target = state.balls[command.target or 0]
    if target == nil or target.id == ball.id or state.drones[target.id] then
      return false, "no such target"
    elseif target.system ~= ball.system or target.grid ~= ball.grid then
      return false, "target is not on grid"
    elseif not inReach(state, ball, target) then
      return false, `beyond drone control range ({math.floor(Drones.Reach(state, ball.id) / 1000)} km)`
    end
    return true
  end
  return false, `unknown command '{kind}'`
end

function Drones.Apply(state: State.State, command: State.Command, events: { Event })
  local ship = state.ships[command.actor]
  local ball = state.balls[command.actor]
  local kind = command.kind
  if kind == "LaunchDrones" then
    -- As many as there is room to control, from the stacks in the hold.
    local room = Drones.Max(state, ship.id) - #Drones.Out(state, ship.id)
    for _, stack in carried(state, ship.id) do
      -- (what the pilot has not the skill for, or the hull the bay for,
      -- stays where it is)
      while room > 0 and state.items[stack.id] and Drones.Cannot(state, ship.id, Kinds.byId[stack.type]) == nil do
        local type = Kinds.byId[stack.type]
        Items.Take(state, stack, 1)
        Drones.Put(state, ship, ball, type, events)
        room -= 1
      end
    end
  elseif kind == "RecallDrones" then
    for _, drone in Drones.Out(state, ship.id) do
      drone.returning = true
      drone.target = 0
    end
  elseif kind == "EngageDrones" then
    -- (a rock is for the mining drones, and a ship for those that fight:
    -- the others carry on as they were)
    local rock = Space.Object(state, command.target :: number) ~= nil
    for _, drone in Drones.Out(state, ship.id) do
      local role = Kinds.byId[drone.type].role
      if (rock and role == "mining") or (not rock and role == "combat") then
        drone.returning = false
        drone.target = command.target :: number
      end
    end
  end
end

-- The rock a ship is cutting, or has locked: what its mining drones go
-- for when no rock has been pointed out to them.
local function working(state: State.State, owner: State.Ball): System.Object?
  for _, running in owner.vitals.running do
    local item = state.items[running.item]
    local rock = if item and Modules.byId[item.type].miner then Space.Object(state, running.target) else nil
    -- (a cloud is nothing to a drone: it cuts rock)
    if rock and Mining.Rock(rock) and Mining.Left(state, rock) > 0 then
      return rock
    end
  end
  for _, lock in owner.vitals.locks do
    local rock = Space.Object(state, lock.target)
    if rock and Mining.Rock(rock) and Mining.Left(state, rock) > 0 then
      return rock
    end
  end
  return nil
end

-- The ships of a drone's owner's side: for a repair drone to look over.
local function side(state: State.State): { number }
  local ids: { number } = { state.player.ship }
  for _, id in state.fleetIds do
    table.insert(ids, state.fleet[id].ship)
  end
  for _, id in state.droneIds do
    table.insert(ids, id)
  end
  return ids
end

-- Keep station on the owner, with nothing locked.
local function station(state: State.State, ball: State.Ball, owner: State.Ball, events: { Event })
  if #ball.vitals.locks > 0 then
    ball.vitals.locks, ball.vitals.running = {}, {}
  end
  if not (ball.mode == "orbit" and ball.target == owner.id) then
    give(state, { kind = "Orbit", actor = ball.id, target = owner.id, range = 600 }, events)
  end
end

-- A mining drone's tick: out to the rock and cutting, or back with a
-- full hold.
local function mine(state: State.State, drone: State.Drone, ball: State.Ball, owner: State.Ball, events: { Event })
  local rock = Space.Object(state, drone.target)
  if rock == nil or not Mining.Rock(rock) or rock.site ~= owner.grid or Mining.Left(state, rock) <= 0 then
    rock = working(state, owner)
    drone.target = if rock then rock.id else 0
  end
  local capacity = Items.ShipStats(state, ball.id).cargo
  local used = Items.CargoUsed(state, ball.id)
  if used > 0 and (used >= 0.7 * capacity or rock == nil) then
    -- Back with it. (If the owner's hold is full it waits beside them.)
    ball.vitals.locks, ball.vitals.running = {}, {}
    if Space.Gap(ball :: any, owner :: any) < 400 then
      local moved = unload(state, drone)
      if moved > 0 then
        table.insert(events, { kind = "DroneDelivered", owner = owner.id, drone = ball.id, units = moved })
      end
    elseif not (ball.mode == "approach" and ball.target == owner.id) then
      give(state, { kind = "Approach", actor = ball.id, target = owner.id, range = 0 }, events)
    end
    return
  elseif rock == nil then
    station(state, ball, owner, events)
    return
  end
  if not (ball.mode == "orbit" and ball.target == rock.id) then
    ball.vitals.locks, ball.vitals.running = {}, {}
    give(state, { kind = "Orbit", actor = ball.id, target = rock.id, range = 500 }, events)
  end
  local locked, targeted = false, false
  for _, lock in ball.vitals.locks do
    if lock.target == rock.id then
      targeted, locked = true, lock.locked
    end
  end
  if not targeted then
    give(state, { kind = "LockTarget", actor = ball.id, target = rock.id }, events)
  elseif locked then
    for _, item in Items.Fitted(state, ball.id) do
      give(state, { kind = "ActivateModule", actor = ball.id, item = item.id, target = rock.id }, events)
    end
  end
end

-- A repair drone's tick: to whoever of its side has lost most armour,
-- and mending.
local function repair(state: State.State, ball: State.Ball, owner: State.Ball, events: { Event })
  local friends = side(state)
  local worst = Mend.Hurt(state, ball, friends, "armor", math.huge)
  if worst == nil then
    Mend.Tend(state, ball, friends, events)
    if #ball.vitals.running == 0 then
      station(state, ball, owner, events)
    end
    return
  end
  if not (ball.mode == "orbit" and ball.target == worst.id) then
    give(state, { kind = "Orbit", actor = ball.id, target = worst.id, range = 700 }, events)
  end
  Mend.Tend(state, ball, friends, events)
end

-- Once a tick: every drone does what it is for.
-- A Trident lost: its pylon is empty until one is put on it in a station.
local function emptied(state: State.State, drone: State.Drone)
  local pylon = if drone.pylon then state.items[drone.pylon] else nil
  if pylon then
    pylon.charge, pylon.rounds = "", 0
  end
end

-- The Fighter Pylons that are switched on send their fighters out at
-- their targets, if there is room for one more drone out; and the
-- fighters of pylons that are not come home.
local function pylons(state: State.State, events: { Event })
  local out: { [number]: State.Drone } = {}
  for _, id in state.droneIds do
    local drone = state.drones[id]
    if drone.pylon then
      out[drone.pylon] = drone
    end
  end
  local on: { [number]: boolean } = {}
  for _, id in state.ballIds do
    local ball = state.balls[id]
    if ball and state.ships[id] and #ball.vitals.running > 0 and not (ball.warp and ball.warp.stage == "warp") then
      for _, running in ball.vitals.running do
        local item = state.items[running.item]
        local pylon = if item then Modules.byId[item.type].pylon else nil
        if pylon and item and item.charge ~= "" and not running.stopping then
          on[item.id] = true
          local drone = out[item.id]
          if drone then
            drone.target, drone.returning = running.target, false
          elseif item.rounds >= 1 and #Drones.Out(state, id) < Drones.Max(state, id) then
            item.rounds = 0
            Drones.Put(state, state.ships[id], ball, Kinds.byId[pylon.drone], events, item.id, running.target)
          end
        end
      end
    end
  end
  for item, drone in out do
    if not on[item] then
      drone.returning, drone.target = true, 0
    end
  end
end

-- A carrier flown by the game (the pirates', the Drowned's, or a
-- people's: 2026-11-27, it was the pirates' alone) with somebody to go
-- for sends what is in its bay, and points all it has out at them: every
-- few seconds, as a pilot would. (Tactical/Pirates gives it its prey.)
local function sends(state: State.State, events: { Event })
  if state.tick % 5 ~= 0 then
    return
  end
  for _, id in state.pilotIds do
    local pilot, ship, ball = state.pilots[id], state.ships[id], state.balls[id]
    local prey = state.balls[pilot.prey]
    if ship and ball and prey and ship.owner ~= "player" and ship.owner ~= "member" and (Ships.byId[ship.type].drones or 0) > 0 then
      local launch: State.Command = { kind = "LaunchDrones", actor = id }
      if #carried(state, id) > 0 and Drones.Validate(state, launch) then
        Drones.Apply(state, launch, events)
      end
      local astray = false
      for _, drone in Drones.Out(state, id) do
        astray = astray or drone.target ~= prey.id
      end
      local engage: State.Command = { kind = "EngageDrones", actor = id, target = prey.id }
      if astray and Drones.Validate(state, engage) then
        Drones.Apply(state, engage, events)
      end
    end
  end
end

function Drones.Step(state: State.State, events: { Event })
  pylons(state, events)
  sends(state, events)
  for _, id in table.clone(state.droneIds) do
    local drone = state.drones[id]
    local ball = state.balls[id]
    local owner = state.balls[drone.owner]
    if ball == nil or state.ships[id] == nil then
      -- (destroyed: whoever did it has seen to the rest)
      emptied(state, drone)
      state.drones[id] = nil
      State.RemoveId(state.droneIds, id)
      table.insert(events, { kind = "DroneLost", owner = drone.owner, type = drone.type, destroyed = true })
    elseif owner == nil or state.ships[drone.owner] == nil or (owner.warp and owner.warp.stage == "warp") or owner.system ~= ball.system then
      -- Its owner has docked, warped or gone: aboard if it was near, lost if not.
      if drone.near and state.ships[drone.owner] then
        scoop(state, drone, events)
      else
        emptied(state, drone)
        remove(state, id, "lost", events)
        table.insert(events, { kind = "DroneLost", owner = drone.owner, type = drone.type })
      end
    else
      local gap = Space.Gap(ball :: any, owner :: any)
      drone.near = gap <= Drones.SCOOP
      local sentry = Kinds.byId[drone.type].sentry == true
      if drone.returning and sentry then
        -- (it cannot come: it is taken aboard from where it is, once the owner is near enough)
        if drone.near then
          scoop(state, drone, events)
        elseif #ball.vitals.locks > 0 then
          ball.vitals.locks, ball.vitals.running = {}, {}
        end
      elseif drone.returning then
        if drone.stance then
          drone.stance, drone.changed = nil, state.tick
          drone.dash, drone.dashes, drone.range = nil, nil, nil
          Vitals.Refresh(state, ball)
          table.insert(events, { kind = "FrameChanged", drone = id, stance = "fighter" })
        end
        if gap < 300 then
          scoop(state, drone, events)
        elseif not (ball.mode == "approach" and ball.target == owner.id) then
          ball.vitals.locks, ball.vitals.running = {}, {}
          give(state, { kind = "Approach", actor = id, target = owner.id, range = 0 }, events)
        end
      elseif Kinds.byId[drone.type].role == "mining" then
        mine(state, drone, ball, owner, events)
      elseif Kinds.byId[drone.type].role == "repair" then
        repair(state, ball, owner, events)
      else
        local prey: State.Ball? = state.balls[drone.target]
        if prey == nil or prey.system ~= ball.system or prey.grid ~= ball.grid or not inReach(state, owner, prey) then
          drone.target = Pirates.Hunting(state, owner)
          prey = state.balls[drone.target]
          -- (nothing beyond its ship's control range)
          if prey and not inReach(state, owner, prey) then
            drone.target, prey = 0, nil
          end
        end
        -- (a variable frame changes to a mech close in, and back to a
        -- fighter to go anywhere else: Data/Drones' MECH)
        local frame = Kinds.byId[drone.type].craft == "frame"
        if frame then
          local want: string? = if prey and Space.Gap(ball :: any, prey :: any) <= Kinds.MECH.transform then "mech" else nil
          if drone.stance ~= want then
            drone.stance, drone.changed = want, state.tick
            drone.dash, drone.dashes, drone.range = nil, nil, nil
            Vitals.Refresh(state, ball)
            table.insert(events, { kind = "FrameChanged", drone = id, stance = want or "fighter" })
          end
        end
        local fight = if frame and drone.stance == "mech" then Kinds.MECH.range else FIGHT
        if prey == nil then
          if #ball.vitals.locks > 0 then
            ball.vitals.locks, ball.vitals.running = {}, {}
          end
          if not sentry and not (ball.mode == "orbit" and ball.target == owner.id) then
            give(state, { kind = "Orbit", actor = id, target = owner.id, range = STATION }, events)
          end
        else
          -- (a mech dashes across its target's line of fire now and then,
          -- and comes back to circle it nearer or farther: Data/Drones' MECH)
          local dashing = false
          if frame and drone.stance == "mech" then
            local mech = Kinds.MECH
            local due = drone.dashes or (state.tick + mech.every[1])
            drone.dashes = due
            if drone.dash and state.tick < drone.dash then
              dashing = true
            elseif state.tick >= due then
              local rng = Rng.For(state.historySeed, id, state.tick, 2211)
              -- (square to the line to its target, any way round it)
              local tx, ty, tz = prey.x - ball.x, prey.y - ball.y, prey.z - ball.z
              local far = math.max(math.sqrt(tx * tx + ty * ty + tz * tz), 1)
              tx, ty, tz = tx / far, ty / far, tz / far
              local ax, ay, az = Rng.Float(rng, -1, 1), Rng.Float(rng, -0.4, 0.4), Rng.Float(rng, -1, 1)
              local along = ax * tx + ay * ty + az * tz
              ax, ay, az = ax - tx * along, ay - ty * along, az - tz * along
              -- (and a little toward it, or away, to stay about its range)
              local lean = if far > fight * 1.3 then 0.4 elseif far < fight * 0.7 then -0.4 else 0
              ax, ay, az = ax + tx * lean, ay + ty * lean, az + tz * lean
              if ax * ax + ay * ay + az * az > 1e-6 then
                give(state, { kind = "Goto", actor = id, x = ax, y = ay, z = az }, events)
                drone.dash = state.tick + mech.dash
                dashing = true
              end
              drone.dashes = state.tick + Rng.Int(rng, mech.every[2] - mech.every[1] + 1) + mech.every[1]
              fight = Rng.Float(rng, mech.ranges[1], mech.ranges[2])
              drone.range = fight
            end
            fight = drone.range or fight
          end
          if not dashing and not sentry and not (ball.mode == "orbit" and ball.target == prey.id and ball.range == fight) then
            give(state, { kind = "Orbit", actor = id, target = prey.id, range = fight }, events)
          end
          local locked, targeted = false, false
          for _, lock in ball.vitals.locks do
            if lock.target == prey.id then
              targeted, locked = true, lock.locked
            end
          end
          if not targeted then
            give(state, { kind = "LockTarget", actor = id, target = prey.id }, events)
          elseif locked then
            for _, item in Items.Fitted(state, id) do
              if Modules.byId[item.type].weapon then
                give(state, { kind = "ActivateModule", actor = id, item = item.id, target = prey.id }, events)
              end
            end
          end
        end
      end
    end
  end
end

return Drones
