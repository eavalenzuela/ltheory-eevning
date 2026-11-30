--!strict
-- The Production agent's jobs (Assets/Production): a copy with runs to
-- spare, so many to build from it, the runs left the pilot's.

local Assault = require("@lt/Core/Tactical/Assault")
local Blueprints = require("@lt/Core/Data/Blueprints")
local Core = require("@lt/Core/Api")
local Industry = require("@lt/Core/Assets/Industry")
local Items = require("@lt/Core/Assets/Items")
local Missions = require("@lt/Core/Assets/Missions")
local Production = require("@lt/Core/Assets/Production")
local Reactions = require("@lt/Core/Data/Reactions")
local Ships = require("@lt/Core/Data/Ships")
local State = require("@lt/Core/Kernel/State")
local Test = require("@lt/Tool/Test")
local Types = require("@lt/Core/Data/Types")

local suite = Test.Suite("Production")

local function newGame(historySeed: number?): Core.Game
  return Core.New({ galaxySeed = 1, historySeed = historySeed or 1, peaceful = true })
end

local function submit(game: Core.Game, command: State.Command): (boolean, string?)
  command.actor = game.state.player.ship
  local ok, why = Core.Submit(game, command)
  Core.Step(game)
  return ok, why
end

-- The Production agent's offers at the home station, by level.
local function orders(game: Core.Game): { State.Mission }
  local found: { State.Mission } = {}
  for _, offer in Missions.Offers(game.state, game.state.player.home) do
    if offer.slot == Missions.MAKES then
      table.insert(found, offer)
    end
  end
  return found
end

-- How many of a type are in the home station's hangar.
local function held(game: Core.Game, type: string): number
  local have = 0
  for _, item in Items.In(game.state, game.state.player.home, "hangar") do
    have += if item.type == type then item.quantity else 0
  end
  return have
end

local function stack(game: Core.Game, type: string): State.Item?
  for _, item in Items.In(game.state, game.state.player.home, "hangar") do
    if item.type == type then
      return item
    end
  end
  return nil
end

-- A game with the job of a level taken: the game and the job.
local function taken(level: number): (Core.Game, State.Mission)
  local game = newGame(1)
  game.state.standings.vessari = Assault.L5_STANDING
  local offer = assert(orders(game)[level], `no level {level} production job`)
  assert(submit(game, { kind = "AcceptMission", actor = 0, what = offer.key }))
  return game, game.state.missions[game.state.missionIds[1]]
end

-- Build so many runs from the copy the job handed over, with what they
-- call for put in the hangar first, and the job over at once.
local function build(game: Core.Game, mission: State.Mission, runs: number): (boolean, string?)
  local state = game.state
  state.skills.industry = 5
  local print = Blueprints.byProduct[mission.type]
  local plan = Industry.Plan(state, state.player.home, print, runs)
  for _, material in plan.materials do
    Items.Add(state, material.type, material.need, state.player.home, "hangar")
  end
  state.wallet += plan.fee
  local copy = assert(stack(game, Blueprints.Copy(print)), "the copy should be in the hangar")
  local ok, why = submit(game, { kind = "StartJob", actor = 0, item = copy.id, quantity = runs })
  for _, id in state.jobIds do
    state.jobs[id].ends = state.tick
  end
  Core.Step(game)
  return ok, why
end

suite:Case("the Production agent has a job at each level: a copy good for more runs than it asks for, and pays more than it is worth", function(t)
  local game = newGame(1)
  game.state.standings.vessari = Assault.L5_STANDING
  local offers = orders(game)
  t.eq(#offers, Production.LEVELS)
  for level, offer in offers do
    local print = Blueprints.byProduct[offer.type]
    t.eq({ offer.kind, offer.level, Missions.Line(offer), Missions.Division(offer.slot) } :: { any },
      { "production", level, "production", "Production" } :: { any })
    t.ok((offer.runs or 0) * print.perRun > offer.need, `{Missions.Title(offer)}: runs to spare`)
    t.ok(offer.reward > Types.Info(offer.type).basePrice * offer.need or offer.prize ~= nil, "it pays more than what it asks for is worth")
    t.ok((offer.limit or 0) >= Production.LEAST and (offer.limit or 0) <= Production.MOST)
  end
  -- (the fifth: a tech 2 hull, and the composites it calls for, for the runs asked for, handed over with it)
  local top = offers[Production.LEVELS]
  t.ok(Items.IsHull(top.type), `the fifth level is a hull: {top.type}`)
  t.eq(Ships.byId[top.type].tech, 2)
  t.ok(#(top.supplied or {}) > 0 and Reactions.byId[(top.supplied :: any)[1].type] ~= nil, "the composites come with it")
  -- (and nothing above what the standing opens: the first two at a standing of 1)
  local low = newGame(1)
  low.state.standings.vessari = 1
  t.eq(#orders(low), 2)
end)

suite:Case("only what the pilot builds after taking a job counts, and the runs to spare are theirs to keep", function(t)
  local game, mission = taken(1)
  local state = game.state
  local print = Blueprints.byProduct[mission.type]
  local copy = Blueprints.Copy(print)
  t.eq(held(game, copy), mission.runs)
  -- (bought, or had before: not built for the job)
  Items.Add(state, mission.type, mission.need, state.player.home, "hangar")
  local ship = state.ships[state.player.ship]
  local ok, why = Missions.Ready(state, ship, mission)
  t.eq({ ok, why } :: { any }, { false, `{mission.need} more to build` } :: { any })
  -- Built from the copy: it counts.
  local runs = mission.need // print.perRun
  t.ok((build(game, mission, runs)))
  t.eq(mission.done, mission.need)
  t.ok((Missions.Ready(state, ship, mission)))
  local wallet, had = state.wallet, held(game, mission.type)
  t.ok((submit(game, { kind = "CompleteMission", actor = 0, target = mission.id })))
  t.eq(state.wallet - wallet, mission.reward)
  t.eq(held(game, mission.type), had - mission.need)
  t.eq(held(game, copy), (mission.runs or 0) - runs, "the runs to spare are the pilot's")
  -- The agent's next is another.
  local next = orders(game)
  t.ok(#next > 0 and next[1].key ~= mission.key)
end)

suite:Case("a production job given up, or let lapse, takes back the copy's unused runs and what came with it", function(t)
  local game, mission = taken(5)
  local state = game.state
  local copy = Blueprints.Copy(Blueprints.byProduct[mission.type])
  local given = (mission.supplied :: { { type: string, quantity: number } })[1]
  t.eq({ held(game, copy), held(game, given.type) }, { mission.runs, given.quantity })
  -- (a tech 2 hull takes days to build: the job gives longer than the day's three)
  t.ok((mission.limit or 0) > Missions.LIMIT)
  t.ok((submit(game, { kind = "AbandonMission", actor = 0, target = mission.id })))
  t.eq({ held(game, copy), held(game, given.type), #state.missionIds }, { 0, 0, 0 })
  -- Let lapse, the same; and a run used is not taken back.
  local again, other = taken(1)
  local runs = 1
  t.ok((build(again, other, runs)))
  local otherCopy = Blueprints.Copy(Blueprints.byProduct[other.type])
  again.state.tick = other.taken + (other.limit or 0) + 1
  for _ = 1, 61 do
    Core.Step(again)
  end
  t.eq({ #again.state.missionIds, held(again, otherCopy) }, { 0, 0 })
end)

return suite
