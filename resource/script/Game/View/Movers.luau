--!strict
-- Moving parts of a hull (Game/View/Hull's Mover; the owner's, 2026-11-20):
-- each a thing of its own on the hull, posed every frame from what the
-- ship is doing. Only what is seen: the rules know nothing of them.
--
--   local pieces = Movers.Make(built.movers, add)      -- once
--   Movers.Animate(pieces, place, time, dt, state)     -- every frame
--
-- 'state' says what the ship is doing: in warp (or spooling for it),
-- scanning, aiming electronic warfare at something (the way to it, in
-- the hull's own axes), and running a mode (its name: "siege", "triage",
-- "core", "jump"; a mode part opens for its own). 'place' says where the
-- hull is: the point its model's origin is at, its axes, and how big one
-- of its model's units is.
--
-- How each kind moves:
--   antenna   its mast leans back by the ship's lean on a knuckle on its
--             foot, which stays flat on the hull; folds flat in warp;
--             while scanning stands upright and is drawn out half as long
--             again
--   dish      sweeps slowly at rest, quickly while scanning; points at
--   lattice   what electronic warfare is aimed at; parked flat facing
--             ahead in warp
--   radar     turns slowly at rest, fast while scanning; turned to what
--             electronic warfare is aimed at; parked facing ahead in warp
--   ring, drum, collar
--             turn steadily about the hull's length
--   spar      turns steadily about its face's upright
--   fin       a blade swept back on its root by its lean; folds back flat
--             along the hull in warp (a wing's blades closing into a stack)
--   vane      lies aft along the hull; fans out while its mode runs, a
--             lit strip on it while it is open
--   telescope stands straight out, drawn right back into the hull in
--             warp; its tip blinks red, then white, slowly
--   limb      a variable frame's part (Game/View/Frame): swings from its
--             fighter's pose to its mech's while its mode ("mech") runs,
--             and back, each part in its turn ('late'), in about a second
-- Every rate here is mine.

local Hull = require("@lt/Game/View/Hull")

local Movers = {}

-- How far a segmented antenna's sections are out: in warp, at rest and
-- scanning (0: nested all but a little, 1: drawn right out).
local EXTEND = { warp = 0, rest = 0.3, scan = 1 }

-- A telescope's lamps: the seconds of a blink (red, dark, white, dark),
-- and the parts of it each is lit (the owner's "slow blinking,
-- alternating between red and white on each antenna", 2026-11-25).
local BLINK = 4
local RED_FROM, RED_TO, WHITE_FROM, WHITE_TO = 0, 0.3, 0.5, 0.8

-- Where each of a telescope's sections stands up it, out so far (0: all
-- drawn into the hull, the lamp too; 1: right out), and where its tip is.
local function telescopeAt(sections: { { model: Model, length: number } }, extend: number, lamp: number): ({ number }, number)
  local at: { number } = {}
  local out = 0
  local top = 0
  for index, section in sections do
    local inside = -section.length - lamp * 2
    at[index] = inside + (out - inside) * extend
    top = at[index] + section.length
    out += section.length * 0.92
  end
  return at, top
end

-- Where each of a segmented antenna's sections stands up its mast, out so
-- far: each starts a little way up the one below, and further as it
-- slides out of it.
local function sectionsAt(sections: { { model: Model, length: number } }, extend: number): { number }
  local at: { number } = {}
  local y = 0
  for index, section in sections do
    at[index] = y
    y += section.length * (0.12 + 0.75 * extend)
  end
  return at
end

-- ('push': the way a variable frame is pushing itself, in the hull's
-- axes, as long as its push is hard, up to 1: Game/View/Frame's "trail")
export type State = { warp: boolean, scan: boolean, aim: vector?, mode: string?, push: vector? }
export type Place = { at: vector, right: vector, up: vector, look: vector, unit: number }
export type Piece = {
  mover: Hull.Mover,
  object: Object,
  head: Object?,
  glow: Object?,
  -- (how far each eased thing is now)
  lean: number,
  stretch: number,
  yaw: number,
  tilt: number,
  open: number,
  -- (an antenna's: a whip's curl now, and which of its drawings is shown;
  -- a segmented one's sections and how far they are out, 0 to 1)
  curl: number,
  shown: number,
  parts: { Object },
  extend: number,
  -- (a limb's swing now, eased: its axis, as long as its angle)
  swung: vector,
  -- (and where it is drawn now, and how turned: for what hangs on it)
  at: vector, fore: vector, up: vector,
}

-- Make the objects of a hull's moving parts ('add' makes a thing of a
-- model, in the scene).
function Movers.Make(movers: { Hull.Mover }?, add: (model: Model) -> Object): { Piece }
  local pieces: { Piece } = {}
  local list: { Hull.Mover } = movers or {}
  for _, mover in list do
    table.insert(pieces, {
      mover = mover, object = add(mover.model), head = if mover.head then add(mover.head) else nil,
      glow = if mover.glow then add(mover.glow) else nil,
      lean = mover.lean or 0, stretch = 1, yaw = 0, tilt = 0.45, open = 0, curl = mover.curl or 0, shown = 1,
      parts = (function(): { Object }
        local made: { Object } = {}
        local sections: { { model: Model, length: number } } = mover.sections or {}
        for _, section in sections do
          table.insert(made, add(section.model))
        end
        return made
      end)(), extend = if mover.kind == "telescope" then 1 else EXTEND.rest, swung = vector.create(0, 0, 0),
      at = mover.at, fore = mover.fore, up = mover.up,
    })
  end
  return pieces
end

-- (a way turned so far about another: Rodrigues' rule)
local function about(p: vector, k: vector, angle: number): vector
  local c, s = math.cos(angle), math.sin(angle)
  return p * c + vector.cross(k, p) * s + k * (vector.dot(k, p) * (1 - c))
end

-- (so far toward a figure, at most 'rate' a second)
local function toward(now: number, wanted: number, rate: number, dt: number): number
  return now + math.clamp(wanted - now, -rate * dt, rate * dt)
end

-- A turn as a quaternion (w, x, y, z) from a part's fore and up, and back:
-- for swinging a limb between two poses the shortest way.
type Quat = { number }
local function quatOf(fore: vector, up: vector): Quat
  local z = vector.normalize(fore)
  local y = vector.normalize(up - z * vector.dot(up, z))
  local x = vector.cross(y, z)
  local m00, m11, m22 = x.x, y.y, z.z
  local trace = m00 + m11 + m22
  if trace > 0 then
    local s = math.sqrt(trace + 1) * 2
    return { 0.25 * s, (y.z - z.y) / s, (z.x - x.z) / s, (x.y - y.x) / s }
  elseif m00 > m11 and m00 > m22 then
    local s = math.sqrt(1 + m00 - m11 - m22) * 2
    return { (y.z - z.y) / s, 0.25 * s, (y.x + x.y) / s, (z.x + x.z) / s }
  elseif m11 > m22 then
    local s = math.sqrt(1 + m11 - m00 - m22) * 2
    return { (z.x - x.z) / s, (y.x + x.y) / s, 0.25 * s, (z.y + y.z) / s }
  end
  local s = math.sqrt(1 + m22 - m00 - m11) * 2
  return { (x.y - y.x) / s, (z.x + x.z) / s, (z.y + y.z) / s, 0.25 * s }
end
local function slerp(a: Quat, b: Quat, t: number): Quat
  local dot = a[1] * b[1] + a[2] * b[2] + a[3] * b[3] + a[4] * b[4]
  local sign = if dot < 0 then -1 else 1
  dot = math.abs(dot)
  local wa, wb
  if dot > 0.9995 then
    wa, wb = 1 - t, t
  else
    local theta = math.acos(dot)
    local sinT = math.sin(theta)
    wa, wb = math.sin((1 - t) * theta) / sinT, math.sin(t * theta) / sinT
  end
  local q = { wa * a[1] + wb * sign * b[1], wa * a[2] + wb * sign * b[2], wa * a[3] + wb * sign * b[3], wa * a[4] + wb * sign * b[4] }
  local n = math.sqrt(q[1] * q[1] + q[2] * q[2] + q[3] * q[3] + q[4] * q[4])
  return { q[1] / n, q[2] / n, q[3] / n, q[4] / n }
end
-- (what a quaternion turns z and y to: a part's fore and up)
local function axesOf(q: Quat): (vector, vector)
  local w, x, y, z = q[1], q[2], q[3], q[4]
  local fore = vector.create(2 * (x * z + w * y), 2 * (y * z - w * x), 1 - 2 * (x * x + y * y))
  local up = vector.create(2 * (x * y - w * z), 1 - 2 * (x * x + z * z), 2 * (y * z + w * x))
  return fore, up
end
-- How long a variable frame takes to change, s (mine).
Movers.CHANGE = 1.6
-- How much of a change one part's own move takes (mine).
local LIMB_SPAN = 0.45
-- How far a mech's gun arm and head turn to what it fights at the most,
-- and its legs swing back from a full push, radians; how quickly they
-- follow (mine).
local SWING_AIM, SWING_TRAIL, SWING_EASE = 0.8, 0.6, 5

-- A pose as seen from another: where it is and how it is turned in that
-- one's own axes (its x the cross of its up and its fore); and back.
local function toLocal(at: vector, fore: vector, up: vector, p: vector, f: vector, u: vector): (vector, vector, vector)
  local z = vector.normalize(fore)
  local y = vector.normalize(up - z * vector.dot(up, z))
  local x = vector.cross(y, z)
  local d = p - at
  return vector.create(vector.dot(d, x), vector.dot(d, y), vector.dot(d, z)), vector.create(vector.dot(f, x), vector.dot(f, y), vector.dot(f, z)),
    vector.create(vector.dot(u, x), vector.dot(u, y), vector.dot(u, z))
end
local function fromLocal(at: vector, fore: vector, up: vector, p: vector, f: vector, u: vector): (vector, vector, vector)
  local z = vector.normalize(fore)
  local y = vector.normalize(up - z * vector.dot(up, z))
  local x = vector.cross(y, z)
  return at + x * p.x + y * p.y + z * p.z, x * f.x + y * f.y + z * f.z, x * u.x + y * u.y + z * u.z
end

-- A way from 'a' to 'b' so far ('t'): turned from the one to the other,
-- its length from the one to the other, so that what hangs at the end of
-- it goes round what it hangs on, not through it ('aside': the way to go
-- round when the two are opposite).
local function round(a: vector, b: vector, t: number, aside: vector): vector
  local la, lb = vector.magnitude(a), vector.magnitude(b)
  if la < 1e-5 or lb < 1e-5 then
    return a + (b - a) * t
  end
  local da, db = a / la, b / lb
  local angle = math.acos(math.clamp(vector.dot(da, db), -1, 1))
  local axis = vector.cross(da, db)
  if vector.magnitude(axis) < 1e-5 then
    if angle < 1 then
      return a + (b - a) * t
    end
    axis = vector.cross(da, aside)
    if vector.magnitude(axis) < 1e-5 then
      axis = vector.cross(da, vector.create(0, 1, 0))
    end
  end
  local c, s = math.cos(angle * t), math.sin(angle * t)
  local k = vector.normalize(axis)
  local turned = da * c + vector.cross(k, da) * s + k * (vector.dot(k, da) * (1 - c))
  return turned * (la + (lb - la) * t)
end

-- Where a limb that hangs on another is, so far ('t') between its poses:
-- its own poses as seen from its parent's (each in its mode), taken from
-- the one to the other round the parent, and put where the parent is
-- now ('at', 'fore', 'up'). It never leaves the part it hangs on.
function Movers.HungAt(m: Hull.Mover, parent: Hull.Mover, t: number, at: vector, fore: vector, up: vector): (vector, vector, vector)
  local fp, ff, fu = toLocal(parent.at, parent.fore, parent.up, m.at, m.fore, m.up)
  local mp, mf, mu = toLocal(parent.toAt or parent.at, parent.toFore or parent.fore, parent.toUp or parent.up,
    m.toAt or m.at, m.toFore or m.fore, m.toUp or m.up)
  local lf, lu = axesOf(slerp(quatOf(ff, fu), quatOf(mf, mu), t))
  local lp = round(fp, mp, t, vector.create(1, 0, 0))
  return fromLocal(at, fore, up, lp, lf, lu)
end

-- Where a limb is, and how it is turned, so far ('t', 0 to 1) from its fighter's pose to its mech's.
function Movers.LimbAt(m: Hull.Mover, t: number): (vector, vector, vector)
  local toAt, toFore, toUp = m.toAt or m.at, m.toFore or m.fore, m.toUp or m.up
  local fore, up = axesOf(slerp(quatOf(m.fore, m.up), quatOf(toFore, toUp), t))
  -- (out round the body, at the middle of its way)
  local arc = m.arc or vector.create(0, 0, 0)
  return m.at + (toAt - m.at) * t + arc * math.sin(math.pi * t), fore, up
end

-- (an angle's nearest likeness to another, so easing goes the short way round)
local function near(angle: number, to: number): number
  return to + ((angle - to + math.pi) % (2 * math.pi) - math.pi)
end

function Movers.Animate(pieces: { Piece }, place: Place, time: number, dt: number, state: State)
  local function world(p: vector): vector
    return place.right * p.x + place.up * p.y + place.look * p.z
  end
  local function stand(object: Object, at: vector, look: vector, up: vector, size: number?, long: number?)
    object:SetPos(place.at + world(at) * place.unit)
    Object_SetAxes(object, world(look), world(up))
    local s = place.unit * (size or 1)
    object:SetScale(vector.create(s, s * (long or 1), s))
  end
  for _, piece in pieces do
    local m = piece.mover
    local kind = m.kind
    local n, d = m.up, m.fore
    if kind == "antenna" then
      -- (lean: its own, flat in warp, upright scanning; drawn out scanning)
      local wanted = if state.warp then math.pi / 2 * 0.97 elseif state.scan then 0 else (m.lean or 0)
      piece.lean = toward(piece.lean, wanted, 1.4, dt)
      piece.stretch = toward(piece.stretch, if state.scan and not state.warp then 1.5 else 1, 0.9, dt)
      local up = n * math.cos(piece.lean) + d * math.sin(piece.lean)
      local look = d * math.cos(piece.lean) - n * math.sin(piece.lean)
      -- (its foot stays flat on the hull; its mast leans on the knuckle)
      stand(piece.object, m.at, d, n)
      local hinge = m.at + n * (m.headAt or 0)
      local mast = piece.head
      local heads, sections = m.heads, m.sections
      if heads and mast then
        -- (a whip leans by its curl alone: back along the hull in warp, straight up scanning)
        piece.curl = toward(piece.curl, if state.warp then 1 elseif state.scan then 0 else (m.curl or 0), 0.7, dt)
        local step = math.clamp(math.floor(piece.curl * (#heads - 1) + 0.5) + 1, 1, #heads)
        if step ~= piece.shown then
          piece.shown = step
          Object_SetRenderable(mast, heads[step])
        end
        -- (and it leans back on its knuckle by the ship's lean as the other antennas do, further over in warp, upright
        -- scanning: the owner's, of whips that stood up while the rest leaned back)
        piece.lean = toward(piece.lean, if state.warp then math.pi / 2 * 0.85 elseif state.scan then 0 else (m.lean or 0), 1.2, dt)
        local over = piece.lean
        stand(mast, hinge, d * math.cos(over) - n * math.sin(over), n * math.cos(over) + d * math.sin(over))
      elseif sections then
        -- (its sections slide out of one another: drawn right out scanning, nested in warp)
        piece.extend = toward(piece.extend, if state.warp then EXTEND.warp elseif state.scan then EXTEND.scan else EXTEND.rest, 0.6, dt)
        local at = sectionsAt(sections, piece.extend)
        for index, part in piece.parts do
          stand(part, hinge + up * at[index], look, up)
        end
      elseif mast then
        stand(mast, hinge, look, up, 1, piece.stretch)
      end
    elseif kind == "telescope" then
      piece.extend = toward(piece.extend, if state.warp then 0 else 1, 0.7, dt)
      -- (its foot is not drawn: the rod comes straight out of the hull)
      stand(piece.object, m.at, d, n, 0.001)
      local lamp = m.headAt or 0
      local sections: { { model: Model, length: number } } = m.sections or {}
      local at, top = telescopeAt(sections, piece.extend, lamp)
      -- (what is drawn right into the hull is not drawn at all: in warp
      -- the eye's depth is too coarse for a thing three metres across,
      -- and it showed through)
      for index, part in piece.parts do
        stand(part, m.at + n * at[index], d, n, if at[index] + sections[index].length > 0 then 1 else 0.001)
      end
      local t = (time * m.pace / BLINK + m.phase) % 1
      local tip = m.at + n * (top + lamp * 0.7)
      local out = top + lamp * 1.7 > 0
      local red, white = piece.head, piece.glow
      if red then
        stand(red, tip, d, n, if out and t >= RED_FROM and t < RED_TO then 1 else 0.001)
      end
      if white then
        stand(white, tip, d, n, if out and t >= WHITE_FROM and t < WHITE_TO then 1 else 0.001)
      end
    elseif kind == "dish" or kind == "lattice" or kind == "radar" then
      stand(piece.object, m.at, d, n)
      local side = vector.cross(n, d)
      local pace, phase = m.pace, m.phase
      local yaw, tilt, rate = piece.yaw, piece.tilt, 1.5
      if state.warp then
        yaw, tilt = toward(piece.yaw, near(0, piece.yaw), 2, dt), toward(piece.tilt, 0, 1, dt)
      elseif state.aim then
        local w = vector.normalize(state.aim)
        local wantYaw = math.atan2(vector.dot(w, side), vector.dot(w, d))
        local wantTilt = if kind == "radar" then 0 else math.clamp(math.asin(math.clamp(vector.dot(w, n), -1, 1)), -0.25, 1.4)
        yaw, tilt = toward(piece.yaw, near(wantYaw, piece.yaw), 2, dt), toward(piece.tilt, wantTilt, 1, dt)
      elseif kind == "radar" then
        -- (round and round: slowly, or fast while scanning)
        yaw, tilt = piece.yaw + (if state.scan then 4 else 0.6) * pace * dt, toward(piece.tilt, 0, 1, dt)
      else
        local fast = state.scan
        rate = if fast then 3 else 1.5
        local wantYaw = if fast then 1.3 * math.sin(time * 1.7 * pace + phase) else 0.9 * math.sin(time * 0.35 * pace + phase)
        local wantTilt = if fast then 0.5 + 0.35 * math.sin(time * 1.2 * pace + phase) else 0.45 + 0.15 * math.sin(time * 0.25 * pace + phase)
        yaw, tilt = toward(piece.yaw, near(wantYaw, piece.yaw), rate, dt), toward(piece.tilt, wantTilt, rate * 0.6, dt)
      end
      piece.yaw, piece.tilt = yaw, tilt
      local head = piece.head
      if head then
        local facing = d * math.cos(yaw) + side * math.sin(yaw)
        local look = facing * math.cos(tilt) + n * math.sin(tilt)
        local up = n * math.cos(tilt) - facing * math.sin(tilt)
        stand(head, m.at + n * (m.headAt or 0), look, up)
      end
    elseif kind == "fin" then
      -- (a blade swept back by its lean on its root, folded back flat along the hull in warp: a wing's blades so close
      -- into one stack)
      -- (a stabiliser stays as it is: the owner's, "make the stabilizers not fold in warp")
      local folds = state.warp and m.design ~= "stabiliser"
      piece.lean = toward(piece.lean, if folds then math.pi / 2 * 0.96 else (m.lean or 0), 1.2, dt)
      stand(piece.object, m.at, d, n)
      local blade = piece.head
      if blade then
        stand(blade, m.at + n * (m.headAt or 0), d * math.cos(piece.lean) - n * math.sin(piece.lean),
          n * math.cos(piece.lean) + d * math.sin(piece.lean))
      end
    elseif kind == "ring" or kind == "drum" or kind == "collar" then
      local angle = time * (m.rate or 0) + m.phase
      stand(piece.object, m.at, d, about(n, d, angle))
    elseif kind == "spar" then
      local angle = time * (m.rate or 0) + m.phase
      stand(piece.object, m.at, about(d, n, angle), n)
    elseif kind == "limb" then
      -- (the change runs one way or the other; each part swings in its turn, eased)
      piece.open = toward(piece.open, if state.mode ~= nil and state.mode == m.mode then 1 else 0, 1 / Movers.CHANGE, dt)
      -- (each part in its turn: it moves while the change is between its
      -- 'late' and so much after, the last of them ending as the change
      -- does; backward, the last to come is the first to go)
      local late = m.late or 0
      local u = math.clamp((piece.open - late) / LIMB_SPAN, 0, 1)
      local s = u * u * (3 - 2 * u)
      -- (what hangs on another is carried by it: drawn where that is now)
      local parent = if m.parent then pieces[m.parent] else nil
      local at, fore, up
      if parent then
        at, fore, up = Movers.HungAt(m, parent.mover, s, parent.at, parent.fore, parent.up)
      else
        at, fore, up = Movers.LimbAt(m, s)
      end
      -- (as the mech, swung: turned toward what it fights, or swung back
      -- from its push, about its shoulder or hip, eased)
      local swing, pivot = m.swing, m.pivot
      if swing and pivot then
        local want = vector.create(0, 0, 0)
        local aim, push = state.aim, state.push
        if swing == "aim" and aim and state.mode == m.mode and vector.magnitude(aim) > 1e-3 then
          local to = vector.normalize(aim)
          local axis = vector.cross(vector.create(0, 0, 1), to)
          if vector.magnitude(axis) > 1e-4 then
            local angle = math.min(math.acos(math.clamp(to.z, -1, 1)), SWING_AIM)
            want = vector.normalize(axis) * angle
          end
        elseif swing == "trail" and push and state.mode == m.mode and vector.magnitude(push) > 1e-3 then
          -- (the leg's foot swung away from the push: about the axis square to down and the push)
          local axis = vector.cross(vector.create(0, -1, 0), -push)
          if vector.magnitude(axis) > 1e-4 then
            want = vector.normalize(axis) * (math.min(vector.magnitude(push), 1) * SWING_TRAIL)
          end
        end
        piece.swung += (want - piece.swung) * (1 - math.exp(-SWING_EASE * dt))
        local angle = vector.magnitude(piece.swung) * s
        if angle > 1e-4 then
          local k = vector.normalize(piece.swung)
          at = pivot + about(at - pivot, k, angle)
          fore, up = about(fore, k, angle), about(up, k, angle)
        end
      end
      piece.at, piece.fore, piece.up = at, fore, up
      stand(piece.object, at, fore, up)
    elseif kind == "vane" then
      -- (open while its mode runs: eased, slow at either end)
      piece.open = toward(piece.open, if state.mode ~= nil and state.mode == m.mode then 1 else 0, 0.5, dt)
      local t = piece.open * piece.open * (3 - 2 * piece.open)
      local outboard = m.out or vector.create(if m.at.x >= 0 then 1 else -1, 0, 0)
      local swing = t * (m.open or 1)
      local look = d * math.cos(swing) + outboard * math.sin(swing)
      -- (its hinge post fixed on the hull's face, and the fin turning on its end)
      local pivot = m.at + outboard * (m.headAt or 0)
      local fin = piece.head
      if fin then
        stand(piece.object, m.at, d, n)
        stand(fin, pivot, look, n)
      else
        stand(piece.object, pivot, look, n)
      end
      local glow = piece.glow
      if glow then
        stand(glow, pivot, look, n, if piece.open > 0.7 then 1 else 0.001)
      end
    end
  end
end

-- Every way a moving part is posed through all it does (Animate's
-- motions, end to end, and steps between): for asking whether any of it
-- ever meets its hull, or hangs off it (Game/View/Clearance). Each pose
-- is a model, where it stands and which way it looks, in the hull
-- model's own units, and whether it is a part's foot (fixed on the hull)
-- or what moves on it. A telescope, drawn into the hull by its nature,
-- and a frame's limbs, are not swept.
-- (Its models may be anything a mover-like table holds in their places:
-- Game/View/Hull asks it of a part's points before the part is made.)
export type Pose = { model: any, at: vector, look: vector, up: vector, long: number?, foot: boolean }
function Movers.Sweep(m: Hull.Mover): { Pose }
  local out: { Pose } = {}
  local n, d = m.up, m.fore
  local kind = m.kind
  local function put(model: any, at: vector, look: vector, up: vector, foot: boolean, long: number?)
    if model then
      table.insert(out, { model = model, at = at, look = look, up = up, foot = foot, long = long })
    end
  end
  local function leaning(lean: number): (vector, vector)
    return d * math.cos(lean) - n * math.sin(lean), n * math.cos(lean) + d * math.sin(lean)
  end
  if kind == "antenna" then
    put(m.model, m.at, d, n, true)
    local hinge = m.at + n * (m.headAt or 0)
    local rest = m.lean or 0
    local heads, sections = m.heads, m.sections
    if heads then
      -- (its curl and its lean together, scanning to rest to warp)
      local stops = { { 0, 0 }, { (m.curl or 0) / 2, rest / 2 }, { m.curl or 0, rest },
        { ((m.curl or 0) + 1) / 2, (rest + math.pi / 2 * 0.85) / 2 }, { 1, math.pi / 2 * 0.85 } }
      for _, stop in stops do
        local step = math.clamp(math.floor(stop[1] * (#heads - 1) + 0.5) + 1, 1, #heads)
        local look, up = leaning(stop[2])
        put(heads[step], hinge, look, up, false)
      end
    elseif sections then
      for _, stop in { { EXTEND.scan, 0 }, { EXTEND.rest, rest / 2 }, { EXTEND.rest, rest }, { EXTEND.warp, math.pi / 2 * 0.97 },
        { EXTEND.scan, rest } } do
        local look, up = leaning(stop[2])
        local at = sectionsAt(sections, stop[1])
        for index, section in sections do
          put(section.model, hinge + up * at[index], look, up, false)
        end
      end
    else
      for _, stop in { { 0, 1.5 }, { rest / 2, 1.5 }, { rest, 1 }, { (rest + math.pi / 2 * 0.97) / 2, 1 }, { math.pi / 2 * 0.97, 1 } } do
        local look, up = leaning(stop[1])
        put(m.head, hinge, look, up, false, stop[2])
      end
    end
  elseif kind == "dish" or kind == "lattice" or kind == "radar" then
    put(m.model, m.at, d, n, true)
    local side = vector.cross(n, d)
    local tilts: { number } = if kind == "radar" then { 0 } else { -0.25, 0, 0.45, 0.9, 1.4 }
    for step = 0, 11 do
      local yaw = step / 12 * 2 * math.pi
      local facing = d * math.cos(yaw) + side * math.sin(yaw)
      for _, tilt in tilts do
        put(m.head, m.at + n * (m.headAt or 0), facing * math.cos(tilt) + n * math.sin(tilt), n * math.cos(tilt) - facing * math.sin(tilt), false)
      end
    end
  elseif kind == "fin" then
    put(m.model, m.at, d, n, true)
    local rest = m.lean or 0
    local leans: { number } = if m.design == "stabiliser" then { rest } else { rest, (rest + math.pi / 2 * 0.96) / 2, math.pi / 2 * 0.96 }
    for _, lean in leans do
      local look, up = leaning(lean)
      put(m.head, m.at + n * (m.headAt or 0), look, up, false)
    end
  elseif kind == "vane" then
    local outboard = m.out or vector.create(if m.at.x >= 0 then 1 else -1, 0, 0)
    local pivot = m.at + outboard * (m.headAt or 0)
    for _, t in { 0, 0.5, 1 } do
      local swing = t * (m.open or 1)
      local look = d * math.cos(swing) + outboard * math.sin(swing)
      if m.head then
        put(m.model, m.at, d, n, true)
        put(m.head, pivot, look, n, false)
      else
        put(m.model, pivot, look, n, false)
      end
    end
  elseif kind == "ring" or kind == "drum" or kind == "collar" then
    for step = 0, 7 do
      put(m.model, m.at, d, about(n, d, step / 8 * 2 * math.pi), false)
    end
  elseif kind == "spar" then
    for step = 0, 7 do
      put(m.model, m.at, about(d, n, step / 8 * 2 * math.pi), n, false)
    end
  end
  return out
end

-- A hull's moving parts at rest, for a still picture of it (the fitting
-- and information windows): each model, and where it stands and which
-- way it looks, in the hull model's own units and axes.
export type Rest = { model: Model, at: vector, look: vector, up: vector }
function Movers.Rest(movers: { Hull.Mover }?): { Rest }
  local out: { Rest } = {}
  local list: { Hull.Mover } = movers or {}
  for _, m in list do
    local n, d = m.up, m.fore
    if m.kind == "antenna" or m.kind == "fin" then
      local lean = m.lean or 0
      table.insert(out, { model = m.model, at = m.at, look = d, up = n })
      local hinge = m.at + n * (m.headAt or 0)
      local look, up = d * math.cos(lean) - n * math.sin(lean), n * math.cos(lean) + d * math.sin(lean)
      local heads, sections = m.heads, m.sections
      if heads then
        local step = math.clamp(math.floor((m.curl or 0) * (#heads - 1) + 0.5) + 1, 1, #heads)
        table.insert(out, { model = heads[step], at = hinge, look = look, up = up })
      elseif sections then
        local at = sectionsAt(sections, EXTEND.rest)
        for index, section in sections do
          table.insert(out, { model = section.model, at = hinge + up * at[index], look = look, up = up })
        end
      elseif m.head then
        table.insert(out, { model = m.head :: Model, at = hinge, look = look, up = up })
      end
    elseif m.kind == "telescope" then
      -- (right out, its red lamp lit; its foot not drawn)
      local lamp = m.headAt or 0
      local sections: { { model: Model, length: number } } = m.sections or {}
      local at, top = telescopeAt(sections, 1, lamp)
      for index, section in sections do
        table.insert(out, { model = section.model, at = m.at + n * at[index], look = d, up = n })
      end
      if m.head then
        table.insert(out, { model = m.head :: Model, at = m.at + n * (top + lamp * 0.7), look = d, up = n })
      end
    elseif m.kind == "vane" and m.head then
      -- (its post on the hull, and the fin closed on its end)
      table.insert(out, { model = m.model, at = m.at, look = d, up = n })
      table.insert(out, { model = m.head :: Model, at = m.at + (m.out or vector.create(1, 0, 0)) * (m.headAt or 0), look = d, up = n })
    else
      table.insert(out, { model = m.model, at = m.at, look = d, up = n })
      local head = m.head
      if head then
        local tilt = if m.kind == "radar" then 0 else 0.45
        table.insert(out, { model = head, at = m.at + n * (m.headAt or 0), look = d * math.cos(tilt) + n * math.sin(tilt),
          up = n * math.cos(tilt) - d * math.sin(tilt) })
      end
    end
  end
  return out
end

return Movers
