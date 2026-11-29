--!strict
-- Whether a hull's moving parts keep clear of it, and stand on it (the
-- owner, 2026-11-29: dishes and antennas "can end up clipped inside ship
-- geometry, or hanging off the hull"). Asked of the hull as it is
-- finished and of each part as it is drawn, through everything it does
-- (Game/View/Movers.Sweep): a dish turned every way it turns, an antenna
-- through its lean from upright to folded flat, a ring right round.
--
--   local hull = Clearance.Hull(built.meshes)
--   local report = Clearance.Part(hull, mover)   -- how much of it is in the hull, how much of its foot hangs
--
-- What is in the hull is told by looking up through its faces: each face
-- crossed above a point counts one way or the other by which way it
-- looks, and a point is inside where they do not come to nothing (so
-- plates laid over one another are inside where any of them is).

local Hull = require("@lt/Game/View/Hull")
local Movers = require("@lt/Game/View/Movers")
local Plates = require("@lt/Game/View/Plates")
local Shape = require("@lt/Tool/Mesh/Shape")

local Clearance = {}

-- How many points of a part's model are asked about, at the most.
Clearance.POINTS = 240
-- How deep under its face a point of a part has to be to be in the hull,
-- and not lying on it (a whip folded along it, a fin's root against it):
-- in halves of the hull's size.
Clearance.DEEP = 0.006

export type Solid = { inside: (p: vector) -> boolean, size: number }

-- A finished hull, to be asked whether a point is in it.
function Clearance.Hull(meshes: { Mesh }): Solid
  local parts: { Shape.Part } = {}
  local lower, upper = vector.create(math.huge, math.huge, math.huge), vector.create(-math.huge, -math.huge, -math.huge)
  for _, mesh in meshes do
    local vertices, indices = mesh.vertices, mesh.indices
    local count = vertices:Size()
    local points: { number } = table.create(count * 3)
    for index = 0, count - 1 do
      local p = vertices:Get(index).p
      points[3 * index + 1], points[3 * index + 2], points[3 * index + 3] = p.x, p.y, p.z
      lower, upper = vector.min(lower, p), vector.max(upper, p)
    end
    local faces: { number } = table.create(indices:Size())
    for at = 0, indices:Size() - 1 do
      faces[at + 1] = indices:Get(at) + 1
    end
    table.insert(parts, { name = "", material = "", points = points, faces = faces })
  end
  local caster = Shape.Cast(parts)
  return {
    size = vector.magnitude(upper - lower) / 2,
    inside = function(p: vector): boolean
      local heights, ups = caster.Cross(p.x, p.z)
      local winding = 0
      for index, height in heights do
        if height > p.y then
          winding += if ups[index] then 1 else -1
        end
      end
      return winding ~= 0
    end,
  }
end

-- A model's points, in its own frame: some of them, evenly, where it has
-- many (nothing, for a model whose meshes are not known).
local sampled: { [Model]: { vector } } = {}
setmetatable(sampled :: any, { __mode = "k" })
local function pointsOf(model: Model): { vector }
  local had = sampled[model]
  if had then
    return had
  end
  local out: { vector } = {}
  local all = 0
  local meshes: { Mesh } = Plates.MeshesOf(model) or {}
  for _, mesh in meshes do
    all += mesh.vertices:Size()
  end
  local step = math.max(1, math.floor(all / Clearance.POINTS))
  local seen = 0
  for _, mesh in meshes do
    local vertices = mesh.vertices
    for index = 0, vertices:Size() - 1 do
      if seen % step == 0 then
        table.insert(out, vertices:Get(index).p)
      end
      seen += 1
    end
  end
  sampled[model] = out
  return out
end

export type Report = {
  inside: number,     -- of the points of what moves, in all its poses, how many were in the hull
  asked: number,      -- and of how many
  hanging: number,    -- of the points under its foot, how many had no hull under them
  under: number,      -- and of how many
  worst: string?,     -- in words, the first pose it went into the hull in
}

-- A moving part asked of a hull: through every pose it takes, how much of
-- what moves is in the hull; and how much of its foot has no hull under it.
function Clearance.Part(hull: Solid, mover: Hull.Mover): Report
  local report: Report = { inside = 0, asked = 0, hanging = 0, under = 0, worst = nil }
  for number, pose in Movers.Sweep(mover) do
    local up, look = pose.up, pose.look
    local right = vector.cross(up, look)
    local long = pose.long or 1
    local points = pointsOf(pose.model)
    local function world(p: vector): vector
      return pose.at + right * p.x + up * (p.y * long) + look * p.z
    end
    if pose.foot then
      -- (its sole: the points of it lowest on its upright, each with hull
      -- a little under it)
      local low, high = math.huge, -math.huge
      for _, p in points do
        low, high = math.min(low, p.y), math.max(high, p.y)
      end
      local sole = low + 0.02 * (high - low) + 1e-6
      local gap = math.max(0.15 * (high - low), 1e-4)
      for _, p in points do
        if p.y <= sole then
          report.under += 1
          local at = world(p)
          if not (hull.inside(at - up * (gap * 0.25)) or hull.inside(at - up * gap)) then
            report.hanging += 1
          end
        end
      end
    else
      -- (into it, not lying on it: deeper than a sliver under the face
      -- the part stands on, whichever way the face looks)
      local deep = Clearance.DEEP * hull.size
      local into = 0
      for _, p in points do
        report.asked += 1
        local at = world(p)
        if hull.inside(at) and hull.inside(at + mover.up * deep) then
          into += 1
        end
      end
      report.inside += into
      if into > 0 and report.worst == nil then
        report.worst = `pose {number}: {into} of {#points} points in the hull`
      end
    end
  end
  return report
end

-- Whether a part is clear and standing: none of what moves in the hull
-- (but a sliver, 'into' of it), and all but 'off' of its sole on it.
function Clearance.Clear(report: Report, into: number?, off: number?): boolean
  local inside = if report.asked > 0 then report.inside / report.asked else 0
  local hanging = if report.under > 0 then report.hanging / report.under else 0
  return inside <= (into or 0.005) and hanging <= (off or 0.1)
end

-- Which of a hull's moving parts meet another as they move: every pair
-- of parts any point of one comes within 'gap' of a point of the other,
-- in any of their poses (a dish turning into a ring's spokes). Each pair
-- as two places in the list, once.
function Clearance.Clashes(movers: { Hull.Mover }, gap: number): { { number } }
  local cells: { [string]: { { at: vector, part: number } } } = {}
  local function key(x: number, y: number, z: number): string
    return `{x} {y} {z}`
  end
  for index, mover in movers do
    for _, pose in Movers.Sweep(mover) do
      if not pose.foot then
        local up, look = pose.up, pose.look
        local right = vector.cross(up, look)
        local long = pose.long or 1
        for _, p in pointsOf(pose.model) do
          local at = pose.at + right * p.x + up * (p.y * long) + look * p.z
          local k = key(math.floor(at.x / gap), math.floor(at.y / gap), math.floor(at.z / gap))
          local cell = cells[k]
          if cell == nil then
            cell = {}
            cells[k] = cell
          end
          table.insert(cell, { at = at, part = index })
        end
      end
    end
  end
  local met: { [string]: boolean } = {}
  local out: { { number } } = {}
  for k, cell in cells do
    local x, y, z = string.match(k, "(%-?%d+) (%-?%d+) (%-?%d+)")
    local cx, cy, cz = tonumber(x) :: number, tonumber(y) :: number, tonumber(z) :: number
    for dx = -1, 1 do
      for dy = -1, 1 do
        for dz = -1, 1 do
          local near = cells[key(cx + dx, cy + dy, cz + dz)]
          if near then
            for _, one in cell do
              for _, other in near do
                if one.part < other.part and vector.magnitude(one.at - other.at) < gap then
                  local pair = `{one.part} {other.part}`
                  if not met[pair] then
                    met[pair] = true
                    table.insert(out, { one.part, other.part })
                  end
                end
              end
            end
          end
        end
      end
    end
  end
  return out
end

-- A hull's faces, for asking about its surface: each face's three corners
-- and its paint (the paint of its first corner), and the way it looks,
-- out of the hull. Built from finished meshes (the engine's faces go round
-- the other way from a file's: 'wound' says which, 1 a file's, -1 the
-- engine's), or from what Game/View/Remodel read.
export type Surface = { corners: { vector }, paints: { number }, looks: { vector }, size: number? }
function Clearance.SurfaceOf(meshes: { Mesh }): Surface
  local surface: Surface = { corners = {}, paints = {}, looks = {} }
  for _, mesh in meshes do
    local vertices, indices = mesh.vertices, mesh.indices
    for at = 0, indices:Size() - 3, 3 do
      local a, b, c = vertices:Get(indices:Get(at)), vertices:Get(indices:Get(at + 1)), vertices:Get(indices:Get(at + 2))
      table.insert(surface.corners, a.p)
      table.insert(surface.corners, b.p)
      table.insert(surface.corners, c.p)
      table.insert(surface.paints, math.floor(a.v))
      -- (the engine's faces go round clockwise seen from outside)
      local n = vector.cross(c.p - a.p, b.p - a.p)
      table.insert(surface.looks, if vector.magnitude(n) > 0 then vector.normalize(n) else n)
    end
  end
  return surface
end
function Clearance.SurfaceRead(parts: { { points: { number }, faces: { number }, tags: { number } } }): Surface
  local surface: Surface = { corners = {}, paints = {}, looks = {} }
  for _, part in parts do
    local p, f = part.points, part.faces
    for at = 1, #f, 3 do
      local corners: { vector } = {}
      for k = 0, 2 do
        local i = f[at + k]
        table.insert(corners, vector.create(p[3 * i - 2], p[3 * i - 1], p[3 * i]))
      end
      for _, q in corners do
        table.insert(surface.corners, q)
      end
      table.insert(surface.paints, math.floor(part.tags[f[at]]))
      local n = vector.cross(corners[2] - corners[1], corners[3] - corners[1])
      table.insert(surface.looks, if vector.magnitude(n) > 0 then vector.normalize(n) else n)
    end
  end
  return surface
end

export type Mouth = { at: vector, radius: number, outline: { { p: vector, u: number, v: number } } }

-- The flat of the surface about a face (by its number: the first of its
-- corners is corners[3 * face - 2]): every face joined to it, edge to
-- edge, that lies in its plane and looks its way.
-- (points a hair apart are one point: a hull's plates meet with seams a
-- hair wide, and their faces are of one flat across them; 'hair' is how
-- far that is, a thousandth of the surface's size)
local hair = 1e-4
local function keyOf(p: vector): string
  return `{math.floor(p.x / hair + 0.5)} {math.floor(p.y / hair + 0.5)} {math.floor(p.z / hair + 0.5)}`
end
local function measured(surface: Surface): number
  local size = surface.size
  if size == nil then
    local lo, hi = vector.create(math.huge, math.huge, math.huge), vector.create(-math.huge, -math.huge, -math.huge)
    for _, p in surface.corners do
      lo, hi = vector.min(lo, p), vector.max(hi, p)
    end
    size = math.max(vector.magnitude(hi - lo), 1e-9)
    surface.size = size
  end
  return size :: number
end
-- ('bent': how far from flat it may be, a share of the surface's size: a
-- bent hull's faces are not quite flat; and the way its faces look may
-- turn so far across it. A hair, if not said. 'samePaint': only faces of
-- the paint of the first.)
function Clearance.Flat(surface: Surface, face: number, among: { [number]: boolean }?, bent: number?, samePaint: boolean?): { number }
  hair = measured(surface) * 1e-3
  local flat = if bent then measured(surface) * bent else hair
  local corners, looks = surface.corners, surface.looks
  local n = looks[face]
  -- (faces by the points they have, among those that look its way near enough)
  local byPoint: { [string]: { number } } = {}
  for f = 1, #looks do
    if (among == nil or among[f]) and vector.dot(looks[f], n) > (if bent then 0.9 else 0.985)
      and (not samePaint or surface.paints[f] == surface.paints[face]) then
      for k = 0, 2 do
        local key = keyOf(corners[3 * f - 2 + k])
        byPoint[key] = byPoint[key] or {}
        table.insert(byPoint[key], f)
      end
    end
  end
  -- (out from it, face to face: each next one in the plane of the one it
  -- is reached from, and looking its way, so that a gently bent flat is
  -- one; points a hair apart either side of a cell's edge are one)
  local seen: { [number]: boolean } = { [face] = true }
  local out = { face }
  local at = 1
  while at <= #out and #out < 20000 do
    local f = out[at]
    at += 1
    local nf, cf = looks[f], corners[3 * f - 2]
    for k = 0, 2 do
      local p = corners[3 * f - 2 + k]
      local cx, cy, cz = math.floor(p.x / hair + 0.5), math.floor(p.y / hair + 0.5), math.floor(p.z / hair + 0.5)
      for dx = -1, 1 do
        for dy = -1, 1 do
          for dz = -1, 1 do
            local near: { number } = byPoint[`{cx + dx} {cy + dy} {cz + dz}`] or {}
            for _, other in near do
              if not seen[other] and vector.dot(looks[other], nf) > (if bent then 0.985 else 0.999)
                and math.abs(vector.dot(corners[3 * other - 2] - cf, nf)) < flat then
                seen[other] = true
                table.insert(out, other)
              end
            end
          end
        end
      end
    end
  end
  return out
end

-- An engine's mouth across a flat: its outline (the edge of the flat,
-- gone round, drawn in toward its middle by 'inset'), where its middle
-- is, a hair out from it, and how big it is (Game/View/Hull's Exhaust).
function Clearance.Mouth(surface: Surface, faces: { number }, inset: number?): Mouth?
  local corners = surface.corners
  if #faces == 0 then
    return nil
  end
  -- (its middle, by area)
  local middle = vector.create(0, 0, 0)
  local area = 0
  for _, f in faces do
    local a, b, c = corners[3 * f - 2], corners[3 * f - 1], corners[3 * f]
    local w = vector.magnitude(vector.cross(b - a, c - a)) / 2
    middle += (a + b + c) / 3 * w
    area += w
  end
  if area <= 0 then
    return nil
  end
  middle /= area
  -- (its ways across and up, laid flat on it)
  local look = vector.create(0, 0, 0)
  for _, f in faces do
    look += surface.looks[f]
  end
  look = vector.normalize(look)
  local across = vector.create(1, 0, 0) - look * look.x
  across = if vector.magnitude(across) > 1e-4 then vector.normalize(across) else vector.create(0, 1, 0)
  local up = vector.normalize(vector.cross(look, across))
  -- Its outline: round the outside of all its points, as they lie on it
  -- (an engine's opening is round or a rounded box: what is round the
  -- outside of it is it).
  type Flat2 = { x: number, y: number }
  local flats: { Flat2 } = {}
  for _, f in faces do
    for k = 0, 2 do
      local q = corners[3 * f - 3 + k + 1] - middle
      table.insert(flats, { x = vector.dot(q, across), y = vector.dot(q, up) })
    end
  end
  table.sort(flats, function(a: Flat2, b: Flat2): boolean
    return if a.x ~= b.x then a.x < b.x else a.y < b.y
  end)
  local function turn(o: Flat2, a: Flat2, b: Flat2): number
    return (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x)
  end
  local hull: { Flat2 } = {}
  for _, p in flats do
    while #hull >= 2 and turn(hull[#hull - 1], hull[#hull], p) <= 0 do
      table.remove(hull)
    end
    table.insert(hull, p)
  end
  local lower = #hull + 1
  for index = #flats - 1, 1, -1 do
    local p = flats[index]
    while #hull >= lower and turn(hull[#hull - 1], hull[#hull], p) <= 0 do
      table.remove(hull)
    end
    table.insert(hull, p)
  end
  table.remove(hull)
  if #hull < 3 then
    return nil
  end
  local keep = 1 - (inset or 0.15)
  local lowA, highA, lowU, highU = math.huge, -math.huge, math.huge, -math.huge
  for _, p in hull do
    lowA, highA = math.min(lowA, p.x * keep), math.max(highA, p.x * keep)
    lowU, highU = math.min(lowU, p.y * keep), math.max(highU, p.y * keep)
  end
  local outline: { { p: vector, u: number, v: number } } = {}
  for _, p in hull do
    local x, y = p.x * keep, p.y * keep
    table.insert(outline, { p = across * x + up * y, u = (x - lowA) / math.max(highA - lowA, 1e-9),
      v = (y - lowU) / math.max(highU - lowU, 1e-9) })
  end
  -- (a hair out from the face, as the generator's are)
  local out = look * (0.004 * math.max(highA - lowA, highU - lowU))
  return { at = middle + out, radius = math.min(highA - lowA, highU - lowU) / 2 * 1.25, outline = outline }
end

-- Engines for a hull that has none said: the flats at its stern that look
-- aft and are open behind, those painted to burn first and then the
-- broadest, 'count' of them, none on another. (Game/View/Hull, for a hull
-- drawn from a file with no engine's mouth in it.)
function Clearance.Engines(surface: Surface, count: number): { Mouth }
  local corners, looks, paints = surface.corners, surface.looks, surface.paints
  local low, high = math.huge, -math.huge
  for _, p in corners do
    low, high = math.min(low, p.z), math.max(high, p.z)
  end
  local aft: { [number]: boolean } = {}
  local list: { number } = {}
  for f = 1, #looks do
    local c = (corners[3 * f - 2] + corners[3 * f - 1] + corners[3 * f]) / 3
    if looks[f].z < -0.95 and c.z < low + (high - low) * 0.5 then
      aft[f] = true
      table.insert(list, f)
    end
  end
  -- (each flat from its face that looks most nearly aft: not from a bevel at its edge)
  table.sort(list, function(a: number, b: number): boolean
    return looks[a].z < looks[b].z
  end)
  -- (open behind: nothing of the hull aft of its middle)
  local pick = Clearance.Picker({}, corners)
  type Found = { mouth: Mouth, score: number, area: number }
  local found: { Found } = {}
  local done: { [number]: boolean } = {}
  for _, f in list do
    if not done[f] then
      local flat = Clearance.Flat(surface, f, aft, 0.004, true)
      local area, burning = 0, 0
      for _, g in flat do
        done[g] = true
        local a, b, c = corners[3 * g - 2], corners[3 * g - 1], corners[3 * g]
        local w = vector.magnitude(vector.cross(b - a, c - a)) / 2
        area += w
        if paints[g] == 3 or paints[g] == 5 then
          burning += w
        end
      end
      local mouth = Clearance.Mouth(surface, flat, 0.15)
      if mouth and area > 0 then
        -- (nothing of the hull close behind it: within a few of its own widths)
        local behind = pick(mouth.at + vector.create(0, 0, -1e-3 * (high - low)), vector.create(0, 0, -1))
        if behind == nil or behind > mouth.radius * 4 then
          table.insert(found, { mouth = mouth, area = area, score = area + (if burning > area * 0.5 then 1e6 else 0) })
        end
      end
    end
  end
  table.sort(found, function(a: Found, b: Found): boolean
    return a.score > b.score
  end)
  local out: { Mouth } = {}
  for _, one in found do
    if #out >= count then
      break
    end
    local free = true
    for _, other in out do
      if vector.magnitude(other.at - one.mouth.at) < (other.radius + one.mouth.radius) * 0.8 then
        free = false
      end
    end
    -- (nothing much smaller than the biggest: a step's edge is not an engine)
    if free and one.mouth.radius > 0 and (#out == 0 or one.area > found[1].area * 0.08) then
      table.insert(out, one.mouth)
    end
  end
  return out
end

-- Where a line from 'origin' along 'way' first meets a finished hull:
-- how far along it (in lengths of 'way'), the point and the way the face
-- there looks (out toward where the line came from); nil if it misses.
-- (The hull browser's placing, Hull.Placed: what the mouse is on.) The
-- faces are sorted into a grid once, and the line walks through it.
-- (Or of faces already gathered, three corners each: 'given'. The face
-- met is the fourth answer, numbered as Clearance.Surface numbers them.)
export type Picker = (origin: vector, way: vector) -> (number?, vector, vector, number)
function Clearance.Picker(meshes: { Mesh }, given: { vector }?): Picker
  local corners: { vector } = given or {}
  local lower, upper = vector.create(math.huge, math.huge, math.huge), vector.create(-math.huge, -math.huge, -math.huge)
  if given == nil then
    for _, mesh in meshes do
      local vertices, indices = mesh.vertices, mesh.indices
      for at = 0, indices:Size() - 3, 3 do
        for k = 0, 2 do
          table.insert(corners, vertices:Get(indices:Get(at + k)).p)
        end
      end
    end
  end
  for _, p in corners do
    lower, upper = vector.min(lower, p), vector.max(upper, p)
  end
  local N = 24
  local size = vector.max(upper - lower, vector.create(1e-6, 1e-6, 1e-6))
  local cell = size / N
  local cells: { [number]: { number } } = {}
  local function index(i: number, j: number, k: number): number
    return (i * N + j) * N + k
  end
  for face = 1, #corners, 3 do
    local a, b, c = corners[face], corners[face + 1], corners[face + 2]
    local lo = (vector.min(a, vector.min(b, c)) - lower) / cell
    local hi = (vector.max(a, vector.max(b, c)) - lower) / cell
    for i = math.clamp(math.floor(lo.x), 0, N - 1), math.clamp(math.floor(hi.x), 0, N - 1) do
      for j = math.clamp(math.floor(lo.y), 0, N - 1), math.clamp(math.floor(hi.y), 0, N - 1) do
        for k = math.clamp(math.floor(lo.z), 0, N - 1), math.clamp(math.floor(hi.z), 0, N - 1) do
          local key = index(i, j, k)
          local list = cells[key]
          if list == nil then
            list = {}
            cells[key] = list
          end
          table.insert(list, face)
        end
      end
    end
  end
  -- (a line and a face: Moller and Trumbore's way)
  local function hit(origin: vector, way: vector, face: number): number?
    local a, b, c = corners[face], corners[face + 1], corners[face + 2]
    local e1, e2 = b - a, c - a
    local p = vector.cross(way, e2)
    local det = vector.dot(e1, p)
    if math.abs(det) < 1e-12 then
      return nil
    end
    local inv = 1 / det
    local s = origin - a
    local u = vector.dot(s, p) * inv
    if u < 0 or u > 1 then
      return nil
    end
    local q = vector.cross(s, e1)
    local w = vector.dot(way, q) * inv
    if w < 0 or u + w > 1 then
      return nil
    end
    local t = vector.dot(e2, q) * inv
    return if t > 0 then t else nil
  end
  return function(origin: vector, way: vector): (number?, vector, vector, number)
    -- (into the grid's box first)
    local t0, t1 = 0, math.huge
    for _, axis in { "x", "y", "z" } do
      local o, d = (origin :: any)[axis] :: number, (way :: any)[axis] :: number
      local lo, hi = (lower :: any)[axis] :: number, (upper :: any)[axis] :: number
      if math.abs(d) < 1e-12 then
        if o < lo or o > hi then
          return nil, origin, way, 0
        end
      else
        local a, b = (lo - o) / d, (hi - o) / d
        if a > b then
          a, b = b, a
        end
        t0, t1 = math.max(t0, a), math.min(t1, b)
      end
    end
    if t0 > t1 then
      return nil, origin, way, 0
    end
    -- (then cell by cell along the line, the nearest face met in each)
    local start = origin + way * t0
    local at = (start - lower) / cell
    local i, j, k = math.clamp(math.floor(at.x), 0, N - 1), math.clamp(math.floor(at.y), 0, N - 1), math.clamp(math.floor(at.z), 0, N - 1)
    local step = vector.create(if way.x > 0 then 1 else -1, if way.y > 0 then 1 else -1, if way.z > 0 then 1 else -1)
    local function edge(n: number, s: number, o: number, d: number, c: number, lo: number): number
      if math.abs(d) < 1e-12 then
        return math.huge
      end
      local boundary = lo + (n + (if s > 0 then 1 else 0)) * c
      return (boundary - o) / d
    end
    local tx = edge(i, step.x, origin.x, way.x, cell.x, lower.x)
    local ty = edge(j, step.y, origin.y, way.y, cell.y, lower.y)
    local tz = edge(k, step.z, origin.z, way.z, cell.z, lower.z)
    local dx, dy, dz = math.abs(cell.x / way.x), math.abs(cell.y / way.y), math.abs(cell.z / way.z)
    local best: number? = nil
    local bestFace = 0
    for _ = 1, 3 * N do
      local list = cells[index(i, j, k)]
      if list then
        for _, face in list do
          local t = hit(origin, way, face)
          if t and (best == nil or t < best) then
            best, bestFace = t, face
          end
        end
      end
      local leave = math.min(tx, ty, tz)
      -- (a face met before the line leaves this cell is the nearest)
      if best and best <= leave then
        break
      end
      if tx <= ty and tx <= tz then
        i += step.x
        tx += dx
      elseif ty <= tz then
        j += step.y
        ty += dy
      else
        k += step.z
        tz += dz
      end
      if i < 0 or j < 0 or k < 0 or i >= N or j >= N or k >= N then
        break
      end
    end
    if best == nil then
      return nil, origin, way, 0
    end
    local a, b, c = corners[bestFace], corners[bestFace + 1], corners[bestFace + 2]
    local n = vector.normalize(vector.cross(b - a, c - a))
    if vector.dot(n, way) > 0 then
      n = -n
    end
    return best, origin + way * (best :: number), n, (bestFace + 2) // 3
  end
end

-- Generated hulls with every kind of moving part on them, asked of: for
-- each seed from 'from', 'count' of them, at each size of 'sizes' (Hull.
-- SIZES), how many parts of each kind there were, how many went into
-- the hull and how many hung off it ('only': of those kinds alone). In
-- lines of words, and the worst few by name. (For measuring the generator's placing: GameDebug and the
-- hull browser's scripts.)
function Clearance.Survey(from: number, count: number, sizes: { number }?, only: { string }?): string
  local detail: Hull.Detail = { antennas = true, dishes = true, rotors = true, fins = true, lights = true, moving = true }
  type Tally = { parts: number, inside: number, hanging: number }
  local tally: { [string]: Tally } = {}
  local bad: { string } = {}
  local clashes = 0
  for seed = from, from + count - 1 do
    local wanted: { number } = sizes or { 2, 4, 6 }
    for _, size in wanted do
      local steps, decks = Hull.GrownSize(size)
      local made = Hull.Grown(seed, steps, decks, "civil", nil, detail)
      local hull = Clearance.Hull(made.meshes)
      local movers: { Hull.Mover } = made.movers or {}
      for _, pair in Clearance.Clashes(movers, hull.size * 0.004) do
        local one, other = movers[pair[1]], movers[pair[2]]
        if (only == nil or table.find(only, one.kind) or table.find(only, other.kind)) and one.kind ~= "fin" and other.kind ~= "fin" then
          clashes += 1
          if #bad < 24 then
            table.insert(bad, string.format("  seed %d size %d: part %d %s meets part %d %s", seed, size, pair[1], one.kind, pair[2], other.kind))
          end
        end
      end
      for index, mover in movers do
        local name = mover.kind .. (if mover.design then "." .. mover.design else "")
        if only and not table.find(only, mover.kind) then
          continue
        end
        local t = tally[name] or { parts = 0, inside = 0, hanging = 0 }
        tally[name] = t
        t.parts += 1
        local report = Clearance.Part(hull, mover)
        local into = if report.asked > 0 then report.inside / report.asked else 0
        local off = if report.under > 0 then report.hanging / report.under else 0
        if into > 0.005 then
          t.inside += 1
        end
        if off > 0.1 then
          t.hanging += 1
        end
        if (into > 0.005 or off > 0.1) and #bad < 24 then
          table.insert(bad, string.format("  seed %d size %d part %d %s at (%.2f %.2f %.2f): %.0f%% in the hull, %.0f%% of its foot off it",
            seed, size, index, name, mover.at.x, mover.at.y, mover.at.z, into * 100, off * 100))
        end
      end
    end
  end
  local lines: { string } = {}
  local names: { string } = {}
  for name in tally do
    table.insert(names, name)
  end
  table.sort(names)
  for _, name in names do
    local t = tally[name]
    table.insert(lines, string.format("%-18s %4d parts  %4d into the hull  %4d hanging", name, t.parts, t.inside, t.hanging))
  end
  table.insert(lines, `pairs of parts (not fins) that meet as they move: {clashes}`)
  table.insert(lines, "worst:")
  for _, line in bad do
    table.insert(lines, line)
  end
  return table.concat(lines, "\n")
end

return Clearance
