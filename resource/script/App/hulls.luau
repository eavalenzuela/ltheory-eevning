--!strict
-- The hull browser: the hulls the engine's first generator makes
-- (Item/ShipType/Generate), one at a time, by seed. A person runs it in
-- a window (bin/launch hulls) and goes through the seeds; script/hulls
-- makes a sheet of many of them, off the screen.
--
--   Left, Right    the seed before, the seed after
--   Down, Up       ten seeds back, ten on
--   R              a seed at random
--   B              broad hulls only, or all of them: most of what the
--                  generator grows is long and thin, and with this on
--                  the seeds stepped to are those at least a third as
--                  wide as they are long
--   [ and ]        a smaller hull, a bigger one (the generator's "scale":
--                  how many plates it grows, and whether it has decks)
--   P              the next paint: bare, as the engine made them, then
--                  each of the game's
--   S              the next style: the generator's own numbers, then the
--                  other sets of them there are (Hull.STYLES: how long
--                  its rows are, how far it may reach, how it is bent,
--                  how far its plates' edges are eased)
--   A              its two sides alike, or not: any style can be had
--                  with one side of the hull not the other's twin
--                  (Hull.ASYM: what is kept says "+asym" after the style)
--   (G steps through the small craft too, the variable frame last: O
--                  changes it from a fighter to a mech and back)
--   F              as a ship: a frigate's guns and engines on it, then a
--                  destroyer's, a cruiser's, a battleship's, then each
--                  class of the ladder above (attack battlecruiser,
--                  battlecruiser, capital industrial, siege dreadnought,
--                  carrier, dreadnought, supercarrier), then the three
--                  that work (hauler, mining barge, freighter), then none.
--                  The engines go on the ends the hull has astern and
--                  the guns where the game's rule of hardpoints lets
--                  them (Hull.GrownShip); it says so if there is no room
--   1 to 8         surface detail, each kind on or off (Hull.DETAILS):
--                  antennas, pipes, greebles, lights, rivets, and the
--                  moving parts: dishes, rotors (rings, drums, collars,
--                  spars) and vanes (mode parts, on a hull shown as a
--                  ship of a class that runs a mode). Here antennas are
--                  moving parts too (Game/View/Movers).
--   9              fins (stabilisers, wings and canards, spines)
--   M              fins symmetric (every one mirrored or on the centre
--                  line), or as the dice lay them ("symmetric" on the line)
--   W, C, E, O     what the ship is doing, for its moving parts: in warp,
--                  scanning, electronic warfare aimed (at the camera),
--                  its mode running
--   , and .        the seed of the kind last switched, back and on: its
--                  dice are its own, so it is laid out afresh and the
--                  others stay (0, the hull's own; kept as "antennas:17")
--   the search box (top right; click it, type, Return): a seed, to go
--                  to it; or a hull's name, or part of one (owari,
--                  cruiser.ouyou), to build it again as
--                  its file in resource/hull/ships has it (or, a hull that is
--                  no line of it, a navy hull, as the game builds it): its seed, size,
--                  style and detail, as a ship of its class, painted if
--                  its line says so. Return again goes to the next hull
--                  the words fit.
--   G              small craft (Game/View/Craft): a light, medium or
--                  heavy combat drone, a fighter, a bomber, a sentry
--                  drone's gun pod, then hulls
--                  again; Left and Right step its seed, P its paint
--   K              keep this one: its line goes in cache/hulls-kept.txt
--                  (for a hull found by name, written to its file: its
--                  seed, size, style, paint and detail as shown)
--   T              place dishes, antennas, rings, drums, spars and vane fans
--                  on the hull found by name, by
--                  mouse (Hull.Placed; in its file, resource/hull/ships/<its id>.json):
--                    Tab          the next kind of part to put down
--                    left click   on the hull: put one down there, or pick
--                                 up the one there; drag it over the hull
--                    [ and ]      the part picked: smaller, bigger
--                    , and .      turned about its upright
--                    Up, Down     an antenna leaning back further or less;
--                                 a dish's head higher or lower; a ring,
--                                 drum or spar turning faster or slower; a
--                                 vane fan opening wider or less
--                  (an engine fills the flat of the hull clicked on, its
--                  fire the shape of it, a little in from its edges: in
--                  place of the hull's own engines, once there is one;
--                  [ and ] make its opening bigger or smaller)
--                  (a ring or a drum goes round the hull where it is
--                  clicked along it, sized to the hull there; [ and ] make
--                  its outside, or a drum's length, bigger or smaller)
--                    M            with a twin across the centre line, or not
--                    Delete       taken off
--                  (a hull with no parts file starts from the generator's
--                  parts, so that saving keeps them: nothing is written
--                  until Save)
--                  and the buttons: Open (the file, as saved), Save, Bake
--                  (the generator's dishes and antennas, to start from) and
--                  Done. Each part is green where it keeps clear of the
--                  hull through all it does and stands on it, red where not
--                  (Game/View/Clearance)
--   Y              the hull found by name a final asset, or not: its
--                  file's 'final' ("Yes"), and docs/ships.md made again
--                  with it (Tool/ShipPage)
--   L              read the hull found by name from its files again (its
--                  .glb and its parts): done by itself, too, every two
--                  seconds or so, when either has changed on disk
--   X              export the hull found by name, as the game draws it,
--                  for Blender: cache/hulls-export/<its id>.glb (Game/
--                  View/Remodel says what is in it). Put back in
--                  resource/model/hulls/<its id>.glb, the hull is drawn
--                  from that file, here and in the game
--   Space          stop it turning, or start it
--   right-drag turns it, the wheel moves in and out
--
-- A hull is what its seed and its size make it, whatever the paint: the
-- bare one is the generator's own model, and the painted one is the
-- same draws through Game/View/Hull (Hull.Grown).

local AppShell = require("@lt/AppShell")
local Clearance = require("@lt/Game/View/Clearance")
local Colors = require("@lt/Colors")
local Arms = require("@lt/Game/View/Arms")
local Components = require("@lt/Widget/Components")
local Craft = require("@lt/Game/View/Craft")
local Effects = require("@lt/Game/View/Effects")
local Generate = require("@lt/Item/ShipType/Generate")
local Hull = require("@lt/Game/View/Hull")
local Icons = require("@lt/Icons")
local Movers = require("@lt/Game/View/Movers")
local Im = require("@lt/Game/UI/Im")
local SceneView = require("@lt/SceneView")
local Ships = require("@lt/Core/Data/Ships")
local Theme = require("@lt/Game/UI/Theme")
local ShipPage = require("@lt/Tool/ShipPage")

-- How big a hull is drawn, whatever it is.
local RADIUS = 1000

local SIZES = Hull.SIZES
local STYLES = Hull.STYLES

local PAINTS = { "bare", "civil", "vessari", "talmar", "kethri", "vail", "unbound" }

-- What a hull is shown as when it is shown as a ship: how big such a
-- ship is, what stands on its hardpoints and how many engines it has.
-- (The game's own sizes for the four classes of warship.)
type Class = { name: string, metres: number, turret: string, turrets: number, launcher: string, launchers: number, engines: number }
local CLASSES: { Class } = {
  { name = "frigate", metres = 42, turret = "autocannon.small", turrets = 2, launcher = "launcher.light", launchers = 1, engines = 2 },
  { name = "destroyer", metres = 75, turret = "autocannon.small", turrets = 5, launcher = "launcher.light", launchers = 1, engines = 2 },
  { name = "cruiser", metres = 150, turret = "artillery.medium", turrets = 4, launcher = "launcher.heavy", launchers = 1, engines = 3 },
  { name = "battleship", metres = 400, turret = "laser.beam.large", turrets = 6, launcher = "launcher.cruise", launchers = 2, engines = 4 },
  -- (the owner's ladder of 2026-11-12: its sizes and its hardpoints. A
  -- dreadnought's twenty are ten of a battleship's guns and ten of a
  -- cruiser's, shown here as ten large turrets and ten heavy launchers;
  -- a carrier, a supercarrier and a capital industrial have none.)
  { name = "attackbattlecruiser", metres = 200, turret = "laser.beam.large", turrets = 4, launcher = "launcher.cruise", launchers = 0, engines = 3 },
  { name = "battlecruiser", metres = 300, turret = "artillery.medium", turrets = 6, launcher = "launcher.heavy", launchers = 2, engines = 4 },
  { name = "capitalindustrial", metres = 700, turret = "laser.beam.large", turrets = 0, launcher = "launcher.cruise", launchers = 0, engines = 6 },
  { name = "siegedreadnought", metres = 950, turret = "laser.beam.xl", turrets = 4, launcher = "launcher.siege", launchers = 0, engines = 6 },
  { name = "carrier", metres = 1000, turret = "laser.beam.large", turrets = 0, launcher = "launcher.cruise", launchers = 0, engines = 6 },
  { name = "dreadnought", metres = 1300, turret = "laser.beam.large", turrets = 10, launcher = "launcher.heavy", launchers = 10, engines = 6 },
  { name = "supercarrier", metres = 1300, turret = "laser.beam.large", turrets = 0, launcher = "launcher.cruise", launchers = 0, engines = 6 },
  -- (and the classes that work: a hauler's one gun, a mining barge's
  -- three strip miners, and a freighter, which has no hardpoint)
  { name = "industrial", metres = 180, turret = "autocannon.small", turrets = 1, launcher = "launcher.light", launchers = 0, engines = 3 },
  { name = "barge", metres = 160, turret = "miner.strip", turrets = 3, launcher = "launcher.light", launchers = 0, engines = 3 },
  { name = "freighter", metres = 650, turret = "autocannon.small", turrets = 0, launcher = "launcher.light", launchers = 0, engines = 4 },
}

local KEPT = "cache/hulls-kept.txt"

-- The small craft the browser shows (G): the generator's kinds, and a
-- sentry drone (Hull.Sentry), with its turrets and antennas.
local CRAFTS = table.clone(Craft.ROLES)
table.insert(CRAFTS, "sentry")
-- (and a variable frame: O changes it from a fighter to a mech and back)
table.insert(CRAFTS, "frame")

-- A hull is broad if it is at least this much as wide as it is long.
local BROAD = 1 / 3

local function stepsOf(size: number): number
  return (Hull.GrownSize(size))
end

local function decksOf(size: number): boolean
  local _, decks = Hull.GrownSize(size)
  return decks
end

return AppShell.Create(function(): Widget
  local camera = Camera_Create()
  camera:Push()
  local view = SceneView.Rendered(camera)
  local system = Object_System(vector.create(8.012, 8.012, 8.012), 31)

  local lamp: Object? = nil
  local interior = system:GetInteriorObjects()
  while interior:HasMore() do
    if interior:Get():IsStar() then
      lamp = interior:Get()
    end
    interior:Advance()
  end

  local seed, size, paint, style = 1, 2, 1, 1
  local asym = false        -- its two sides are not each other's twin (Hull.ASYM: any style can be had so)
  -- The name of the style shown (or of another), with that.
  local function named(how: number?): string
    return STYLES[how or style].name .. (if asym then Hull.ASYM else "")
  end
  local class = 0           -- which of CLASSES it is shown as; 0, as a bare hull
  local craft = 0           -- which of CRAFTS is shown in place of a hull; 0, none
  local fitted = ""         -- how that went: what is on it, or why it is not
  local dim = true          -- what is shown is bare metal, and is lit as that is
  local extras: { Object } = {}   -- what stands on it
  -- Its moving parts, and what the ship is doing for them (2026-11-20).
  local pieces: { Movers.Piece } = {}
  local placed: Movers.Place = { at = vector.create(0, 0, 0), right = vector.create(1, 0, 0), up = vector.create(0, 1, 0),
    look = vector.create(0, 0, 1), unit = 1 }
  local doing = { warp = false, scan = false, ewar = false, mode = false }
  -- (a moving part the camera looks at, in place of the hull's middle: Hulls.Focus)
  local focus: vector? = nil
  local clock = 0
  local fx: Effects.Fx? = nil     -- its engines' fire
  local shown: Object? = nil
  local key = ""            -- what is shown: its seed, size and paint
  local took = 0            -- how long it took to make, in milliseconds
  -- (seen from off the bow, a little above, until it is turned)
  local TURN, TILT, ZOOM = 0.66, 0.31, 1.9
  local turn, tilt = TURN, TILT
  local zoom, zoomTo = ZOOM, ZOOM
  local turning = true
  local plain = false       -- nothing written over the picture (a script's sheet)
  local broad = false       -- only broad hulls are stepped to
  local note = ""           -- what was last kept
  -- (what the files of the hull found by name were like when last read, and when they were last looked at)
  local filesWere = ""
  local filesLooked = 0
  -- Placing parts by hand on the hull found by name (T): nil while not.
  type Edit = { type: string, base: Hull.Built, parts: { Hull.Placed }, chosen: number?, tool: number, version: number,
    solid: Clearance.Solid, pick: Clearance.Picker, dirty: boolean, dragging: boolean, clear: { boolean }, why: { string },
    -- (each placed part's moving parts as drawn, its twin's after its own: moved with the mouse as it is dragged)
    drawn: { [number]: { Hull.Mover } },
    -- (Done pressed once with changes not saved: pressed again, they go)
    discard: boolean,
    -- (every point of the hull, for how big a ring round it is to be; and the mode its vanes open for)
    points: { vector }, mode: string?,
    -- (its faces, for the flat an engine is put on)
    surface: Clearance.Surface }
  local edit: Edit? = nil
  -- (the hull found by name shown as the game builds it, whatever it is: Hulls.Game)
  local gameView = false
  -- (and in its own look, its navy's livery or its people's, until a paint is picked with P)
  local ownLook = false
  local startEditing: (name: string) -> ()
  -- Which kinds of surface detail are on (Hull.DETAILS), and as words.
  local detail: { [string]: boolean } = {}
  -- And each kind's own seed (0: the hull's own), and the kind the
  -- comma and period keys throw again: the one last switched.
  local detailSeeds: { [string]: number } = {}
  local chosen = Hull.DETAILS[1]
  -- (and whether every fin is mirrored or on the centre line: "symmetric")
  local symmetric = false
  local function detailWords(): string
    local words: { string } = {}
    for _, kind in Hull.DETAILS do
      if detail[kind] then
        local own = detailSeeds[kind] or 0
        table.insert(words, if own ~= 0 then `{kind}:{own}` else kind)
      end
    end
    if symmetric and #words > 0 then
      table.insert(words, "symmetric")
    end
    return table.concat(words, " ")
  end
  -- Set the detail from words ("antennas:17 pipes lights:3").
  local function setDetail(words: { string })
    table.clear(detail)
    table.clear(detailSeeds)
    symmetric = table.find(words, "symmetric") ~= nil
    for _, word in words do
      local named, own = string.match(word, "^(%a+):(%d+)$")
      local kind: string = named or word
      if table.find(Hull.DETAILS, kind) then
        detail[kind] = true
        detailSeeds[kind] = tonumber(own or "0") or 0
      end
    end
  end
  -- (the mode a class of ship runs, for its mode parts)
  local MODES: { [string]: string } = { dreadnought = "siege", siegedreadnought = "siege", carrier = "triage",
    capitalindustrial = "core", supercarrier = "jump" }
  local function detailOf(): Hull.Detail?
    local made = Hull.DetailOf(string.split(detailWords(), " "))
    if made then
      -- (here every detail's moving parts move)
      made.moving = true
      local as: Class? = CLASSES[class]
      made.mode = if as then MODES[as.name] else nil
    end
    return made
  end
  local query = ""          -- what is in the search box
  local handed = false      -- a script has given the window to a person
  local found = 0           -- which of the hulls it fits was gone to last
  local lastSearch = ""     -- and for which words
  local listed: Hull.SeedLine? = nil   -- the hull of the list gone to by name, while it is what is shown
  local models: { [string]: Renderable | Model } = {}
  local growns: { [string]: Hull.Built } = {}

  local ships: { [string]: Hull.Built } = {}

  -- The hull as a ship of a class, or nothing and why. (In the paint it
  -- is shown in: bare, it is still the generator's own mesh and metal,
  -- with its engines let into it and seats for its guns where it needs
  -- them.)
  local function ship(as: Class): (Hull.Built?, string)
    local name = `{seed}:{size}:{paint}:{style}:{asym}:{as.name}:{detailWords()}`
    local had = ships[name]
    if had then
      return had, ""
    end
    local fit: { string } = {}
    for _ = 1, as.turrets do
      table.insert(fit, as.turret)
    end
    for _ = 1, as.launchers do
      table.insert(fit, as.launcher)
    end
    local built, why = Hull.GrownShip(seed, stepsOf(size), decksOf(size), PAINTS[paint],
      as.metres, fit, as.turrets, as.launchers, as.engines, named(), detailOf())
    if built then
      ships[name] = built
    end
    return built, why
  end

  local function make(): Renderable | Model
    local wanted = detailOf()
    if wanted then
      return Hull.Grown(seed, stepsOf(size), decksOf(size), PAINTS[paint], named(), wanted).model
    end
    if PAINTS[paint] == "bare" then
      -- (the generator's own model, where the style is its own)
      return if style == 1 and not asym then Generate.Main(SIZES[size], seed) else Hull.GrownBare(seed, stepsOf(size), decksOf(size), named())
    end
    return Hull.Grown(seed, stepsOf(size), decksOf(size), PAINTS[paint], named()).model
  end

  local function show()
    local now = `{seed}:{size}:{paint}:{style}:{asym}:{class}:{detailWords()}:{craft}:{if edit then edit.version else -1}`
    if now == key then
      return
    end
    key = now
    local old = shown
    for _, object in extras do
      Object_Delete(object)
    end
    table.clear(extras)
    local burning = fx
    if burning then
      Effects.Clear(burning, false)
      fx = nil
    end
    local started = os.clock()
    local role: string? = CRAFTS[craft]
    local as: Class? = if role then nil else CLASSES[class]
    local built: Hull.Built? = nil
    local small: Hull.Built? = if role == "sentry" then Hull.Sentry(seed) elseif role == "frame" then Hull.Frame(seed)
      elseif role then Hull.Craft(seed, role, PAINTS[paint]) else nil
    fitted = if role then `a small craft: {role}, {if small then #small.engines else 0} engines` else ""
    if as then
      local why: string
      built, why = ship(as)
      fitted = if built then `as a {as.name} of {as.metres} m: {as.turrets} turrets, {as.launchers} launchers, {#built.engines} engines`
        else `as a {as.name}: no room ({why})`
    end
    -- (a hull found by name that is drawn from a file is shown as the game draws it)
    local was = listed
    -- (or placed parts of its own: the game draws it with those; or asked to be shown as the game builds it: Hulls.Game)
    local remodel = if was and role == nil then Hull.Remodelled(was.name)
      or (if Hull.PartsOf(was.name) then `{Hull.SHIPS}{was.name}.json` else nil) or (if gameView then "the game's build" else nil) else nil
    if was and remodel then
      -- (in the paint the browser is showing, and a pirate's copy in theirs)
      Hull.lookAs = if ownLook then nil else PAINTS[paint]
      built = Hull.Build(was.name, not ownLook and PAINTS[paint] == "unbound")
      Hull.lookAs = nil
      fitted = if built then `from {remodel}: {#built.turrets} turrets, {#built.launchers} launchers, {#built.engines} engines`
        else `{remodel} could not be built`
    end
    dim = PAINTS[paint] == "bare" and role == nil
    local plain = `{seed}:{size}:{paint}:{style}:{asym}:{detailWords()}`
    local model: Renderable | Model
    local movers: { Hull.Mover }? = nil
    if small then
      model, movers = small.model, small.movers
    elseif built then
      model, movers = built.model, built.movers
    else
      local wanted = detailOf()
      local had = growns[plain]
      if wanted and had == nil then
        had = Hull.Grown(seed, stepsOf(size), decksOf(size), PAINTS[paint], named(), wanted)
        growns[plain] = had
      end
      if had then
        model, movers = had.model, had.movers
      else
        model = models[plain] or make()
        models[plain] = model
      end
    end
    -- (being placed on: the hull as the game builds it, without its dishes
    -- and antennas, and those placed so far)
    local placing = edit
    if placing then
      built = placing.base
      -- (its engines placed by hand, where it has any, in place of its own)
      local engines = Hull.PlacedEngines(placing.parts, placing.base.radius)
      if #engines > 0 then
        local shown = table.clone(placing.base)
        shown.engines = engines
        built = shown
      end
      model = placing.base.model
      local all: { Hull.Mover } = {}
      local generated: { Hull.Mover } = placing.base.movers or {}
      for _, m in generated do
        table.insert(all, m)
      end
      local made = Hull.PlacedMovers(placing.base, placing.parts, placing.mode)
      -- (each placed part clear of the hull, or not: all it is made of, its twin's too)
      table.clear(placing.clear)
      table.clear(placing.why)
      table.clear(placing.drawn)
      -- (which part each of 'all' is, of those placed)
      local partOf: { [number]: number } = {}
      for index in placing.parts do
        placing.clear[index], placing.why[index] = true, ""
      end
      for _, m in made do
        local index = m.owner or 0
        table.insert(all, m)
        partOf[#all] = index
        placing.drawn[index] = placing.drawn[index] or {}
        table.insert(placing.drawn[index], m)
        local report = Clearance.Part(placing.solid, m)
        if not Clearance.Clear(report) and placing.clear[index] then
          placing.clear[index] = false
          placing.why[index] = string.format("%.0f%% in the hull, %.0f%% of its foot off it", 100 * report.inside / math.max(report.asked, 1),
            100 * report.hanging / math.max(report.under, 1))
        end
      end
      -- (and clear of every other moving part, as they all move, its twin among them)
      for _, pair in Clearance.Clashes(all, placing.solid.size * 0.004) do
        for side = 1, 2 do
          local index = partOf[pair[side]]
          if index and placing.clear[index] then
            local other = pair[3 - side]
            local with = partOf[other]
            placing.clear[index] = false
            placing.why[index] = if with == index then "meets its twin"
              elseif with then `meets part {with}` else `meets the hull's {all[other].kind}`
          end
        end
      end
      movers = all
    end
    took = math.floor((os.clock() - started) * 1000)
    local bound = Renderable_GetBound(model)
    local across = bound.upper - bound.lower
    -- (as big as fits, seen from off the bow: a picture is wider than
    -- it is high, and a hull as broad as it is long is longest corner
    -- to corner)
    local box = vector.create(across.x, 1.7 * across.y, across.z)
    local scale = RADIUS / math.max(math.max(box.x, box.y, box.z) / 2, 0.4 * vector.magnitude(box))
    -- (its middle in the middle, wherever its own origin is)
    local shift = (bound.lower + bound.upper) * (-0.5 * scale)
    -- (a variable frame's model is only its core: it is as big as it says)
    if role == "frame" and small then
      scale, shift = RADIUS / small.radius, vector.create(0, 0, 0)
    end
    local object = Object_Scenery({})
    Object_SetRenderable(object, model)
    object:SetScale(vector.create(scale, scale, scale))
    object:SetPos(shift)
    system:AddInterior(object)
    -- (the camera draws the system of what it follows)
    camera:SetTarget(object)
    if old then
      Object_Delete(old)
    end
    shown = object
    -- (its moving parts, each a thing of its own on it)
    pieces = Movers.Make(movers, function(made: Model): Object
      local thing = Object_Scenery({})
      Object_SetRenderable(thing, made)
      system:AddInterior(thing)
      table.insert(extras, thing)
      return thing
    end)
    placed = { at = shift, right = vector.create(1, 0, 0), up = vector.create(0, 1, 0), look = vector.create(0, 0, 1), unit = scale }
    -- (a sentry drone's turrets, at its size)
    local carrier: Hull.Built? = if built and as then built elseif small and #small.turrets > 0 then small else nil
    local long = if as then as.metres elseif role == "sentry" then 12 else 1
    if carrier then
      -- what it carries, on both mounts of each hardpoint, slewed a
      -- little to show that it turns
      -- (a ship: the browser's size for its class; a sentry, how big its model is drawn, by its own radius)
      local metres = if as then RADIUS / long else scale * carrier.radius / long
      local at = 0
      for _, points in { carrier.turrets, carrier.launchers } do
        for index, point in points do
          at += 1
          -- (nothing on a hardpoint whose weapon is built in: a variable frame's)
          local carried = carrier.fit[at]
          local piece = if carried then Arms.Build(carried) else nil
          for _, mount in point do
            if piece then
              local rest = mount.fore or vector.create(0, 0, 1)
              local side = vector.cross(mount.up, rest)
              local aim = vector.normalize(rest + side * (if index % 2 == 0 then -0.7 else 0.7) + mount.up * 0.35)
              local base: Object? = nil
              if piece.base then
                local made = Object_Scenery({})
                Object_SetRenderable(made, piece.base)
                system:AddInterior(made)
                table.insert(extras, made)
                base = made
              end
              local gun = Object_Scenery({})
              Object_SetRenderable(gun, piece.gun)
              system:AddInterior(gun)
              table.insert(extras, gun)
              Arms.Place(piece, base, gun, mount.at * scale + shift, mount.up, rest, aim, metres)
            end
          end
        end
      end
    end
    if built and as then
      -- (and its engines burning, as a ship's in space: a nozzle in each
      -- opening and the fire out of it, its people's colour by its paint)
      local effects = Effects.New(system)
      local color = Effects.FireOf(PAINTS[paint])
      for index, engine in built.engines do
        local at = engine.at * scale + shift
        local outline = engine.outline
        Effects.Thrust(effects, index, at, vector.create(0, 0, -1), engine.radius * scale, 0.75, color, 0, nil,
          if outline then { outline = outline, look = vector.create(0, 0, 1), up = vector.create(0, 1, 0), unit = scale,
            eye = at + vector.create(0, 0.5, -1) * (engine.radius * scale * 20) } else nil)
      end
      Effects.Update(effects, 0, {})
      fx = effects
    end
    if small then
      -- (a small craft's engines burning)
      local effects = Effects.New(system)
      local color = Effects.FireOf(PAINTS[paint])
      for index, engine in small.engines do
        Effects.Thrust(effects, index, engine.at * scale + shift, vector.create(0, 0, -1), engine.radius * scale, 0.75, color, 0)
      end
      Effects.Update(effects, 0, {})
      fx = effects
    end
  end
  show()

  -- How wide a seed's hull is for its length, at the size shown.
  local function beam(of: number, big: number, how: number?): number
    local across = Hull.GrownShape(of, stepsOf(big), decksOf(big), named(how))
    return across.x / across.z
  end

  -- The seed 'by' on from this one (or back): with only broad hulls
  -- wanted, the next that is one (it gives up after a thousand).
  local function step(by: number)
    local to = math.max(0, seed + by)
    if broad then
      local way = if by < 0 then -1 else 1
      local tried = 0
      while beam(to, size) < BROAD and tried < 1000 and to + way >= 0 do
        to += way
        tried += 1
      end
      if beam(to, size) < BROAD then
        return
      end
    end
    seed = to
  end

  local function keep()
    local had = ""
    local ok, text = pcall(File_Read, KEPT)
    if ok and type(text) == "string" then
      had = text
    end
    local as: Class? = CLASSES[class]
    local words = detailWords()
    local line = `seed {seed}  size {size}  ({stepsOf(size)} plates{if decksOf(size) then ", decks" else ""})  style {named()}  paint {PAINTS[paint]}`
      .. (if words ~= "" then `  detail {words}` else "")
    if as then
      line ..= `  {fitted}`
    end
    -- (a hull found by name: what is shown written to its file as its seed, Hull.SaveShip)
    local was = listed
    if was and gameView then
      note = `{was.name} is not drawn from a seed: its file says what it is drawn from ({Hull.SHIPS}{was.name}.json)`
      return
    elseif was then
      -- (as it is shown: in its own people's paint, "painted"; in another's, that paint by name; bare, neither)
      local hull = Ships.byId[was.name]
      local own = if hull then hull.lineage else "civil"
      local detail: { string } = {}
      for word in string.gmatch(words, "%S+") do
        table.insert(detail, word)
      end
      local Json = require("@lt/Tool/Mesh/Json")
      local path, why = Hull.SaveShip(was.name, { from = "seed", seed = seed, size = size,
        style = if style ~= 1 or asym then named() else false,
        painted = if PAINTS[paint] ~= "bare" and PAINTS[paint] == own then true else false,
        paint = if PAINTS[paint] ~= "bare" and PAINTS[paint] ~= own then PAINTS[paint] else false,
        detail = if #detail > 0 then Json.Array(detail) else false })
      if path then
        Hull.Reload(was.name)
        local fresh = Hull.SEEDED
        for _, seededLine in fresh do
          if seededLine.name == was.name then
            listed = seededLine
          end
        end
        key = ""
        note = `kept {was.name}: seed {seed}, size {size}, {named()}{if words ~= "" then ", " .. words else ""}  (in {path})`
      else
        note = `could not keep {was.name}: {tostring(why)}`
      end
      return
    end
    File_Write(KEPT, had .. line .. "\n")
    note = `kept: {line}  (in {KEPT})`
  end

  -- Go to what the search box says: a seed, or the next hull of the
  -- list whose name the words are part of, built as its line has it.
  local function search(words: string)
    gameView, ownLook = false, false
    local text = string.lower(string.match(words, "^%s*(.-)%s*$") or "")
    if text == "" then
      return
    end
    local number = tonumber(text)
    if number then
      seed = math.max(0, math.floor(number))
      listed = nil
      note = `seed {seed}`
      return
    end
    local fits: { Hull.SeedLine } = {}
    for _, line in Hull.SEEDED do
      if string.find(string.lower(line.name), text, 1, true) then
        table.insert(fits, line)
      end
    end
    -- (and every other hull of the game with a design, that is no line of
    -- the list: a navy hull, a designed one; shown as the game builds it)
    local gameOnly: { [Hull.SeedLine]: boolean } = {}
    local seeded: { [string]: boolean } = {}
    for _, line in Hull.SEEDED do
      seeded[line.name] = true
    end
    for _, ship in Ships.list do
      if not seeded[ship.id] and string.find(string.lower(ship.id), text, 1, true) and Hull.Has(ship.id) then
        local line: Hull.SeedLine = { name = ship.id, seed = seed, size = size, style = nil, painted = false, coat = nil, detail = {} }
        gameOnly[line] = true
        table.insert(fits, line)
      end
    end
    -- (a whole name is that hull alone)
    for _, line in fits do
      if string.lower(line.name) == text then
        fits = { line }
        break
      end
    end
    if #fits == 0 then
      note = `no hull of the game is called anything like '{text}'`
      return
    end
    if text ~= lastSearch then
      found, lastSearch = 0, text
    end
    found = found % #fits + 1
    local line = fits[found]
    if gameOnly[line] then
      local hull = Ships.byId[line.name]
      listed = line
      gameView, ownLook = true, true
      class = 0
      for index, known in CLASSES do
        if hull and known.name == hull.class then
          class = index
        end
      end
      key = ""
      note = `{line.name} ({found} of {#fits} that fit '{text}'): as the game builds it (not drawn from a seed)`
      return
    end
    seed, size = line.seed, math.clamp(line.size, 1, #SIZES)
    -- (its style, and whether its sides are unalike)
    local wanted = line.style or STYLES[1].name
    local lop = #wanted > #Hull.ASYM and string.sub(wanted, -#Hull.ASYM) == Hull.ASYM
    local base = if lop then string.sub(wanted, 1, #wanted - #Hull.ASYM) else wanted
    style, asym = 1, lop
    for index, known in STYLES do
      if known.name == base then
        style = index
      end
    end
    -- (as a ship of its class; painted as its people's, if its line says painted)
    local hull = Ships.byId[line.name]
    class = 0
    for index, known in CLASSES do
      if hull and known.name == hull.class then
        class = index
      end
    end
    paint = 1
    if line.coat then
      paint = table.find(PAINTS, line.coat) or 1
    elseif line.painted then
      paint = table.find(PAINTS, if hull then hull.lineage else "civil") or table.find(PAINTS, "civil") or 1
    end
    setDetail(line.detail)
    listed = line
    note = `{line.name} ({found} of {#fits} that fit '{text}'): seed {line.seed}, size {line.size}{if line.style then ", " .. line.style else ""}`
      .. (if line.painted then ", painted" else "") .. (if line.coat then `, paint:{line.coat}` else "") .. (if #line.detail > 0 then ", " .. table.concat(line.detail, " ") else "")
  end

  _G.Hulls = {
    -- A script that opened the browser on something for a person to work
    -- on hands it over: the pointer is drawn again (Host.scripted is
    -- fixed when the app loads).
    HandOver = function()
      handed = true
    end,
    -- Place parts on a hull of the game by name (T), as a person does with
    -- the mouse; 'what' then: "bake", "save", "open", "done", or "tool N"
    -- for the kind of part a click puts down. The parts as words: each
    -- kind, and whether it is clear.
    Edit = function(name: string?): boolean
      if name then
        startEditing(name)
      end
      return edit ~= nil
    end,
    EditDo = function(what: string)
      local e = edit
      if e == nil then
        return
      end
      if what == "bake" then
        e.parts, e.chosen = Hull.BakeParts(e.type), nil
        e.version += 1
        e.dirty = true
      elseif what == "save" then
        Hull.SaveParts(e.type, e.parts)
        e.dirty = false
      elseif what == "open" then
        Hull.Forget(e.type)
        e.parts, e.dirty = {}, false
        local had: { Hull.Placed } = Hull.PartsOf(e.type) or {}
        for _, part in had do
          table.insert(e.parts, part)
        end
        e.version += 1
      elseif what == "done" then
        Hull.Forget(e.type)
        edit = nil
      else
        local n = tonumber(string.match(what, "^tool (%d+)$") or "")
        if n then
          e.tool = n
        end
      end
    end,
    -- What a click at (x, y) in the window's pixels is on: where on the
    -- hull, in its units (nothing, if it is on none).
    Pick = function(x: number, y: number): string
      local e = edit
      if e == nil then
        return "not placing"
      end
      local ray = Camera_GetRay(camera, vector.create(x, y, 0))
      local from = Ray_GetPoint(ray, 0)
      local way = vector.normalize(Ray_GetPoint(ray, 1) - from)
      local t, p, n = e.pick((from - placed.at) / placed.unit, way)
      return string.format("from (%.1f %.1f %.1f) way (%.2f %.2f %.2f) placed (%.1f %.1f %.1f) unit %.2f: %s", from.x, from.y, from.z,
        way.x, way.y, way.z, placed.at.x, placed.at.y, placed.at.z, placed.unit,
        if t then string.format("hit (%.3f %.3f %.3f) looking (%.2f %.2f %.2f)", p.x, p.y, p.z, n.x, n.y, n.z) else "missed")
    end,
    -- Show any hull of the game as the game builds it (a navy hull too,
    -- which is no line of the seeds), as a ship of its class. False if it
    -- has no design. (For pictures of the game's own hulls.)
    Game = function(name: string): boolean
      if not Hull.Has(name) then
        return false
      end
      local hull = Ships.byId[name]
      listed = { name = name, seed = seed, size = size, style = nil, painted = false, coat = nil, detail = {} }
      gameView, ownLook = true, true
      class = 0
      for index, known in CLASSES do
        if hull and known.name == hull.class then
          class = index
        end
      end
      key = ""
      show()
      return true
    end,
    Placing = function(): string
      local e = edit
      if e == nil then
        return "not placing"
      end
      local words: { string } = {}
      for index, part in e.parts do
        table.insert(words, `{index}:{part.design or part.kind}{if part.mirror then "+twin" else ""}:{if e.clear[index] == false then "RED" else "ok"}`
          .. string.format(":at(%.3f %.3f %.3f) s%.4f h%.4f", part.at[1], part.at[2], part.at[3], part.size, part.height))
      end
      return `{#e.parts} parts{if e.dirty then " (not saved)" else ""}: ` .. table.concat(words, " ")
    end,
    -- Show a hull, still, from the bow quarter: its seed, its size (1 to
    -- 8), its paint's name, the name of a class to show it as a ship of
    -- (or nil), its style's name (the generator's own, if not said), and
    -- the kinds of surface detail it has, as words ("antennas lights").
    -- False if there is no such size, paint, class or style.
    Show = function(toSeed: number, toSize: number?, toPaint: string?, toClass: string?, toStyle: string?, toDetail: string?): boolean
      local at = table.find(PAINTS, toPaint or PAINTS[paint])
      local big = toSize or size
      local as = 0
      for index, known in CLASSES do
        if known.name == toClass then
          as = index
        end
      end
      -- (a style's name with Hull.ASYM after it is that style with its sides unalike)
      local lop = toStyle ~= nil and #toStyle > #Hull.ASYM and string.sub(toStyle, -#Hull.ASYM) == Hull.ASYM
      local base = if lop and toStyle then string.sub(toStyle, 1, #toStyle - #Hull.ASYM) else toStyle
      local how = if toStyle == nil then 1 else 0
      for index, known in STYLES do
        if known.name == base then
          how = index
        end
      end
      if at == nil or SIZES[big] == nil or toSeed < 0 or (toClass ~= nil and as == 0) or how == 0 then
        return false
      end
      seed, size, paint, class, style, asym = math.floor(toSeed), big, at, as, how, lop
      local said: { string } = {}
      for word in string.gmatch(toDetail or "", "[%a%d:]+") do
        table.insert(said, word)
      end
      setDetail(said)
      listed = nil
      turning, plain = false, true
      turn, tilt, zoom, zoomTo = TURN, TILT, ZOOM, ZOOM
      show()
      return true
    end,
    -- Show a small craft (Game/View/Craft), still, from the bow quarter:
    -- its seed, its kind ("light", "medium", "heavy", "fighter",
    -- "bomber", "sentry") and its paint's name (the Talmar's if not said). False
    -- if there is no such kind or paint.
    Craft = function(toSeed: number, role: string, toPaint: string?): boolean
      local which = table.find(CRAFTS, role)
      local at = table.find(PAINTS, toPaint or "talmar")
      if which == nil or at == nil or toSeed < 0 then
        return false
      end
      seed, craft, paint, class = math.floor(toSeed), which, at, 0
      setDetail({})
      listed = nil
      turning, plain = false, true
      turn, tilt, zoom, zoomTo = TURN, TILT, ZOOM, ZOOM
      show()
      return true
    end,
    -- Go to what the search box would: a seed, or a hull of the list by
    -- name. What it says of it.
    Find = function(words: string): string
      search(words)
      show()
      return note
    end,
    -- The kinds of surface detail on what is shown, as words (none: "").
    Detail = function(words: string)
      local said: { string } = {}
      for word in string.gmatch(words, "[%a%d:]+") do
        table.insert(said, word)
      end
      setDetail(said)
      show()
    end,
    -- Show it in another paint (one of the browser's: bare, civil, a
    -- people's). False if there is no such paint.
    Paint = function(name: string): boolean
      local at = table.find(PAINTS, name)
      if at == nil then
        return false
      end
      paint = at
      show()
      return true
    end,
    -- Look at the 'which'th moving part of a kind (its head, for a dish)
    -- from so many of the hull's radii off ('off'), round and above as
    -- Look has it; nil kind looks at the hull's middle again. False if
    -- there is no such part.
    Focus = function(kind: string?, which: number?, round: number?, above: number?, off: number?): boolean
      if kind == nil then
        focus = nil
        return true
      end
      local seen = 0
      for _, piece in pieces do
        local m = piece.mover
        if m.kind == kind then
          seen += 1
          if seen == (which or 1) then
            focus = (m.at + m.up * (m.headAt or 0)) * placed.unit
            turn, tilt = (round or 0.1) * 2 * math.pi, math.clamp((above or 0.1) * 2 * math.pi, -1.5, 1.5)
            zoom = off or 0.3
            zoomTo = zoom
            turning = false
            return true
          end
        end
      end
      return false
    end,
    -- Where the 'which'th moving part of a kind stands, in the hull model's
    -- own units, and how big its model is across (for checking).
    Part = function(kind: string, which: number?): string
      local seen = 0
      for _, piece in pieces do
        local m = piece.mover
        if m.kind == kind then
          seen += 1
          if seen == (which or 1) then
            local bound = Renderable_GetBound(m.model)
            local across = bound.upper - bound.lower
            return string.format("at %.3f %.3f %.3f  across %.3f %.3f %.3f", m.at.x, m.at.y, m.at.z, across.x, across.y, across.z)
          end
        end
      end
      return "none"
    end,
    -- The moving parts on what is shown, by kind, as words ("antenna 6, dish 2").
    Pieces = function(): string
      local counts: { [string]: number } = {}
      local order: { string } = {}
      for _, piece in pieces do
        local kind = piece.mover.kind .. (if piece.mover.design then "/" .. (piece.mover.design :: string) else "")
        if counts[kind] == nil then
          table.insert(order, kind)
        end
        counts[kind] = (counts[kind] or 0) + 1
      end
      local words: { string } = {}
      for _, kind in order do
        table.insert(words, `{kind} {counts[kind]}`)
      end
      return table.concat(words, ", ")
    end,
    -- What the ship is doing, for its moving parts: in warp, scanning,
    -- electronic warfare aimed at the camera, its mode running.
    Doing = function(warp: boolean?, scan: boolean?, ewar: boolean?, mode: boolean?)
      doing.warp, doing.scan, doing.ewar, doing.mode = warp == true, scan == true, ewar == true, mode == true
    end,
    -- Hold it still, from the bow quarter, with nothing written over it.
    Still = function()
      turning, plain = false, true
      turn, tilt, zoom, zoomTo = TURN, TILT, ZOOM, ZOOM
    end,
    -- What is shown: its seed, its size, its paint, how many plates
    -- the generator grew for it, how wide it is for its length, and
    -- its style.
    Now = function(): (number, number, string, number, number, string)
      return seed, size, PAINTS[paint], stepsOf(size), beam(seed, size), named()
    end,
    -- Look at it from somewhere else: how far round from the bow (in
    -- turns of a circle: 0.5 is from astern), how far above (the same,
    -- 0.25 being from straight over it) and from how many of its
    -- lengths off. It stays still.
    Look = function(round: number, above: number?, off: number?)
      turn, tilt = round * 2 * math.pi, math.clamp((above or 0.05) * 2 * math.pi, -1.5, 1.5)
      zoom = off or ZOOM
      zoomTo = zoom
      turning = false
    end,
    -- How the hull shown does as a ship: the class it is shown as (""
    -- for none), whether it has the room for that class's hardpoints,
    -- and how many engines it was given.
    Fitted = function(): (string, boolean, number)
      local as: Class? = CLASSES[class]
      if as == nil then
        return "", false, 0
      end
      local built = ship(as)
      return as.name, built ~= nil, if built then #built.engines else 0
    end,
    -- The first 'count' seeds from 'from' on whose hulls are broad at a
    -- size and in a style (the generator's own, if not named), with
    -- commas between (of the next 'count' times forty).
    Broad = function(from: number, count: number, big: number, inStyle: string?): string
      local found: { string } = {}
      local at = math.max(0, math.floor(from))
      local last = at + 40 * count
      local how = 1
      for index, known in STYLES do
        if known.name == inStyle then
          how = index
        end
      end
      while #found < count and at < last and SIZES[big] ~= nil do
        if beam(at, big, how) >= BROAD then
          table.insert(found, tostring(at))
        end
        at += 1
      end
      return table.concat(found, ",")
    end,
  }

  -- Placing dishes and antennas by hand (T): the kinds of part put down,
  -- in the order Tab goes through them.
  local TOOLS: { { kind: string, design: string? } } = {
    { kind = "dish" }, { kind = "radar" }, { kind = "lattice" }, { kind = "antenna", design = "rod" },
    { kind = "antenna", design = "mast" }, { kind = "antenna", design = "multi" }, { kind = "antenna", design = "segmented" },
    { kind = "antenna", design = "whip" }, { kind = "ring" }, { kind = "drum" }, { kind = "spar" }, { kind = "vane" },
    { kind = "engine" }, { kind = "collar" },
  }
  local function toolName(tool: { kind: string, design: string? }): string
    return if tool.design then `antenna ({tool.design})` elseif tool.kind == "vane" then "vane fan" else tool.kind
  end
  local function copyParts(parts: { Hull.Placed }?): { Hull.Placed }
    local out: { Hull.Placed } = {}
    local from: { Hull.Placed } = parts or {}
    for _, part in from do
      local one = table.clone(part)
      one.at, one.up, one.fore = table.clone(part.at), table.clone(part.up), table.clone(part.fore)
      table.insert(out, one)
    end
    return out
  end
  -- A hull's parts to place from: those its file has; or, with no file,
  -- those the generator gives it (Hull.BakeParts, its engines left to the
  -- generator), so that what is saved keeps what was there.
  local function partsToPlace(name: string): { Hull.Placed }
    local had = Hull.PartsOf(name)
    if had then
      return copyParts(had)
    end
    local baked: { Hull.Placed } = {}
    for _, part in Hull.BakeParts(name) do
      if part.kind ~= "engine" then
        table.insert(baked, part)
      end
    end
    return baked
  end
  -- Begin placing on a hull: as the game builds it, less its moving
  -- parts, with those its file has or, with none, the generator's.
  startEditing = function(name: string)
    Hull.Forget(name)
    Hull.editing = true
    Hull.lookAs = if ownLook then nil else PAINTS[paint]
    local base = Hull.Build(name)
    Hull.editing, Hull.lookAs = false, nil
    if base == nil then
      note = `{name} has no design to place parts on`
      return
    end
    local points: { vector } = {}
    for _, mesh in base.meshes do
      local vertices = mesh.vertices
      for index = 0, vertices:Size() - 1, 3 do
        table.insert(points, vertices:Get(index).p)
      end
    end
    local ship = Ships.byId[name]
    local surface = Clearance.SurfaceOf(base.meshes)
    edit = { type = name, base = base, parts = partsToPlace(name), chosen = nil, tool = 1, version = 1,
      solid = Clearance.Hull(base.meshes), pick = Clearance.Picker({}, surface.corners), dirty = false, dragging = false, clear = {},
      why = {}, drawn = {}, discard = false, points = points, mode = if ship then Hull.MODES[ship.class] else nil, surface = surface }
    turning = false
    note = `placing on {name}: Tab picks a part, a click puts it down`
  end

  -- A frame of placing: the panel, the marks on the parts, the mouse and
  -- the keys. 'x', 'y' is where the panel goes, in the interface's units.
  local function placing(e: Edit, x: number, y: number)
    local r = e.base.radius
    local function vec(t: { number }): vector
      return vector.create(t[1], t[2], t[3])
    end
    local function arr(p: vector): { number }
      return { p.x, p.y, p.z }
    end
    local function changed()
      e.version += 1
      e.dirty = true
      e.discard = false
    end
    -- (the panel)
    local wide = 360
    Im.Fill(x - 8, y - 8, wide + 16, 150 + 22 * math.min(#e.parts, 14), vector.create(0, 0, 0), 0.55)
    Im.Text(`PLACING ON {string.upper(e.type)}{if e.dirty then "  (not saved)" else ""}`, x, y, 16, Im.ACCENT)
    Im.Text(`Tab: {toolName(TOOLS[e.tool])}`, x, y + 24, 15, Im.TEXT)
    local bw = (wide - 24) / 4
    local open = Im.Button("Open", x, y + 50, bw, 28, true, "hulls:open")
    local save = Im.Button("Save", x + (bw + 8), y + 50, bw, 28, e.dirty, "hulls:save")
    local bake = Im.Button("Bake", x + 2 * (bw + 8), y + 50, bw, 28, true, "hulls:bake")
    local done = Im.Button(if e.discard then "Discard?" else "Done", x + 3 * (bw + 8), y + 50, bw, 28, true, "hulls:done")
    for index, part in e.parts do
      if index > 14 then
        Im.Text(`and {#e.parts - 14} more`, x, y + 88 + 22 * 14, 13, Im.DIM)
        break
      end
      local name = if part.design then `antenna ({part.design})` else part.kind
      local ok = e.clear[index] ~= false
      local line = `{if index == e.chosen then ">" else " "} {index}  {name}{if part.mirror then "  + twin" else ""}  `
        .. (if ok then "clear" else e.why[index] or "")
      Im.Text(line, x, y + 88 + 22 * (index - 1), 14, if ok then vector.create(0.5, 1, 0.6) else vector.create(1, 0.45, 0.4))
    end
    if open then
      Hull.Forget(e.type)
      e.parts, e.chosen, e.dirty = partsToPlace(e.type), nil, false
      e.version += 1
      note = `opened {e.type}'s parts: {#e.parts}`
    elseif save then
      local path, why = Hull.SaveParts(e.type, e.parts)
      e.dirty = path == nil
      note = if path then `saved {#e.parts} parts: {path}` else `could not save: {tostring(why)}`
    elseif bake then
      e.parts, e.chosen = Hull.BakeParts(e.type), nil
      changed()
      note = `the generator's dishes and antennas, to place from: {#e.parts}`
    elseif done and e.dirty and not e.discard then
      -- (not saved: once more, and the changes go)
      e.discard = true
      note = "the changes are not saved: Save them, or Discard? to throw them away"
    elseif done then
      Hull.Forget(e.type)
      edit = nil
      note = if e.dirty then `stopped placing on {e.type}: the changes were thrown away` else `stopped placing on {e.type}`
      return
    end
    -- (a mark on each part's foot: green clear, red not; the one picked bigger)
    local function screen(p: vector): vector?
      local projected = Camera_Project(camera, placed.at + p * placed.unit)
      return if projected.z > 0 then Position_Frame(projected) / Theme.scale else nil
    end
    for index, part in e.parts do
      local feet = { vec(part.at) * r }
      if part.mirror and math.abs(part.at[1]) > 1e-6 then
        table.insert(feet, vec(part.at) * r * vector.create(-1, 1, 1))
      end
      for _, foot in feet do
        local at = screen(foot)
        if at then
          local big = if index == e.chosen then 7 else 4
          Im.Fill(at.x - big, at.y - big, big * 2, big * 2, if e.clear[index] ~= false then vector.create(0.3, 1, 0.4)
            else vector.create(1, 0.3, 0.25), 0.9)
        end
      end
    end
    -- The mouse: on the hull, where on it, and the way its face looks there.
    local cursor = Im.Cursor()
    local overPanel = cursor.x >= x - 8 and cursor.x <= x + wide + 8 and cursor.y >= y - 8
      and cursor.y <= y + 150 + 22 * math.min(#e.parts, 14)
    local function onHull(): (vector?, vector, number)
      local ray = Camera_GetRay(camera, Cursor_Get())
      local from = Ray_GetPoint(ray, 0)
      local way = vector.normalize(Ray_GetPoint(ray, 1) - from)
      local t, p, n, face = e.pick((from - placed.at) / placed.unit, way)
      if t == nil then
        return nil, n, 0
      end
      return p, n, face
    end
    -- An engine's opening across the flat of the hull a face is on.
    local function engineOn(face: number, mirror: boolean?): Hull.Placed?
      local mouth = Clearance.Mouth(e.surface, Clearance.Flat(e.surface, face, nil, 0.004), 0.15)
      if mouth == nil then
        return nil
      end
      local rims: { { number } } = {}
      for _, rim in mouth.outline do
        table.insert(rims, { rim.p.x / r, rim.p.y / r, rim.p.z / r, rim.u, rim.v })
      end
      local look = e.surface.looks[face]
      return { kind = "engine", at = arr(mouth.at / r), up = arr(look), fore = { 0, 1, 0 }, size = mouth.radius / r, height = 0,
        outline = rims, mirror = if mirror == nil then math.abs(mouth.at.x) > mouth.radius * 1.2 else mirror }
    end
    -- (the way toward the bow, along a face that looks 'n')
    local function along(n: vector, was: vector?): vector
      local want = was or vector.create(0, 0, 1)
      local level = want - n * vector.dot(want, n)
      if vector.magnitude(level) < 1e-4 then
        level = vector.create(0, 0, 1) - n * n.z
      end
      if vector.magnitude(level) < 1e-4 then
        level = vector.create(1, 0, 0) - n * n.x
      end
      return vector.normalize(level)
    end
    -- A ring or a drum round the hull where it is 'z' along it: on the
    -- hull's line there, just clear of the farthest of it about that line.
    local lowZ, highZ = math.huge, -math.huge
    for _, q in e.points do
      lowZ, highZ = math.min(lowZ, q.z), math.max(highZ, q.z)
    end
    local function round(kind: string, z: number, was: Hull.Placed?): Hull.Placed
      local band = (highZ - lowZ) * 0.04
      local low, high = math.huge, -math.huge
      for _, q in e.points do
        if math.abs(q.z - z) < band then
          low, high = math.min(low, q.y), math.max(high, q.y)
        end
      end
      local middle = if low <= high then (low + high) / 2 else 0
      local reach = 0
      for _, q in e.points do
        if math.abs(q.z - z) < band then
          reach = math.max(reach, vector.magnitude(vector.create(q.x, q.y - middle, 0)))
        end
      end
      local inner = math.max(reach, 0.02 * r) * 1.08
      -- (as big as it was about its own size, where it is moved)
      local ratio = if was then was.height / was.size else (if kind == "ring" then 1.4 else band / inner)
      return { kind = kind, at = { 0, middle / r, z / r }, up = { 0, 1, 0 }, fore = { 0, 0, 1 }, size = inner / r, height = inner * ratio / r,
        rate = if was then was.rate else 0.15, lamp = if was then was.lamp else "white", mirror = false }
    end
    -- A collar round the engine nearest 'p' (the hull's own, or those
    -- placed), a little forward of its opening, clear of the hull about it.
    local function collarAt(p: vector): Hull.Placed
      local part: Hull.Placed
      local engines: { Hull.Exhaust } = Hull.PlacedEngines(e.parts, r)
      if #engines == 0 then
        engines = e.base.engines
      end
      local nearest: Hull.Exhaust? = nil
      for _, engine in engines do
        if nearest == nil or vector.magnitude(engine.at - p) < vector.magnitude((nearest :: Hull.Exhaust).at - p) then
          nearest = engine
        end
      end
      local engine = nearest
      if engine then
        local reach = engine.radius
        local rims: { Hull.Rim } = engine.outline or {}
        for _, rim in rims do
          reach = math.max(reach, vector.magnitude(rim.p))
        end
        local at = engine.at + vector.create(0, 0, engine.radius * 0.35)
        -- (clear of the hull about the engine there, as a ring round the hull is: its farthest point from
        -- the engine's line, near it, within the collar's depth along it)
        local inner = reach * 1.45
        local deep = inner * 0.15
        for _, q in e.surface.corners do
          local off = vector.create(q.x - at.x, q.y - at.y, 0)
          local far = vector.magnitude(off)
          -- (its vanes reach in to three quarters of it: those clear of it too)
          if math.abs(q.z - at.z) < deep * 1.5 and far < reach * 3 then
            inner = math.max(inner, far / 0.74)
          end
        end
        part = { kind = "collar", at = arr(at / r), up = { 0, 1, 0 }, fore = { 0, 0, 1 }, size = inner / r, height = inner * 0.08 / r,
          rate = 0.6, mirror = math.abs(at.x) > inner * 1.2 }
      else
        note = "a collar goes round an engine: this hull has none"
        part = { kind = "collar", at = arr(p / r), up = { 0, 1, 0 }, fore = { 0, 0, 1 }, size = 0.03, height = 0.003, rate = 0.6,
          mirror = false }
      end
      return part
    end
    if (Im.Pressed() or Mouse_LeftPressed()) and not overPanel and cursor.y > 160 then
      local p, n, face = onHull()
      if p then
        -- (on a part's foot, or its twin's: picked up; else a new one put down)
        local near, best = nil :: number?, math.huge
        for index, part in e.parts do
          if part.kind == "ring" or part.kind == "drum" then
            -- (a ring round the hull: anywhere about it along the hull)
            local d = math.abs(p.z - part.at[3] * r)
            if d < 0.04 * r and d < best then
              near, best = index, d
            end
            continue
          end
          local reach = math.max(0.035 * r, part.size * r * 1.2)
          for _, foot in { vec(part.at) * r, vec(part.at) * r * vector.create(-1, 1, 1) } do
            local d = vector.magnitude(foot - p)
            if d < reach and d < best and (foot == vec(part.at) * r or part.mirror) then
              near, best = index, d
            end
          end
        end
        if near then
          e.chosen = near
        else
          local tool = TOOLS[e.tool]
          local part: Hull.Placed
          if tool.kind == "collar" then
            part = collarAt(p)
          elseif tool.kind == "engine" then
            part = engineOn(face) or { kind = "engine", at = arr(p / r), up = arr(n), fore = { 0, 1, 0 }, size = 0.02, height = 0,
              outline = nil, mirror = false }
          elseif tool.kind == "ring" or tool.kind == "drum" then
            part = round(tool.kind, p.z, nil)
          elseif tool.kind == "spar" then
            part = { kind = "spar", at = arr(p / r), up = arr(n), fore = arr(along(n)), size = 0.08, height = 0.025, rate = 0.3,
              mirror = math.abs(p.x) > 0.1 * r }
          elseif tool.kind == "vane" then
            -- (a fan, laid aft along its face)
            part = { kind = "vane", at = arr(p / r), up = arr(n), fore = arr(along(n, vector.create(0, 0, -1))), size = 0.15, height = 0.07,
              sections = 4, lean = 1.2, mirror = math.abs(p.x) > 0.01 * r }
            if e.mode == nil then
              note = "a vane fan opens only while its hull's mode runs, and this hull's class runs none"
            end
          else
            local dish = tool.kind ~= "antenna"
            local size = if dish then 0.045 else 0.08
            part = { kind = tool.kind, design = tool.design, at = arr(p / r), up = arr(n), fore = arr(along(n)),
              size = size, height = if dish then size * 0.9 else size * 0.03, lean = if dish then nil else math.pi / 6,
              lamp = if dish then nil else "white", sections = if tool.design == "segmented" then 4 else nil,
              mirror = math.abs(p.x) > (if dish then 1.3 * size else 0.01) * r }
          end
          table.insert(e.parts, part)
          e.chosen = #e.parts
          changed()
        end
        e.dragging = true
      else
        e.chosen = nil
      end
    end
    local chosen = if e.chosen then e.parts[e.chosen] else nil
    if e.dragging and chosen then
      if Mouse_LeftDown() then
        local p, n, face = onHull()
        if p and vector.magnitude(p - vec(chosen.at) * r) > 1e-4 * r then
          -- (on the side the drag began on: a twin's drag moves the part across)
          local fore = along(n, vec(chosen.fore))
          if chosen.kind == "collar" then
            -- (round the engine nearest the mouse)
            local moved = collarAt(p)
            chosen.at, chosen.size, chosen.height, chosen.mirror = moved.at, moved.size, moved.height, moved.mirror
            p, n, fore = vec(chosen.at) * r, vector.create(0, 1, 0), vector.create(0, 0, 1)
          elseif chosen.kind == "engine" then
            -- (fitted to the flat under the mouse)
            local moved = engineOn(face, chosen.mirror)
            if moved then
              chosen.at, chosen.up, chosen.size, chosen.outline = moved.at, moved.up, moved.size, moved.outline
            end
          elseif chosen.kind == "ring" or chosen.kind == "drum" then
            -- (along the hull, sized to it where it is)
            local moved = round(chosen.kind, p.z, chosen)
            chosen.at, chosen.size, chosen.height = moved.at, moved.size, moved.height
            p, n, fore = vec(chosen.at) * r, vector.create(0, 1, 0), vector.create(0, 0, 1)
          else
            chosen.at, chosen.up, chosen.fore = arr(p / r), arr(n), arr(fore)
            chosen.mirror = chosen.mirror and math.abs(p.x) > 0.01 * r
          end
          e.dirty = true
          e.discard = false
          -- (drawn where it is dragged to as it goes, and its twin across from it: each is posed from these every frame)
          local m = vector.create(-1, 1, 1)
          -- (a vane fan is drawn again when it is let go)
          local drawn: { Hull.Mover } = if chosen.kind == "vane" then {} else e.drawn[e.chosen :: number] or {}
          for k, mover in drawn do
            local twin = k == 2
            mover.at = if twin then p * m else p
            mover.up = if twin then n * m else n
            mover.fore = if twin then fore * m else fore
          end
        end
      else
        e.dragging = false
        changed()
      end
    end
    -- The keys, for the part picked.
    if Key_Pressed(Key_Tab()) then
      e.tool = e.tool % #TOOLS + 1
    end
    if chosen and not e.dragging then
      local function by(k: number)
        local outline = chosen.outline
        if chosen.kind == "engine" and outline then
          for _, o in outline do
            o[1], o[2], o[3] = o[1] * k, o[2] * k, o[3] * k
          end
          chosen.size *= k
        elseif chosen.kind == "ring" or chosen.kind == "drum" then
          -- (a ring's inside stays clear of the hull: only its outside, or a drum's length)
          chosen.height = math.max(chosen.height * k, chosen.size * (if chosen.kind == "ring" then 1.1 else 0.02))
        else
          chosen.size *= k
          chosen.height *= k
        end
        changed()
      end
      if Key_Pressed(Key_RBracket()) then by(1.1) end
      if Key_Pressed(Key_LBracket()) then by(1 / 1.1) end
      local turn = if Key_Pressed(Key_Period()) then math.pi / 12 elseif Key_Pressed(Key_Comma()) then -math.pi / 12 else 0
      if turn ~= 0 then
        local n, f = vec(chosen.up), vec(chosen.fore)
        local side = vector.cross(n, f)
        chosen.fore = arr(vector.normalize(f * math.cos(turn) + side * math.sin(turn)))
        changed()
      end
      local tip = if Key_Pressed(Key_Up()) then 1 elseif Key_Pressed(Key_Down()) then -1 else 0
      if tip ~= 0 then
        if chosen.kind == "antenna" then
          chosen.lean = math.clamp((chosen.lean or 0) + tip * math.pi / 36, 0, math.pi / 2)
        elseif chosen.kind == "ring" or chosen.kind == "drum" or chosen.kind == "spar" or chosen.kind == "collar" then
          -- (faster or slower round, and the other way past still)
          chosen.rate = (chosen.rate or 0.15) + tip * 0.05
        elseif chosen.kind == "vane" then
          chosen.lean = math.clamp((chosen.lean or 1.2) + tip * 0.1, 0.2, 2.4)
        else
          chosen.height *= if tip > 0 then 1.1 else 1 / 1.1
        end
        changed()
      end
      if Key_Pressed(Key_M()) then
        chosen.mirror = not chosen.mirror
        changed()
      end
      if Key_Pressed(Key_Delete()) or Key_Pressed(Key_BackSpace()) then
        table.remove(e.parts, e.chosen :: number)
        e.chosen = nil
        changed()
      end
    end
  end

  local hud = Components.CaptureScroll(Components.Expand(Widget_Luau(Widget_Create(), {
    PostDraw = function(_, w: Widget)
      if plain then
        return
      end
      Im.Begin()
      local x, y = w.pos.x + 24, w.pos.y + 20
      Im.Text(`SEED {seed}`, x, y, 30, Im.TEXT)
      local decks = if decksOf(size) then ", decks under" else ""
      local only = if broad then "      broad hulls only" else ""
      Im.Text(`size {size} of {#SIZES}: {stepsOf(size)} plates grown{decks}      style: {STYLES[style].name}      {if asym then "sides unalike" else "sides alike"}      paint: {PAINTS[paint]}{only}      made in {took} ms`,
        x, y + 40, 16, Im.DIM)
      if fitted ~= "" then
        Im.Text(fitted, x, y + 64, 16, if string.find(fitted, "no room", 1, true) then Im.WARN else Im.TEXT)
      end
      -- (the hull found by name: a final asset, or not yet)
      local shownName = listed
      if shownName then
        local doc = Hull.Ship(shownName.name)
        local final = if doc and typeof(doc.final) == "string" then doc.final else nil
        Im.Text(if final then `{shownName.name}: final asset ({final})` else `{shownName.name}: not yet final (Y)`, x + 520, y, 16,
          if final then Im.ACCENT else Im.DIM)
      end
      local on: { string } = {}
      for index, kind in Hull.DETAILS do
        local own = detailSeeds[kind] or 0
        table.insert(on, `{if kind == chosen then ">" else ""}{index} {kind}: {if detail[kind] then "ON" else "off"}{if own ~= 0 then ` #{own}` else ""}`)
      end
      Im.Text("detail      " .. table.concat(on, "      "), x, y + 90, 16, if detailWords() ~= "" then Im.ACCENT else Im.DIM)
      local made = detailOf()
      local mode = if made and made.mode then made.mode
        elseif detail.vanes then "none: vanes show on a dreadnought, siege dreadnought, carrier, capital industrial or supercarrier (F)"
        else "none for this class (F)"
      Im.Text(`moving parts: {#pieces}      W warp: {if doing.warp then "ON" else "off"}      C scanning: {if doing.scan then "ON" else "off"}`
        .. `      E electronic warfare: {if doing.ewar then "ON" else "off"}      O mode ({mode}): {if doing.mode then "ON" else "off"}`,
        x, y + 140, 16, if #pieces > 0 then Im.TEXT else Im.DIM)
      if note ~= "" then
        Im.Text(note, x, y + 116, 14, Im.ACCENT)
      end
      -- (the search box: a seed, or a hull of the list by name)
      local wide = 320
      local was = Im.Typing()
      query = Im.Words("hulls:search", query, w.pos.x + w.size.x - wide - 24, y, wide, 32, 40, "seed, or a hull's name: Return")
      if was and not Im.Typing() and Key_Pressed(Key_Return()) then
        search(query)
      end
      local foot = w.pos.y + w.size.y - 54
      if edit then
        Im.Text("Tab: the part a click puts down      click: put one down, or pick one up; drag it over the hull      [ / ]: size      , .: turn it"
          .. "      Up / Down: an antenna's lean, a dish's height, a ring's turn, a fan's spread      M: its twin      Delete: take it off",
          x, foot, 15, Im.DIM)
        Im.Text("right-drag turns the view, the wheel moves in and out", x, foot + 22, 15, Im.DIM)
      else
      Im.Text("Y: final      L: read again      Left / Right: seed      Down / Up: ten seeds      R: random      B: broad only      [ / ]: size      S: style      A: sides alike or not      P: paint      F: as a ship      1-9: detail      , .: its seed      M: fins symmetric      W C E O: warp, scan, ewar, mode      G: small craft      K: keep      X: export      Space: turn",
        x, foot, 15, Im.DIM)
      Im.Text("right-drag turns it, the wheel moves in and out", x, foot + 22, 15, Im.DIM)
      end
      local placingNow = edit
      if placingNow then
        placing(placingNow, w.pos.x + w.size.x - 360 - 24, y + 170)
      end
      -- The pointer, as the game draws it: the engine hides the system's
      -- own, and every app draws its own. (Not in a script's run, whose
      -- pictures must not depend on where the mouse is, unless the
      -- script has handed the window over: Hulls.HandOver.)
      if not Host.scripted or handed then
        local at = Cursor_Get()
        Icon_Draw(Icons.Cursors.Pointer(), at + vector.create(1, 1), 14 * Theme.scale, vector.create(0, 0, 0), 0.8)
        Icon_Draw(Icons.Cursors.Pointer(), at, 14 * Theme.scale, 4 * Colors.Primary, 0.9)
      end
    end,
    PostUpdate = function(_, w: Widget)
      -- (nothing is a key while the search box is being typed in)
      if Im.Typing() then
        show()
        return
      end
      -- (while placing parts, the keys are the placing's: PostDraw)
      if edit then
        show()
      else
        for index, key in { Key_N1(), Key_N2(), Key_N3(), Key_N4(), Key_N5(), Key_N6(), Key_N7(), Key_N8(), Key_N9() } do
          if Key_Pressed(key) then
            local kind = Hull.DETAILS[index]
            detail[kind] = not detail[kind]
            chosen = kind
          end
        end
        -- (comma and period: the seed of the kind last switched, back and on;
        -- rivets have no dice of their own)
        local by = if Key_Pressed(Key_Period()) then 1 elseif Key_Pressed(Key_Comma()) then -1 else 0
        if by ~= 0 and chosen ~= "rivets" then
          detail[chosen] = true
          detailSeeds[chosen] = math.max(0, (detailSeeds[chosen] or 0) + by)
        end
        if Key_Pressed(Key_B()) then
          broad = not broad
          step(0)
        end
        if Key_Pressed(Key_Right()) then step(1) end
        if Key_Pressed(Key_Left()) then step(-1) end
        if Key_Pressed(Key_Up()) then step(10) end
        if Key_Pressed(Key_Down()) then step(-10) end
        if Key_Pressed(Key_R()) then
          seed = Int_Random(0, 99999)
          step(0)
        end
        if Key_Pressed(Key_RBracket()) then size = math.min(#SIZES, size + 1) end
        if Key_Pressed(Key_LBracket()) then size = math.max(1, size - 1) end
        if Key_Pressed(Key_P()) then
        paint = paint % #PAINTS + 1
        ownLook = false
      end
        if Key_Pressed(Key_S()) then
          style = style % #STYLES + 1
          step(0)
        end
        if Key_Pressed(Key_A()) then
          asym = not asym
          step(0)
        end
        if Key_Pressed(Key_F()) then class = (class + 1) % (#CLASSES + 1) end
        if Key_Pressed(Key_G()) then craft = (craft + 1) % (#CRAFTS + 1) end
        if Key_Pressed(Key_Space()) then turning = not turning end
        if Key_Pressed(Key_M()) then symmetric = not symmetric end
        if Key_Pressed(Key_W()) then doing.warp = not doing.warp end
        if Key_Pressed(Key_C()) then doing.scan = not doing.scan end
        if Key_Pressed(Key_E()) then doing.ewar = not doing.ewar end
        if Key_Pressed(Key_O()) then doing.mode = not doing.mode end
        if Key_Pressed(Key_K()) then keep() end
        if Key_Pressed(Key_X()) then
          local was = listed
          if was then
            local path, why = Hull.Export(was.name)
            note = if path then `exported {was.name}: {path}` else `could not export {was.name}: {tostring(why)}`
          else
            note = "find a hull by name (the search box) to export it"
          end
        end
        -- (the hull found by name's files: read again where they have changed, or on L)
        local listedNow = listed
        if listedNow then
          filesLooked += FrameTimer_Get()
          local forced = Key_Pressed(Key_L())
          if forced or filesLooked > 2 then
            filesLooked = 0
            local words: { string } = { listedNow.name }
            for _, path in { `resource/model/hulls/{listedNow.name}.glb`, `{Hull.SHIPS}{listedNow.name}.json` } do
              local data = Host.ReadFile(path)
              if data then
                -- (its length and a sum of some of its bytes: enough to tell it has changed)
                local sum = 0
                local long = buffer.len(data)
                for at = 0, long - 1, math.max(1, long // 4096) do
                  sum = (sum * 31 + buffer.readu8(data, at)) % 2147483647
                end
                table.insert(words, `{long}:{sum}`)
              else
                table.insert(words, "none")
              end
            end
            local now = table.concat(words, " ")
            if forced or (filesWere ~= "" and now ~= filesWere and string.sub(filesWere, 1, #listedNow.name) == listedNow.name) then
              Hull.Reload(listedNow.name)
              key = ""
              note = `read {listedNow.name} from its files again`
            end
            filesWere = now
          end
        end
        -- (the hull found by name a final asset, or not: its file, and the ship list made again)
        if Key_Pressed(Key_Y()) then
          local was = listed
          if was then
            local doc = Hull.Ship(was.name)
            local final = if doc and doc.final then false else "Yes"
            local path, why = Hull.SaveShip(was.name, { final = final })
            if path then
              ShipPage.Write()
              note = if final then `{was.name} is a final asset (docs/ships.md made again)`
                else `{was.name} is not a final asset (docs/ships.md made again)`
            else
              note = `could not mark {was.name}: {tostring(why)}`
            end
          else
            note = "find a hull by name (the search box) to mark it a final asset"
          end
        end
        if Key_Pressed(Key_T()) then
          local was = listed
          if was then
            startEditing(was.name)
          else
            note = "find a hull by name (the search box) to place parts on it"
          end
        end
        show()
      end

      local dt = FrameTimer_Get()
      if w.focusScroll then
        zoomTo = math.clamp(zoomTo * (1 - 0.1 * Mouse_GetScrollDelta()), 1.2, 12)
      end
      if Mouse_RightDown() then
        local delta = Cursor_GetDelta()
        turn -= 0.01 * delta.x
        tilt = math.clamp(tilt + 0.01 * delta.y, -1.5, 1.5)
      elseif turning then
        turn += 0.25 * dt
      end
      zoom += (zoomTo - zoom) * (1 - math.exp(-dt / 0.1))
      local eye = vector.create(math.cos(tilt) * math.sin(turn), math.sin(tilt), math.cos(tilt) * math.cos(turn)) * (zoom * RADIUS)
      -- (its moving parts, as the ship is doing: electronic warfare at the camera)
      clock += dt
      local made = detailOf()
      Movers.Animate(pieces, placed, clock, dt, { warp = doing.warp, scan = doing.scan,
        aim = if doing.ewar then eye else nil,
        mode = if doing.mode and CRAFTS[craft] == "frame" then "mech" elseif doing.mode and made then made.mode else nil })
      local looked = focus or vector.create(0, 0, 0)
      camera:SetRelativePos(looked + eye)
      camera:SetRelativeLookAt(looked)
      camera:SetRigidity(60)
      local light = lamp
      if light then
        -- (the light over the camera's shoulder, as it must be: the
        -- engine's star in view whites the picture out; and less of it
        -- on bare metal, which burns out in what paint is judged by)
        local bright = if dim then 0.5 else 1.15
        Star_SetColor(light, vector.create(bright, bright, bright))
        local side = vector.normalize(vector.cross(vector.create(0, 1, 0), eye))
        light:SetPos(vector.normalize(eye + side * (0.5 * vector.magnitude(eye)) + vector.create(0, 0.7 * vector.magnitude(eye), 0)) * 500000)
      end
    end,
  })))

  return Widget_Stack(Widget_Luau(Widget_Create(), {
    CreateChildren = function(): { Widget }
      return { view, Widget_Layer(Compositor_None(), Mesh_Quad(), 1, hud) }
    end,
    PreUpdate = function()
      system:Update(FrameTimer_Get())
    end,
  }))
end)
