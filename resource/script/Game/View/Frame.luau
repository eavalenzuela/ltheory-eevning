--!strict
-- Variable frames (the owner's, 2026-11-28): fighters that transform,
-- flying as a fighter and fighting as a mech (Core/Tactical/Drones has
-- the rules: a frame's 'stance'). Drawn as a seed's parts, each a moving
-- part of its own (Game/View/Movers' "limb"), each with two poses: as
-- the fighter has it, and as the mech has it. A frame changing swings
-- each part from the one to the other, one after another.
--
-- In the manner of the mecha cartoons' variable fighters, smooth where
-- those are (the owner, 2026-11-28: "extremely blocky. Push it more
-- towards a macross-style shape"), after none of them in particular: a
-- long pointed nose and a bubble canopy, swept wings, the legs its two
-- engines, round nacelles with bell nozzles for feet and a canted tail
-- fin on each, the arms and the head stowed under it.
--
-- The parts: the fuselage with the cockpit in it (the mech's chest), the
-- nose (folded down over the chest), the head (slung under the nose; on
-- the shoulders), a backpack with its thrusters (between the engines on
-- top; on the back, thrusters downward), two wings (spread; folded down
-- behind), two legs (astern; under it, feet down), two arms (stowed
-- under the fuselage; down and forward), and the gun (under the belly;
-- in the right hand).
--
-- The fuselage stands up by pitching up and rolling over, so that its
-- canopy is the chest, facing ahead: its right is the mech's left. So
-- what is on its right in the fighter is on the mech's left ('ms', the
-- side in the mech, is the other of 'side'), and nothing has to cross
-- the body to get to its place.
--
-- One manner for every human people (the owner's "one shared look
-- first"), painted as their craft are. Every figure here is mine.
--
--   local frame = Frame.Make(seed)    -- the parts, and the radius it is drawn at
--
-- In its own units: the fighter nose to +z, about 2.3 long; the mech
-- stands on -y about 2 tall, facing +z. Each part's bits are in the
-- part's own frame (its pivot the origin, its 'fore' z, its 'up' y), as
-- Game/View/Hull's moving parts are, but in these units: boxes, or a
-- surface turned round the part's z axis ('revolve': (out, along) points,
-- run top-down, from the greatest 'along'), a round tube ('tube' and
-- 'radii'), or a thin blade ('lead', 'trail', 'thick', its faces across x).

local Plates = require("@lt/Game/View/Plates")
local Int = require("@lt/Int")

local Frame = {}

local PLATING, PATCH, FRAME, GLOW, TRIM = Plates.PLATING, Plates.PATCH, Plates.FRAME, Plates.GLOW, Plates.TRIM

local function v(x: number, y: number, z: number): vector
  return vector.create(x, y, z)
end

export type Bit = { part: number, center: vector, half: vector, turn: vector?, bevel: number?,
  revolve: { vector }?, sides: number?, closed: boolean?,
  tube: { vector }?, radii: { number }?,
  lead: { vector }?, trail: { vector }?, thick: { number }? }
-- A pose: where a part's pivot is and how it is turned.
export type Pose = { at: vector, fore: vector, up: vector }
-- A part: its bits, its two poses, how late in the change it moves (0:
-- first, up to about a half: last), and where its thrusters are, in its
-- own frame, and the way their fire leaves.
export type Part = { name: string, bits: { Bit }, fighter: Pose, mech: Pose, late: number,
  nozzles: { { at: vector, way: vector, radius: number } }?,
  -- (and as the mech, how it moves with what the mech is doing, about
  -- 'pivot': "aim", turned toward what it fights; "trail", swung back from
  -- the way it pushes itself. Game/View/Movers)
  swing: string?, pivot: vector?,
  -- (how far, and which way, it swings out from its straight way at the middle of a change)
  arc: vector?,
  -- (where its shots leave it, in its own frame, and of which weapon:
  -- "gun", the gun's rounds; "pack", the swarm missiles)
  mouth: vector?, fires: string?,
  -- (the part it hangs on, by name: it changes as that carries it, its
  -- own way from the one pose to the other taken over that part, round
  -- it, and never off on its own: the owner, 2026-11-28, "pieces aren't
  -- floating independently". None: the fuselage, which all hangs on.)
  parent: string? }
export type Made = { parts: { Part }, core: { Bit }, radius: number, muzzle: vector, look: Look }

-- The up of a pose: square to 'fore', as near 'hint' as that allows.
local function ortho(fore: vector, hint: vector): vector
  local up = hint - fore * vector.dot(hint, fore)
  if vector.magnitude(up) < 1e-4 then
    up = vector.cross(fore, v(1, 0, 0))
  end
  return vector.normalize(up)
end

local function pose(at: vector, fore: vector, up: vector): Pose
  local f = vector.normalize(fore)
  return { at = at, fore = f, up = ortho(f, up) }
end

local function box(part: number, center: vector, half: vector, bevel: number?, turn: vector?): Bit
  return { part = part, center = center, half = half, bevel = bevel, turn = turn }
end

-- A surface turned round the part's z axis, its profile (out, along) top-down.
local function turned(part: number, profile: { vector }, sides: number?): Bit
  return { part = part, center = v(0, 0, 0), half = v(0, 0, 0), revolve = profile, sides = sides or 24 }
end

-- A round tube along a path, so thick at each point.
local function tube(part: number, path: { vector }, radii: { number }, sides: number?): Bit
  return { part = part, center = v(0, 0, 0), half = v(0, 0, 0), tube = path, radii = radii, sides = sides or 14 }
end

-- A thin blade, its leading and trailing edges given, so 'thick' at each step.
local function edges(part: number, lead: { vector }, trail: { vector }, thick: { number }): Bit
  return { part = part, center = v(0, 0, 0), half = v(0, 0, 0), lead = lead, trail = trail, thick = thick }
end

-- A blade's edges out along 'out' from 'root': its chord 'chord' at the
-- root and 'tip' at its tip, swept back (toward -z) 'sweep' by its tip
-- (forward, if 'sweep' is less than nothing). 'out' is the way the span
-- goes, square to x (the way its faces look).
local function bladeEdges(root: vector, out: vector, span: number, chord: number, tip: number, sweep: number): ({ vector }, { vector })
  local lead: { vector } = {}
  local trail: { vector } = {}
  for i = 0, 5 do
    local t = i / 5
    local at = root + out * (span * t)
    local c = chord * (1 - t) + tip * t
    table.insert(lead, at + v(0, 0, c * 0.35 - sweep * t))
    table.insert(trail, at + v(0, 0, -c * 0.65 - sweep * t))
  end
  return lead, trail
end

-- So 'thin' thick at the root and a third of that at the tip.
local function thinning(thin: number): { number }
  local thick: { number } = {}
  for i = 0, 5 do
    table.insert(thick, thin * (1 - 0.65 * i / 5))
  end
  return thick
end

local function blade(part: number, root: vector, out: vector, span: number, chord: number, tip: number, sweep: number, thin: number): Bit
  local lead, trail = bladeEdges(root, out, span, chord, tip, sweep)
  return edges(part, lead, trail, thinning(thin))
end

-- A strip of a blade between so far back from its leading edge and so far
-- (0 the leading edge, 1 the trailing), a little proud of it.
local function strip(part: number, lead: { vector }, trail: { vector }, from: number, to: number, thin: number): Bit
  local front: { vector } = {}
  local back: { vector } = {}
  for i, l in lead do
    local t = trail[i]
    table.insert(front, l + (t - l) * from)
    table.insert(back, l + (t - l) * to)
  end
  return edges(part, front, back, thinning(thin))
end

-- A band round the part's z axis, between radii 'inner' and 'outer', 'z'
-- along it and 'deep' thick (a panel line round a nacelle).
local function band(part: number, inner: number, outer: number, z: number, deep: number): Bit
  return { part = part, center = v(0, 0, 0), half = v(0, 0, 0), sides = 20, closed = true,
    revolve = { v(inner, z + deep, 0), v(outer, z + deep, 0), v(outer, z - deep, 0), v(inner, z - deep, 0) } }
end

-- The middle of the frame, that parts swing round as it changes, and how
-- far out they swing (mine).
local ARC_MIDDLE, ARC = v(0, 0.3, 0.05), 0.16

-- The radius a frame is drawn at, in its own units (what its fighter's
-- length and its mech's height come to).
Frame.RADIUS = 1.2

-- The families a seed picks from (each its own look): its wings, its
-- build, its nose, its backpack, its shoulders, and its head.
Frame.WINGS = { "swept", "delta", "forward" }
Frame.BUILDS = { "slim", "standard", "heavy" }
Frame.NOSES = { "needle", "blunt" }
Frame.PACKS = { "plain", "boosters" }
Frame.SHOULDERS = { "round", "angular" }
Frame.HEADS = 4

export type Look = { wings: string, build: string, nose: string, pack: string, shoulders: string, head: number }

function Frame.Make(seed: number): Made
  local rng = RNG_MTG(Int.Signed(math.floor(seed) * 13 + 70001))
  local function within(a: number, b: number): number
    return rng:Float(a, b)
  end
  local function oneOf(list: { string }): string
    return list[rng:Int(1, #list)]
  end
  local look: Look = { wings = oneOf(Frame.WINGS), build = oneOf(Frame.BUILDS), nose = oneOf(Frame.NOSES), pack = oneOf(Frame.PACKS),
    shoulders = oneOf(Frame.SHOULDERS), head = rng:Int(1, Frame.HEADS) }

  -- Its build: the fuselage, the legs, the arms, its fins, its gun.
  local bulk = if look.build == "slim" then 0.86 elseif look.build == "heavy" then 1.18 else 1
  local tw, tt, tl = within(0.17, 0.22) * bulk, within(0.10, 0.12) * bulk, within(0.30, 0.38)
  local legL, nacelle = within(0.95, 1.10), within(0.105, 0.125) * bulk
  local armL, aw = within(0.50, 0.58), within(0.05, 0.058) * bulk
  local finH, finCant, finSweep = within(0.20, 0.30), within(0.15, 0.45), within(0.08, 0.2)
  local pads = within(0.09, 0.11) * bulk
  local gunL = within(0.55, 0.75)
  -- (its wings, by their family)
  local span, sweep, chord, tipChord
  if look.wings == "delta" then
    span, sweep, chord, tipChord = within(0.55, 0.72), within(0.55, 0.8), within(0.6, 0.78), within(0.04, 0.08)
  elseif look.wings == "forward" then
    span, sweep, chord, tipChord = within(0.72, 0.9), within(-0.28, -0.12), within(0.28, 0.36), within(0.1, 0.15)
  else
    span, sweep, chord, tipChord = within(0.75, 0.95), within(0.25, 0.55), within(0.3, 0.4), within(0.08, 0.14)
  end

  local parts: { Part } = {}
  -- Where the fuselage is in each: the fighter's along its length, the mech's standing.
  local FZ = 0.15                     -- the fighter's fuselage's middle along z
  local MY = 0.55                     -- the mech's chest's middle up y

  -- The fuselage: the cockpit's bubble canopy on its top (the mech's
  -- chest, facing ahead), intakes along its flanks, vents behind the
  -- canopy, and plates at its after end (the mech's hips).
  local canopy: { vector } = {}
  local canopyR: { number } = {}
  for i = 0, 6 do
    local t = i / 6
    table.insert(canopy, v(0, tt * 0.82, tl * (0.85 - 1.3 * t)))
    table.insert(canopyR, 0.075 * math.sin(math.pi * (0.08 + 0.84 * t)) ^ 0.7)
  end
  local fuselage: { Bit } = {
    box(PLATING, v(0, 0, 0), v(tw, tt, tl), 0.6),
    box(PATCH, v(0, -tt * 0.4, -tl * 0.1), v(tw * 0.85, tt * 0.65, tl * 0.85), 0.5),
    tube(GLOW, canopy, canopyR, 16),
    tube(FRAME, { v(0, tt * 0.82, tl * 0.86), v(0, tt * 0.82, tl * 0.84) }, { 0.04, 0.04 }, 12),
  }
  for _, side in { 1, -1 } do
    -- (an intake on each flank, its dark mouth ahead)
    table.insert(fuselage, box(PLATING, v(side * tw * 1.02, -tt * 0.1, -tl * 0.15), v(tw * 0.28, tt * 0.75, tl * 0.7), 0.5))
    table.insert(fuselage, box(FRAME, v(side * tw * 1.02, -tt * 0.1, tl * 0.56), v(tw * 0.22, tt * 0.62, 0.012), 0.3))
    -- (vents behind the canopy)
    table.insert(fuselage, box(FRAME, v(side * tw * 0.5, tt * 0.97, -tl * 0.62), v(tw * 0.22, 0.012, tl * 0.1), 0.3))
    -- (hip plates)
    table.insert(fuselage, box(PATCH, v(side * tw * 0.78, -tt * 0.05, -tl * 0.95), v(tw * 0.42, tt * 1.08, 0.07), 0.5))
    table.insert(fuselage, box(TRIM, v(side * tw * 0.78, tt * 0.9, -tl * 0.95), v(tw * 0.36, 0.015, 0.06), 0.3))
  end
  table.insert(parts, {
    name = "fuselage", late = 0.12, bits = fuselage,
    fighter = pose(v(0, 0, FZ), v(0, 0, 1), v(0, 1, 0)),
    mech = pose(v(0, MY, 0), v(0, 1, 0), v(0, 0, 1)),
  })
  -- The nose: a long needle, or short and blunt with a chin under it;
  -- ahead of the cockpit, and folded down over the chest.
  local blunt = look.nose == "blunt"
  local noseL = if blunt then within(0.28, 0.34) else within(0.45, 0.58)
  local base = math.min(tw, tt) * 0.95
  local nose: { vector } = {}
  for i = 0, 8 do
    local t = i / 8
    -- (an ogive: from its point, swelling to its base; a blunt one rounder)
    table.insert(nose, v(base * math.sin(t * math.pi / 2) ^ (if blunt then 0.45 else 0.8), noseL * (1 - t), 0))
  end
  table.insert(nose, v(0, 0, 0))
  local noseBits: { Bit } = { turned(PLATING, nose, 20), band(TRIM, base * 0.9, base * 1.06, 0.02, 0.016) }
  if blunt then
    table.insert(noseBits, box(PATCH, v(0, -base * 0.7, noseL * 0.35), v(base * 0.6, base * 0.35, noseL * 0.3), 0.6))
  else
    table.insert(noseBits, tube(FRAME, { v(0, 0, noseL * 0.92), v(0, 0, noseL + 0.12) }, { 0.008, 0.003 }, 6))
  end
  table.insert(parts, {
    name = "nose", late = 0.42, bits = noseBits, parent = "fuselage",
    fighter = pose(v(0, 0, FZ + tl), v(0, 0, 1), v(0, 1, 0)),
    mech = pose(v(0, MY + tl - 0.04, tt + 0.04), v(0, -1, 0), v(0, 0, 1)),
  })
  -- The head: a rounded helmet with a visor and a chin; slung under the nose, and on the shoulders.
  local helmet: { vector } = {}
  for i = 0, 8 do
    local a = i / 8 * math.pi
    table.insert(helmet, v(0.075 * math.sin(a), 0.085 * math.cos(a), 0))
  end
  local head: { Bit } = {
    turned(PLATING, helmet, 18),
    box(GLOW, v(0, 0.012, 0.072), v(0.055, 0.016, 0.012), 0.6),
    box(FRAME, v(0, -0.055, 0.0), v(0.05, 0.03, 0.06), 0.5),
    box(PATCH, v(0, -0.04, 0.06), v(0.035, 0.022, 0.03), 0.5),
  }
  if look.head == 1 then
    -- (a crest of two horns, swept back and out)
    for _, side in { 1, -1 } do
      table.insert(head, tube(TRIM, { v(side * 0.02, 0.05, 0.06), v(side * 0.06, 0.12, 0.02), v(side * 0.09, 0.17, -0.04) },
        { 0.012, 0.008, 0.003 }, 6))
    end
  elseif look.head == 2 then
    -- (a single eye in a band round it, and a fin along its crown)
    table.insert(head, box(FRAME, v(0, 0.012, 0.05), v(0.08, 0.026, 0.04), 0.4))
    table.insert(head, blade(TRIM, v(0, 0.07, 0.02), v(0, 1, 0), 0.06, 0.12, 0.04, 0.05, 0.01))
  elseif look.head == 3 then
    -- (twin lasers at its temples, and a rod above)
    for _, side in { 1, -1 } do
      table.insert(head, tube(FRAME, { v(side * 0.08, 0.02, -0.04), v(side * 0.08, 0.02, 0.1) }, { 0.014, 0.01 }, 8))
    end
    table.insert(head, tube(TRIM, { v(0, 0.07, -0.03), v(0, 0.2, -0.05) }, { 0.006, 0.002 }, 6))
  else
    -- (a wide visor, and two antennas up from its sides)
    table.insert(head, box(GLOW, v(0, 0.02, 0.07), v(0.07, 0.022, 0.014), 0.5))
    for _, side in { 1, -1 } do
      table.insert(head, tube(TRIM, { v(side * 0.06, 0.04, 0.0), v(side * 0.075, 0.2, -0.06) }, { 0.007, 0.002 }, 6))
    end
  end
  table.insert(parts, {
    name = "head", late = 0.5, bits = head, swing = "aim", pivot = v(0, MY + tl + 0.1, 0.02), parent = "fuselage",
    fighter = pose(v(0, -tt - 0.07, FZ + tl * 0.55), v(0, 0, 1), v(0, -1, 0)),
    mech = pose(v(0, MY + tl + 0.1, 0.02), v(0, 0, 1), v(0, 1, 0)),
  })
  -- The backpack: between the engines on top; on the back. Two thrusters
  -- out of its after end, and with boosters, a pod either side.
  local pack = v(tw * 0.7, 0.06, 0.24)
  local backpack: { Bit } = { box(PATCH, v(0, 0, 0), pack, 0.6), box(FRAME, v(0, pack.y, 0), v(pack.x * 0.6, 0.01, pack.z * 0.7), 0.4) }
  local thrusters: { { at: vector, way: vector, radius: number } } = {}
  for _, side in { 1, -1 } do
    table.insert(backpack, tube(FRAME, { v(side * tw * 0.38, 0, -pack.z + 0.02), v(side * tw * 0.38, 0, -pack.z - 0.07) }, { 0.035, 0.045 }, 12))
    table.insert(thrusters, { at = v(side * tw * 0.38, 0, -pack.z - 0.08), way = v(0, 0, -1), radius = 0.04 })
    if look.pack == "boosters" then
      local x = side * (pack.x + 0.05)
      table.insert(backpack, tube(PLATING, { v(x, 0, pack.z * 0.9), v(x, 0, pack.z * 0.6), v(x, 0, -pack.z * 0.8) }, { 0.02, 0.05, 0.05 }, 14))
      table.insert(backpack, tube(FRAME, { v(x, 0, -pack.z * 0.8), v(x, 0, -pack.z - 0.04) }, { 0.04, 0.046 }, 12))
      table.insert(thrusters, { at = v(x, 0, -pack.z - 0.05), way = v(0, 0, -1), radius = 0.04 })
    end
  end
  table.insert(parts, {
    name = "backpack", late = 0.15, bits = backpack, nozzles = thrusters, parent = "fuselage",
    mouth = v(0, pack.y + 0.03, -pack.z * 0.3), fires = "pack",
    fighter = pose(v(0, tt + 0.03, FZ - tl - 0.1), v(0, 0, 1), v(0, 1, 0)),
    mech = pose(v(0, MY + 0.02, -tt - 0.07), v(0, 1, 0), v(0, 0, -1)),
  })
  -- The wings: thin, tapered, out of the fuselage's sides, a flap along
  -- their trailing edges and their tips picked out; folded flat on the
  -- back. (Each wing's span goes out along its own y, its chord along z,
  -- its faces across x.)
  local wingLead, wingTrail = bladeEdges(v(0, 0, 0), v(0, 1, 0), span, chord, tipChord, sweep)
  for _, side in { 1, -1 } do
    table.insert(parts, {
      name = if side > 0 then "wing.right" else "wing.left", late = 0.2, parent = "fuselage",
      bits = {
        edges(PLATING, wingLead, wingTrail, thinning(0.03)),
        strip(PATCH, wingLead, wingTrail, 0.74, 1.0, 0.034),
        strip(TRIM, wingLead, wingTrail, 0.0, 0.06, 0.033),
        blade(TRIM, v(0, span * 0.97, -sweep * 0.97), v(0, 1, 0), span * 0.03, tipChord * 1.05, tipChord, sweep * 0.03, 0.026),
      },
      -- (its span out to the side, its faces up and down)
      fighter = pose(v(side * tw * 0.95, 0.0, FZ - tl * 0.2), v(0, 0, 1), v(side, 0, 0)),
      -- (folded flat on the back, span down, its faces fore and aft, its
      -- leading edge outboard and its sweep inboard: the two lie side by
      -- side over the back, the right a little behind the left)
      mech = pose(v(-side * tw * 0.9, MY + 0.32, -tt - 0.13 - (if side < 0 then 0.025 else 0)), v(-side, 0, 0), v(0, -1, 0)),
    })
  end
  -- The legs: the engines. A slim thigh to the knee; and the shin, the
  -- nacelle, round, swelling and narrowing to a bell nozzle that is its
  -- foot, with a toe and a heel by it, a band round it and a canted tail
  -- fin on its back. Astern and in line in the fighter; under it in the
  -- mech, the knees bent and forward, a fighting crouch. (In a shin's own
  -- frame its toe is -y: forward in the mech, under it in the fighter.)
  -- Both swing back from the way the mech pushes itself ('trail').
  local thighL = legL * 0.42
  local shinL = legL - thighL
  for _, side in { 1, -1 } do
    local shin: { vector } = {}
    local z0, z1 = 0, legL * 0.93 - thighL
    -- (top-down: from its foot end to its knee end)
    table.insert(shin, v(0, z1, 0))
    table.insert(shin, v(nacelle * 0.78, z1, 0))
    table.insert(shin, v(nacelle * 1.0, z1 - 0.06, 0))
    table.insert(shin, v(nacelle * 1.08, (z0 + z1) * 0.5, 0))
    table.insert(shin, v(nacelle * 0.95, z0 + 0.06, 0))
    table.insert(shin, v(nacelle * 0.7, z0, 0))
    table.insert(shin, v(0, z0, 0))
    local bell: { vector } = { v(0, shinL + 0.06, 0), v(nacelle * 0.82, shinL + 0.06, 0), v(nacelle * 0.7, z1, 0), v(0, z1, 0) }
    local fin = blade(TRIM, v(side * nacelle * 0.3, nacelle * 0.8, legL * 0.68 - thighL), vector.normalize(v(side * finCant, 1, 0)), finH,
      legL * 0.26, legL * 0.12, -finSweep, 0.02)
    -- (where the hip is in each, and the way the thigh and the shin go in the mech)
    local hipF = v(side * (tw * 0.6 + nacelle * 0.5), 0.0, FZ - tl * 0.6)
    local ms = -side
    local hipM = v(ms * (tw * 0.5 + nacelle * 0.3), MY - tl, 0)
    local thighWay = vector.normalize(v(ms * 0.03, -0.9, 0.4))
    local kneeM = hipM + thighWay * thighL
    local shinWay = vector.normalize(v(ms * 0.04, -0.93, -0.32))
    table.insert(parts, {
      name = if side > 0 then "thigh.right" else "thigh.left", late = 0.0, swing = "trail", pivot = hipM, parent = "fuselage",
      bits = {
        tube(FRAME, { v(0, 0, 0), v(0, 0, thighL) }, { nacelle * 0.55, nacelle * 0.6 }, 12),
        tube(PLATING, { v(0, 0, thighL * 0.12), v(0, 0, thighL * 0.86) }, { nacelle * 0.72, nacelle * 0.8 }, 14),
        box(FRAME, v(0, 0, thighL), v(nacelle * 0.62, nacelle * 0.62, 0.05), 0.6),
      },
      fighter = pose(hipF, v(0, 0, -1), v(0, 1, 0)),
      mech = pose(hipM, thighWay, v(0, 0, -1)),
    })
    table.insert(parts, {
      name = if side > 0 then "shin.right" else "shin.left", late = 0.04, parent = if side > 0 then "thigh.right" else "thigh.left",
      bits = {
        turned(PLATING, shin, 20),
        band(FRAME, nacelle * 1.03, nacelle * 1.11, (z0 + z1) * 0.5 - 0.05, 0.012),
        band(FRAME, nacelle * 0.96, nacelle * 1.04, z1 - 0.1, 0.01),
        box(PATCH, v(0, nacelle * 0.6, legL * 0.62 - thighL), v(nacelle * 0.55, nacelle * 0.45, legL * 0.14), 0.6),
        -- (a knee guard on its front)
        box(PATCH, v(0, -nacelle * 0.7, 0.05), v(nacelle * 0.6, nacelle * 0.35, 0.08), 0.6),
        turned(FRAME, bell, 18),
        -- (its toe and its heel)
        box(PATCH, v(0, -nacelle * 1.05, shinL + 0.02), v(nacelle * 0.7, nacelle * 0.6, 0.035), 0.5),
        box(TRIM, v(0, -nacelle * 1.6, shinL + 0.02), v(nacelle * 0.5, nacelle * 0.08, 0.03), 0.4),
        box(FRAME, v(0, nacelle * 0.75, shinL), v(nacelle * 0.45, nacelle * 0.25, 0.035), 0.5),
        fin,
      },
      nozzles = { { at = v(0, 0, shinL + 0.08), way = v(0, 0, 1), radius = nacelle * 0.75 } },
      fighter = pose(hipF + v(0, 0, -thighL), v(0, 0, -1), v(0, 1, 0)),
      mech = pose(kneeM, shinWay, v(0, 0, -1)),
    })
  end
  -- The arms: round, a pad on the shoulder (rounded or angular), an elbow,
  -- armour on the forearm; stowed under the fuselage, in line; in the
  -- mech, both on the gun, held level ahead across the body, the right at
  -- its grip and the left at its foregrip (the owner, 2026-11-28: "left
  -- arm helping hold the gun"), the two and the gun and the head turning
  -- together to what it fights ('aim').
  local upperL = armL * 0.5
  local foreL = armL * 0.5
  local chest = v(0, MY + tl * 0.7, 0)
  local grip = v(tw * 0.35, MY + tl * 0.12, 0.3)
  local foregrip = grip + v(-0.02, 0.0, 0.17)
  -- (where an arm from 'shoulder' to 'hand' has its elbow, bent toward 'bend')
  local function elbowOf(shoulder: vector, hand: vector, bend: vector): vector
    local to = hand - shoulder
    local d = math.min(vector.magnitude(to), (upperL + foreL) * 0.999)
    local dir = vector.normalize(to)
    local a = (upperL * upperL - foreL * foreL + d * d) / (2 * d)
    local h = math.sqrt(math.max(upperL * upperL - a * a, 0))
    local out = bend - dir * vector.dot(bend, dir)
    out = if vector.magnitude(out) > 1e-4 then vector.normalize(out) else v(0, -1, 0)
    return shoulder + dir * a + out * h
  end
  for _, side in { 1, -1 } do
    local shoulder: { Bit } = if look.shoulders == "round"
      then { box(PATCH, v(side * 0.01, 0.025, 0.03), v(pads, pads * 0.8, pads * 1.1), 0.9) }
      else { box(PATCH, v(side * 0.015, 0.03, 0.03), v(pads * 1.1, pads * 0.75, pads * 1.15), 0.2),
        box(TRIM, v(side * 0.015, 0.03 + pads * 0.76, 0.03), v(pads * 0.9, 0.012, pads * 0.9), 0.2) }
    local upper: { Bit } = {
      tube(PLATING, { v(0, 0, 0.04), v(0, 0, upperL) }, { aw * 1.05, aw }, 12),
      tube(FRAME, { v(0, 0, upperL - 0.02), v(0, 0, upperL + 0.03) }, { aw * 0.85, aw * 0.85 }, 10),
    }
    for _, bit in shoulder do
      table.insert(upper, bit)
    end
    local fore: { Bit } = {
      tube(PLATING, { v(0, 0, 0.02), v(0, 0, foreL * 0.86) }, { aw * 1.25, aw * 1.1 }, 12),
      box(PATCH, v(side * aw * 0.55, 0, foreL * 0.5), v(aw * 0.75, aw * 1.3, foreL * 0.32), 0.5),
      box(FRAME, v(0, 0, foreL + 0.01), v(aw * 0.9, aw * 0.8, 0.04), 0.5),
    }
    local shoulderF = v(side * tw * 0.55, -tt - 0.02, FZ + tl * 0.4)
    local ms = -side
    local shoulderM = v(ms * (tw + pads * 0.8), MY + tl * 0.7, 0)
    -- (each hand on the gun, the mech's right at its grip: the elbow out and down)
    local hand = if ms > 0 then grip else foregrip
    local elbowM = elbowOf(shoulderM, hand, v(ms, -1, -0.3))
    local upperWay = vector.normalize(elbowM - shoulderM)
    local foreWay = vector.normalize(hand - elbowM)
    table.insert(parts, {
      name = if side > 0 then "arm.right" else "arm.left", late = 0.3, bits = upper, swing = "aim", pivot = chest, parent = "fuselage",
      fighter = pose(shoulderF, v(0, 0, -1), v(0, -1, 0)),
      mech = pose(shoulderM, upperWay, v(0, 0, 1)),
    })
    table.insert(parts, {
      name = if side > 0 then "forearm.right" else "forearm.left", late = 0.34, bits = fore,
      parent = if side > 0 then "arm.right" else "arm.left",
      fighter = pose(shoulderF + v(0, 0, -upperL), v(0, 0, -1), v(0, -1, 0)),
      -- (the hand's end at the hand: the forearm runs from the elbow to it)
      mech = pose(elbowM, foreWay, v(0, 1, 0)),
    })
  end
  -- The gun: a long barrel with a ring at its mouth, a sight on top and a
  -- foregrip under it; under the belly; in both hands, level ahead.
  table.insert(parts, {
    -- (held by the mech's right hand: the fighter's left arm)
    name = "gun", late = 0.55, parent = "forearm.left", mouth = v(0, 0, gunL + 0.04), fires = "gun",
    bits = {
      tube(FRAME, { v(0, 0, gunL * 0.2), v(0, 0, gunL) }, { 0.024, 0.02 }, 10),
      tube(PLATING, { v(0, 0, gunL * 0.92), v(0, 0, gunL + 0.03) }, { 0.032, 0.032 }, 10),
      tube(FRAME, { v(0, 0.06, gunL * 0.05), v(0, 0.06, gunL * 0.3) }, { 0.014, 0.014 }, 8),
      box(PLATING, v(0, -0.01, gunL * 0.12), v(0.04, 0.05, gunL * 0.2), 0.5),
      box(PATCH, v(0, -0.08, 0.0), v(0.02, 0.045, 0.03), 0.4),
      box(FRAME, v(-0.02, -0.045, 0.17), v(0.016, 0.03, 0.02), 0.4),
    },
    fighter = pose(v(0, -tt - 0.09, FZ - tl * 0.3), v(0, 0, 1), v(0, 1, 0)),
    -- (its grip, below its middle, in the right hand)
    mech = pose(grip + v(0, 0.05, -0.02), v(0, 0, 1), v(0, 1, 0)),
  })
  -- (and each swings out round the body as it goes from the one pose to
  -- the other, not through it: so far out at the middle of its way)
  for _, part in parts do
    local mid = (part.fighter.at + part.mech.at) * 0.5 - ARC_MIDDLE
    if part.parent == nil and vector.magnitude(mid) > 0.01 then
      part.arc = vector.normalize(mid) * ARC
    end
  end
  -- (what does not move: a little block inside the fuselage in both, for the frame's own model)
  local core: { Bit } = { box(FRAME, v(0, 0.05, 0.05), v(0.012, 0.012, 0.012)) }
  return { parts = parts, core = core, radius = Frame.RADIUS, muzzle = v(0, -tt - 0.09, FZ + gunL), look = look }
end

return Frame
