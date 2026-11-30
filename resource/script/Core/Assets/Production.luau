--!strict
-- Production jobs (the owner's, 2026-11-29): the Production agent hands
-- the pilot a copy of a blueprint good for more runs than the job needs,
-- and asks for so many of what it builds, built by the pilot and brought
-- to the station. The job pays; and what is left of the copy is the
-- pilot's to keep ("they may give you a T2 ship BPC that has 3 runs, and
-- ask you to deliver 2 of them ... That would leave you with a free BPC
-- run for the last ship").
--
-- The owner's rulings: only what the pilot builds after taking the job
-- counts (a factory job's end tallies it: Assets/Industry); the pilot
-- finds the materials, but at tech 2 the agent hands over the composites
-- moons give (Data/Reactions), for the runs the job needs; the time to
-- do it is longer the longer it takes to build; and a job given up, or
-- let lapse, takes back the copy's runs that are still unused.
--
-- The ladder, by level:
--   1  a plain small module
--   2  a plain medium or large module, or a plain frigate of the people's
--   3  a tech 2 small or medium module, or a plain destroyer or cruiser
--   4  a tech 2 large module, or a plain battlecruiser or battleship
--   5  a tech 2 hull of the people's own, a frigate to a battlecruiser
local Blueprints = require("@lt/Core/Data/Blueprints")
local Constants = require("@lt/Core/Data/Constants")
local Items = require("@lt/Core/Assets/Items")
local Modules = require("@lt/Core/Data/Modules")
local Reactions = require("@lt/Core/Data/Reactions")
local Rng = require("@lt/Core/Kernel/Rng")
local Ships = require("@lt/Core/Data/Ships")
local State = require("@lt/Core/Kernel/State")
local Types = require("@lt/Core/Data/Types")

local Production = {}

Production.LEVELS = 5
-- What a job pays, as a share of what it asks for is worth (the pilot
-- finds the materials, which come to somewhat over half of that): the
-- materials back, the time and a margin, beside the runs left over.
Production.PAY = 1.3
-- The standing a finished job earns, for each level.
Production.CREDIT = 0.1
-- How long the pilot has: twice the time to build what is asked for,
-- and two days more, and between three days and a fortnight.
local DAY = math.ceil(86400 / Constants.TICK)
Production.LEAST, Production.MOST = 3 * DAY, 14 * DAY

-- How many runs a job at each level asks for (least, most), and how many
-- more the copy has (least, most): generous low, one at the top.
local ASK = { { 5, 8 }, { 3, 5 }, { 2, 4 }, { 2, 3 }, { 2, 2 } }
local SPARE = { { 2, 3 }, { 2, 2 }, { 1, 2 }, { 1, 1 }, { 1, 1 } }
-- (a hull's job asks for fewer: hulls are long to build)
local HULL_ASK = { { 3, 3 }, { 2, 3 }, { 2, 2 }, { 1, 2 }, { 2, 2 } }

-- How big a module is: by its name, or its weapon's size (as Data/Blueprints).
local function sizeOf(module: Modules.ModuleType): number
  if string.find(module.id, ".large", 1, true) then
    return 3
  elseif string.find(module.id, ".medium", 1, true) then
    return 2
  end
  return if module.weapon then module.weapon.mount or module.weapon.size else 1
end

-- The modules a level's job may be for: plain (tech 1, no make of anybody's
-- own, sold and not invented), or tech 2 (invented), by size.
local PLAIN: { [number]: { string } } = { {}, {}, {} }
local IMPROVED: { [number]: { string } } = { {}, {}, {} }
for _, module in Modules.list do
  local print = Blueprints.byProduct[module.id]
  local size = sizeOf(module)
  if print and not print.rare and size >= 1 and size <= 3 and (module.meta or 0) == 0 then
    if module.tech == 2 and print.invented then
      table.insert(IMPROVED[size], module.id)
    elseif module.tech ~= 2 and not print.invented then
      table.insert(PLAIN[size], module.id)
    end
  end
end

-- A people's hulls of some classes, plain or tech 2, that are built from
-- prints (not rare): theirs, or, if they have none, anybody's.
local function hulls(people: string, classes: { string }, tech: number): { string }
  local found: { string }, anybody: { string } = {}, {}
  for _, hull in Ships.list do
    local print = Blueprints.byProduct[hull.id]
    if print and not print.rare and table.find(classes, hull.class) and (hull.tech or 1) == tech then
      table.insert(anybody, hull.id)
      if hull.lineage == people then
        table.insert(found, hull.id)
      end
    end
  end
  return if #found > 0 then found else anybody
end

local function pick(rng: Rng.Rng, from: { string }): string?
  return if #from > 0 then from[Rng.Int(rng, #from) + 1] else nil
end

local function within(rng: Rng.Rng, range: { number }): number
  return range[1] + Rng.Int(rng, range[2] - range[1] + 1)
end

export type Order = {
  product: string,     -- what is to be built
  need: number,        -- units of it to bring
  runs: number,        -- the runs the copy handed over is good for
  supplied: { { type: string, quantity: number } },   -- what the agent hands over beside it
}

-- What a job of a level from a people's agent asks for. Nil if there is
-- nothing to ask for (no such product).
function Production.Order(rng: Rng.Rng, level: number, people: string): Order?
  local hull = Rng.Chance(rng, if level == 5 then 1 elseif level == 1 then 0 else 0.4)
  local product: string?
  if level == 1 then
    product = pick(rng, PLAIN[1])
  elseif level == 2 then
    product = if hull then pick(rng, hulls(people, { "frigate" }, 1)) else pick(rng, if Rng.Chance(rng, 0.5) then PLAIN[2] else PLAIN[3])
  elseif level == 3 then
    product = if hull then pick(rng, hulls(people, { "destroyer", "cruiser" }, 1))
      else pick(rng, if Rng.Chance(rng, 0.5) then IMPROVED[1] else IMPROVED[2])
  elseif level == 4 then
    product = if hull then pick(rng, hulls(people, { "battlecruiser", "battleship" }, 1)) else pick(rng, IMPROVED[3])
  else
    product = pick(rng, hulls(people, { "frigate", "destroyer", "cruiser", "battlecruiser" }, 2))
  end
  if product == nil then
    return nil
  end
  local print = Blueprints.byProduct[product]
  local isHull = Items.IsHull(product)
  local runs = within(rng, if isHull then HULL_ASK[level] else ASK[level])
  local spare = within(rng, SPARE[level])
  -- (the composites moons give, for the runs the job needs: what tech 2 calls for that the pilot can hardly find)
  local supplied: { { type: string, quantity: number } } = {}
  for _, material in print.materials do
    if Reactions.byId[material.type] then
      table.insert(supplied, { type = material.type, quantity = math.ceil(material.quantity * runs) })
    end
  end
  return { product = product, need = runs * print.perRun, runs = runs + spare, supplied = supplied }
end

-- What a job for so many of a product pays, before the agent's own bonus,
-- and the standing it earns at its level.
function Production.Pay(product: string, need: number, level: number): (number, number)
  return math.floor(Types.Info(product).basePrice * need * Production.PAY), Production.CREDIT * level
end

-- How long the pilot has to do a job, in ticks.
function Production.Limit(product: string, need: number): number
  local print = Blueprints.byProduct[product]
  local runs = math.ceil(need / print.perRun)
  local ticks = math.ceil(2 * print.seconds * runs / Constants.TICK) + 2 * DAY
  return math.clamp(ticks, Production.LEAST, Production.MOST)
end

-- A factory job has ended, having built so many of a product: what the
-- pilot builds after taking a production job for it counts toward it.
function Production.Built(state: State.State, product: string, quantity: number, started: number)
  for _, id in state.missionIds do
    local mission = state.missions[id]
    if quantity > 0 and mission.kind == "production" and mission.type == product and started >= mission.taken
      and mission.done < mission.need then
      local counted = math.min(quantity, mission.need - mission.done)
      mission.done += counted
      quantity -= counted
    end
  end
end

-- Take up to so many of a type back from wherever the pilot keeps things
-- (any station's hangars, and the holds of the pilot's ships), the
-- station's own hangar first. How many were taken.
local function takeBack(state: State.State, type: string, quantity: number, station: number): number
  local taken = 0
  local function from(item: State.Item)
    if taken < quantity and item.type == type and item.slot == 0 then
      local take = math.min(quantity - taken, item.quantity)
      Items.Take(state, item, take)
      taken += take
    end
  end
  for _, item in Items.In(state, station) do
    if Items.IsStore(item.place) then
      from(item)
    end
  end
  for _, id in table.clone(state.itemIds) do
    local item = state.items[id]
    if item and (Items.IsStore(item.place)
      or (item.place == "cargo" and state.ships[item.holder] and state.ships[item.holder].owner == "player")) then
      from(item)
    end
  end
  return taken
end

-- A job given up or let lapse: the copy's runs still unused go back to
-- the agent, and what they handed over beside it, as much as is left.
function Production.Return(state: State.State, mission: State.Mission)
  local print = Blueprints.byProduct[mission.type]
  if print and mission.runs then
    takeBack(state, Blueprints.Copy(print), mission.runs, mission.station)
  end
  for _, given in mission.supplied or ({} :: { { type: string, quantity: number } }) do
    takeBack(state, given.type, given.quantity, mission.station)
  end
end

-- Taking a job: the copy and what comes with it, into the hangar there.
function Production.Hand(state: State.State, mission: State.Mission, station: number)
  local print = Blueprints.byProduct[mission.type]
  Items.Add(state, Blueprints.Copy(print), mission.runs or 0, station, "hangar")
  for _, given in mission.supplied or ({} :: { { type: string, quantity: number } }) do
    Items.Add(state, given.type, given.quantity, station, "hangar")
  end
end

return Production
