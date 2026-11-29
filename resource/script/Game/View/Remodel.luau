--!strict
-- A hull written out for Blender, and brought back from it (the owner,
-- 2026-11-29: to tweak the game's hulls in Blender, a hull browser that
-- exports them, and the hull builder taking the model back in).
--
-- Written (Remodel.Write): a .glb of the hull as it is finished, its
-- every surface at its real size, in metres:
--   * one object for each way it is lit and each paint, named so
--     ("plates.plating", "skin.frame", "apart.lit"), in a material by
--     the paint's name: plating, patch, frame, lit, trim, fire,
--     lamp.red, lamp.green, lamp.white. "plates" are lit as plates are,
--     worn along their bevels; "skin" as a smooth skin; "apart" as a
--     skin that does not shade the hull about it. Each point's normal
--     is kept, and its tone (how a plate differs from the next) is its
--     first uv's u;
--   * its hardpoints as empties, "turret.1.1" and "turret.1.2" the two
--     mounts of its first turret ("launcher.N.M" for launchers), each
--     with its Z axis (in Blender) out of the hull, the way the mount
--     stands, and its Y axis toward the bow;
--   * its engines as flat faces across their openings, "engine.N" in
--     the material "mouth": the nozzle and fire are drawn to fit the
--     outline of each (Game/View/Effects' Thrust).
--   * its dishes, antennas, rings, drums, spars and vane fans placed by
--     hand (Game/View/Hull's Placed),
--     each an empty standing where its foot is, its Z axis (in Blender)
--     out of the hull and its Y toward what it faces, named for what it
--     is and how it is made: "antenna.rod.2 s0.08 h0.0024 l30 white n4
--     twin" (its kind and design, which one, then its size, height, lean
--     in degrees (a vane fan's spread too), its lamp, its
--     sections (a fan's vanes), how fast it turns (r), and "twin" for one
--     with a twin across the centre line). Scaled in Blender, it is made
--     bigger.
-- All of it hangs on one empty named for the hull, scaled so that what
-- is under it is in metres. Its other moving parts are not written: they
-- are made as they always are.
--
-- Brought back (Remodel.Read): a hull with a file at
-- resource/model/hulls/<its id>.glb is drawn from that file in place of
-- its design (Game/View/Hull), in its people's paint or any other, its
-- hardpoints where the file's empties are and its engines where its
-- mouths are. Where the file has no hardpoints, or no engines, those
-- of the design are kept. An object whose name is not one of the three
-- ways a surface is lit is a skin; one whose material is not a paint
-- has its paint guessed (Tool/Mesh/Shape.Paint).
--
-- In the file the bow is along -Z and the back +Y, as Blender writes a
-- glTF (and as Game/View/Imported reads one): in Blender, the bow is
-- along +Y and the back +Z.

local File = require("@lt/Tool/Mesh/File")
local Glb = require("@lt/Tool/Mesh/Glb")
local Shape = require("@lt/Tool/Mesh/Shape")

local Remodel = {}

Remodel.FOLDER = "resource/model/hulls/"
Remodel.OUT = "cache/hulls-export/"

-- The paints by number (Game/View/Plates: plating 0 to lamps 6 to 8).
Remodel.PAINTS = { "plating", "patch", "frame", "lit", "trim", "fire", "lamp.red", "lamp.green", "lamp.white" }
local PAINT_OF: { [string]: number } = {}
for index, name in Remodel.PAINTS do
  PAINT_OF[name] = index - 1
end
local KINDS: { [string]: boolean } = { plates = true, skin = true, apart = true }
-- (the kinds of moving part placed by hand, written as empties)
local PLACED: { [string]: boolean } = { dish = true, radar = true, lattice = true, antenna = true, ring = true, drum = true, spar = true,
  vane = true, collar = true }
-- (a tone for what was made in Blender, which has none: the middle one)
local TONE = 0.485

export type Mount = { at: vector, up: vector, fore: vector? }
export type Hardpoint = { Mount }
export type Rim = { p: vector, u: number, v: number }
export type Exhaust = { at: vector, radius: number, outline: { Rim }? }
export type Surface = { kind: string, points: { number }, normals: { number }, tags: { number }, faces: { number } }

-- What a hull is, to be written: its surfaces as finished, and its
-- hardpoints and engines, all in its own units; and how many metres a
-- unit of it is drawn, and the colour of each paint for Blender to
-- show (by paint number, from 0).
export type Hull = {
  surfaces: { { mesh: Mesh, kind: string } },
  turrets: { Hardpoint },
  launchers: { Hardpoint },
  engines: { Exhaust },
  metres: number,
  colours: { [number]: { number } },
  -- (and its parts placed by hand, if it has them, and how far its middle
  -- is from its ends, in its units, that they are measured in halves of)
  parts: { Placed }?,
  radius: number?,
}

-- What is brought back: in the hull's own units, as it is drawn (its
-- bow +Z, its back +Y). 'turrets', 'launchers' and 'engines' are nil
-- where the file has none.
export type Read = {
  surfaces: { Surface },
  turrets: { Hardpoint }?,
  launchers: { Hardpoint }?,
  engines: { Exhaust }?,
  -- (every part that is not lit, for asking whether a point is inside it)
  solid: { Shape.Part },
  -- Its dishes and antennas placed by hand, where it has any (in halves of
  -- its length, as Game/View/Hull's Placed are).
  parts: { Placed }?,
}

export type Placed = { kind: string, design: string?, at: { number }, up: { number }, fore: { number }, size: number, height: number,
  lean: number?, lamp: string?, sections: number?, mirror: boolean?, rate: number?, outline: { { number } }? }

-- (the file's way round from the hull's, and back: half a turn about the
-- back, which mirrors nothing)
local function out(p: vector): { number }
  return { -p.x, p.y, -p.z }
end
local function back(x: number, y: number, z: number): vector
  return vector.create(-x, y, -z)
end

-- A turn as a quaternion (x, y, z, w) from the three ways it sends x, y
-- and z (each a unit long, at right angles, right-handed).
local function quaternion(x: vector, y: vector, z: vector): { number }
  local m00, m11, m22 = x.x, y.y, z.z
  local trace = m00 + m11 + m22
  local qx, qy, qz, qw
  if trace > 0 then
    local s = math.sqrt(trace + 1) * 2
    qw, qx, qy, qz = s / 4, (y.z - z.y) / s, (z.x - x.z) / s, (x.y - y.x) / s
  elseif m00 > m11 and m00 > m22 then
    local s = math.sqrt(1 + m00 - m11 - m22) * 2
    qw, qx, qy, qz = (y.z - z.y) / s, s / 4, (y.x + x.y) / s, (z.x + x.z) / s
  elseif m11 > m22 then
    local s = math.sqrt(1 + m11 - m00 - m22) * 2
    qw, qx, qy, qz = (z.x - x.z) / s, (y.x + x.y) / s, s / 4, (z.y + y.z) / s
  else
    local s = math.sqrt(1 + m22 - m00 - m11) * 2
    qw, qx, qy, qz = (x.y - y.x) / s, (z.x + x.z) / s, (z.y + y.z) / s, s / 4
  end
  return { qx, qy, qz, qw }
end

-- A mount's ways: out of the hull, and toward what it faces (the bow if
-- it does not say), at right angles to that.
local BOW = vector.create(0, 0, 1)
local function facing(mount: Mount): vector
  local up = mount.up
  local fore = mount.fore or BOW
  local level = fore - up * vector.dot(fore, up)
  if vector.magnitude(level) < 1e-4 then
    level = vector.create(1, 0, 0) - up * up.x
  end
  return vector.normalize(level)
end

-- Where the file for a hull is, to bring it back.
function Remodel.PathOf(type: string): string
  return Remodel.FOLDER .. type .. ".glb"
end

-- Whether a hull is drawn from a file. (Asked once a hull.)
local has: { [string]: boolean } = {}
function Remodel.Has(type: string): boolean
  local known = has[type]
  if known == nil then
    known = Host.ReadFile(Remodel.PathOf(type)) ~= nil
    has[type] = known
  end
  return known
end

-- A hull written as a .glb at 'path'. Returns whether it was, and why not.
function Remodel.Write(type: string, hull: Hull, path: string): (boolean, string?)
  local nodes: { Glb.WriteNode } = {}
  local used: { [number]: boolean } = {}
  -- Its surfaces: each split by paint, its faces turned to go round as
  -- glTF's do.
  local counts: { [string]: number } = {}
  for _, surface in hull.surfaces do
    local vertices = surface.mesh.vertices
    local indices = surface.mesh.indices
    local count = vertices:Size()
    local byPaint: { [number]: { points: { number }, normals: { number }, uvs: { number }, faces: { number }, index: { [number]: number } } } = {}
    for at = 0, indices:Size() - 3, 3 do
      local a, c, d = indices:Get(at), indices:Get(at + 1), indices:Get(at + 2)
      if a < count and c < count and d < count then
        local paint = math.floor(vertices:Get(a).v)
        local into = byPaint[paint]
        if into == nil then
          into = { points = {}, normals = {}, uvs = {}, faces = {}, index = {} }
          byPaint[paint] = into
        end
        local function corner(index: number): number
          local had = into.index[index]
          if had then
            return had
          end
          local vertex = vertices:Get(index)
          local p, n = out(vertex.p), out(vertex.n)
          for axis = 1, 3 do
            table.insert(into.points, p[axis])
            table.insert(into.normals, n[axis])
          end
          table.insert(into.uvs, vertex.v - math.floor(vertex.v))
          table.insert(into.uvs, 0)
          local number = #into.points // 3
          into.index[index] = number
          return number
        end
        -- (the engine's faces go round clockwise, glTF's the other way)
        local first, second, third = corner(a), corner(d), corner(c)
        table.insert(into.faces, first)
        table.insert(into.faces, second)
        table.insert(into.faces, third)
      end
    end
    local paints: { number } = {}
    for paint in byPaint do
      table.insert(paints, paint)
    end
    table.sort(paints)
    for _, paint in paints do
      local into = byPaint[paint]
      local name = Remodel.PAINTS[paint + 1] or "plating"
      used[paint] = true
      local base = `{surface.kind}.{name}`
      counts[base] = (counts[base] or 0) + 1
      table.insert(nodes, {
        name = if counts[base] > 1 then `{base}.{counts[base]}` else base,
        mesh = { points = into.points, normals = into.normals, uvs = into.uvs, faces = into.faces, material = name },
      })
    end
  end
  -- Its hardpoints, a pair of empties each.
  for _, set in { { word = "turret", points = hull.turrets }, { word = "launcher", points = hull.launchers } } do
    for index, point in set.points do
      for number, mount in point do
        local up = mount.up
        local fore = facing(mount)
        local side = vector.cross(up, fore)
        local x, y, z = out(side), out(up), out(fore)
        table.insert(nodes, {
          name = `{set.word}.{index}.{number}`,
          at = out(mount.at),
          turn = quaternion(vector.create(x[1], x[2], x[3]), vector.create(y[1], y[2], y[3]), vector.create(z[1], z[2], z[3])),
        })
      end
    end
  end
  -- Its dishes and antennas placed by hand: an empty each, named for what it is.
  local radius = hull.radius or 1
  local placed: { Placed } = hull.parts or {}
  for index, part in placed do
    -- (an engine placed by hand is written as the hull's engines are, its mouth)
    if part.kind == "engine" then
      continue
    end
    local up = vector.normalize(vector.create(part.up[1], part.up[2], part.up[3]))
    local fore = facing({ at = vector.create(0, 0, 0), up = up, fore = vector.create(part.fore[1], part.fore[2], part.fore[3]) })
    local side = vector.cross(up, fore)
    local x, y, z = out(side), out(up), out(fore)
    local words = { `{part.kind}{if part.design then "." .. part.design else ""}.{index}`, string.format("s%.4g", part.size),
      string.format("h%.4g", part.height) }
    if part.lean then
      table.insert(words, string.format("l%.3g", math.deg(part.lean)))
    end
    if part.lamp then
      table.insert(words, part.lamp)
    end
    if part.sections then
      table.insert(words, `n{part.sections}`)
    end
    if part.rate then
      table.insert(words, string.format("r%.3g", part.rate))
    end
    if part.mirror then
      table.insert(words, "twin")
    end
    table.insert(nodes, {
      name = table.concat(words, " "),
      at = out(vector.create(part.at[1], part.at[2], part.at[3]) * radius),
      turn = quaternion(vector.create(x[1], x[2], x[3]), vector.create(y[1], y[2], y[3]), vector.create(z[1], z[2], z[3])),
    })
  end
  -- Its engines: each a flat face across its opening, facing aft.
  local mouth = false
  for index, engine in hull.engines do
    local outline = engine.outline
    if outline == nil then
      -- (a round opening, as it was drawn before engines had outlines)
      outline = {}
      for step = 0, 23 do
        local a = step / 24 * 2 * math.pi
        table.insert(outline :: { Rim }, { p = vector.create(math.cos(a), math.sin(a), 0) * engine.radius / 1.25,
          u = (math.cos(a) + 1) / 2, v = (math.sin(a) + 1) / 2 })
      end
    end
    local rims = outline :: { Rim }
    local points: { number } = {}
    local normals: { number } = {}
    for _, p in { engine.at } do
      for _, value in out(p) do
        table.insert(points, value)
      end
    end
    for _, rim in rims do
      for _, value in out(engine.at + rim.p) do
        table.insert(points, value)
      end
    end
    for _ = 1, #points // 3 do
      for _, value in out(vector.create(0, 0, -1)) do
        table.insert(normals, value)
      end
    end
    -- (round the middle, each face going anticlockwise seen from aft)
    local faces: { number } = {}
    local n = #rims
    local turning = 0
    for k = 1, n do
      local p, q = rims[k].p, rims[k % n + 1].p
      turning += p.x * q.y - p.y * q.x
    end
    for k = 1, n do
      local a, c = 1 + k, 1 + k % n + 1
      -- (seen from aft, the hull's x runs the other way: so the hull's
      -- anticlockwise is aft's clockwise)
      if turning > 0 then
        table.insert(faces, 1)
        table.insert(faces, c)
        table.insert(faces, a)
      else
        table.insert(faces, 1)
        table.insert(faces, a)
        table.insert(faces, c)
      end
    end
    table.insert(nodes, { name = `engine.{index}`, mesh = { points = points, normals = normals, faces = faces, material = "mouth" } })
    mouth = true
  end
  local materials: { Glb.WriteMaterial } = {}
  for paint = 0, #Remodel.PAINTS - 1 do
    if used[paint] then
      local lit = paint == 3 or paint == 5 or paint >= 6
      table.insert(materials, { name = Remodel.PAINTS[paint + 1], color = hull.colours[paint] or { 0.5, 0.5, 0.5 }, lit = lit })
    end
  end
  if mouth then
    table.insert(materials, { name = "mouth", color = { 1.0, 0.55, 0.2 }, lit = true })
  end
  local data = Glb.Write({ root = type, scale = hull.metres, nodes = nodes, materials = materials })
  local folder = string.match(path, "^(.*)/[^/]*$")
  if folder then
    Host.MakeDir(folder)
  end
  if not Host.WriteFile(path, data, buffer.len(data)) then
    return false, `{path} could not be written`
  end
  return true, nil
end

-- The column of a node's place: 1 its x way, 2 its y, 3 its z, 4 where it is.
local function column(place: { number }, which: number): vector
  local base = (which - 1) * 4
  return vector.create(place[base + 1], place[base + 2], place[base + 3])
end

-- An engine's opening from its face across it: the edge of the face (the
-- edges that only one face has), gone round in order; where its middle
-- is, and its outline about that, each point with where it is across
-- and up the opening, 0 to 1 each way. In the hull's units.
local function mouthOf(part: Shape.Part, unit: number): Exhaust?
  local points, faces = part.points, part.faces
  local function at(index: number): vector
    return back(points[3 * index - 2], points[3 * index - 1], points[3 * index]) / unit
  end
  -- (points in the same place are one: the file may have split them)
  local same: { [number]: number } = {}
  local seen: { [string]: number } = {}
  for index = 1, #points // 3 do
    local key = string.format("%.5f %.5f %.5f", points[3 * index - 2], points[3 * index - 1], points[3 * index])
    local had = seen[key]
    if had then
      same[index] = had
    else
      seen[key] = index
      same[index] = index
    end
  end
  local edges: { [string]: { number } } = {}
  local function edge(a: number, c: number)
    local key = if a < c then `{a} {c}` else `{c} {a}`
    local had = edges[key]
    if had then
      had[3] += 1
    else
      edges[key] = { a, c, 1 }
    end
  end
  for face = 1, #faces, 3 do
    local a, c, d = same[faces[face]], same[faces[face + 1]], same[faces[face + 2]]
    edge(a, c)
    edge(c, d)
    edge(d, a)
  end
  -- Round the edge: from each point to the one along it not come from.
  local neighbours: { [number]: { number } } = {}
  local start: number? = nil
  for _, e in edges do
    if e[3] == 1 then
      neighbours[e[1]] = neighbours[e[1]] or {}
      neighbours[e[2]] = neighbours[e[2]] or {}
      table.insert(neighbours[e[1]], e[2])
      table.insert(neighbours[e[2]], e[1])
      start = if start then math.min(start, e[1]) else e[1]
    end
  end
  if start == nil then
    return nil
  end
  local loop: { number } = { start :: number }
  local previous, current = -1, start :: number
  while #loop < 4096 do
    local options = neighbours[current]
    local go = if options[1] ~= previous then options[1] else options[2]
    if go == nil or go == start then
      break
    end
    table.insert(loop, go)
    previous, current = current, go
  end
  if #loop < 3 then
    return nil
  end
  local middle = vector.create(0, 0, 0)
  for _, index in loop do
    middle += at(index)
  end
  middle /= #loop
  -- (its ways across and up: the hull's, laid flat on the face)
  local look = vector.create(0, 0, 0)
  for k = 1, #loop do
    local p, q = at(loop[k]) - middle, at(loop[k % #loop + 1]) - middle
    look += vector.cross(p, q)
  end
  look = if vector.magnitude(look) > 1e-9 then vector.normalize(look) else vector.create(0, 0, -1)
  local across = vector.create(1, 0, 0) - look * look.x
  across = if vector.magnitude(across) > 1e-4 then vector.normalize(across) else vector.create(0, 1, 0)
  local up = vector.normalize(vector.cross(look, across))
  local lowA, highA, lowU, highU = math.huge, -math.huge, math.huge, -math.huge
  for _, index in loop do
    local p = at(index) - middle
    lowA, highA = math.min(lowA, vector.dot(p, across)), math.max(highA, vector.dot(p, across))
    lowU, highU = math.min(lowU, vector.dot(p, up)), math.max(highU, vector.dot(p, up))
  end
  local outline: { Rim } = {}
  for _, index in loop do
    local p = at(index) - middle
    table.insert(outline, { p = p, u = (vector.dot(p, across) - lowA) / math.max(highA - lowA, 1e-9),
      v = (vector.dot(p, up) - lowU) / math.max(highU - lowU, 1e-9) })
  end
  return { at = middle, radius = math.min(highA - lowA, highU - lowU) / 2 * 1.25, outline = outline }
end

-- A hull's file brought back, in its own units; or nil and why. (Read
-- once.)
local readCache: { [string]: Read } = {}

-- Forget what was read of a hull's file, and whether it has one: it is
-- read again when it is next asked for.
function Remodel.Forget(type: string)
  has[type] = nil
  readCache[type] = nil
end
function Remodel.Read(type: string): (Read?, string?)
  local had = readCache[type]
  if had then
    return had, nil
  end
  local shape, why = File.Read(Remodel.PathOf(type))
  if shape == nil then
    return nil, why
  end
  -- (how many metres a unit of it is: the scale of the empty it all hangs on)
  local nodes: { Shape.Node } = shape.nodes or {}
  local unit = 1
  for _, node in nodes do
    if node.parent == nil and not node.mesh then
      unit = vector.magnitude(column(node.place, 1))
      break
    end
  end
  unit = if unit > 1e-9 then unit else 1
  local read: Read = { surfaces = {}, solid = {} }
  local engines: { Exhaust } = {}
  for _, part in shape.parts do
    local name = string.lower(part.name)
    local material = string.lower(part.material)
    if material == "mouth" or string.sub(name, 1, 7) == "engine." then
      local engine = mouthOf(part, unit)
      if engine then
        table.insert(engines, engine)
      end
    else
      local kind = string.match(name, "^([%a]+)%.") or ""
      kind = if KINDS[kind] then kind else "skin"
      local paint = PAINT_OF[material] or Shape.Paint(part)
      local count = #part.points // 3
      local points: { number } = table.create(#part.points)
      local normals: { number } = table.create(#part.points)
      local tags: { number } = table.create(count)
      local given = part.normals
      local uvs = part.uvs
      for index = 1, count do
        local p = back(part.points[3 * index - 2], part.points[3 * index - 1], part.points[3 * index]) / unit
        points[3 * index - 2], points[3 * index - 1], points[3 * index] = p.x, p.y, p.z
        local n = if given then back(given[3 * index - 2], given[3 * index - 1], given[3 * index]) else vector.create(0, 1, 0)
        normals[3 * index - 2], normals[3 * index - 1], normals[3 * index] = n.x, n.y, n.z
        local tone = if uvs then math.clamp(uvs[2 * index - 1], 0, 0.97) else TONE
        tags[index] = paint + tone
      end
      if given == nil then
        -- (no normals in the file: each point looks the way its faces do)
        local summed: { vector } = table.create(count, vector.create(0, 0, 0))
        for face = 1, #part.faces, 3 do
          local a, c, d = part.faces[face], part.faces[face + 1], part.faces[face + 2]
          local pa = vector.create(points[3 * a - 2], points[3 * a - 1], points[3 * a])
          local pc = vector.create(points[3 * c - 2], points[3 * c - 1], points[3 * c])
          local pd = vector.create(points[3 * d - 2], points[3 * d - 1], points[3 * d])
          local n = vector.cross(pc - pa, pd - pa)
          summed[a] += n
          summed[c] += n
          summed[d] += n
        end
        for index = 1, count do
          local n = summed[index]
          n = if vector.magnitude(n) > 1e-12 then vector.normalize(n) else vector.create(0, 1, 0)
          normals[3 * index - 2], normals[3 * index - 1], normals[3 * index] = n.x, n.y, n.z
        end
      end
      table.insert(read.surfaces, { kind = kind, points = points, normals = normals, tags = tags, faces = part.faces })
      if paint ~= Shape.LIT and paint ~= Shape.FIRE and paint < 6 then
        table.insert(read.solid, { name = part.name, material = part.material, points = points, faces = part.faces })
      end
    end
  end
  read.engines = if #engines > 0 then engines else nil
  -- Its hardpoints: each mount an empty, by hardpoint and mount.
  type Found = { kind: string, index: number, number: number, mount: Mount }
  local found: { Found } = {}
  for _, node in nodes do
    local kind, index, number = string.match(string.lower(node.name), "^(%a+)%.(%d+)%.(%d+)")
    if not node.mesh and (kind == "turret" or kind == "launcher") then
      local p = column(node.place, 4)
      local y, z = column(node.place, 2), column(node.place, 3)
      local at = back(p.x, p.y, p.z) / unit
      local up = vector.normalize(back(y.x, y.y, y.z))
      local fore = vector.normalize(back(z.x, z.y, z.z))
      -- (facing the bow, as near as can be told: said as not said)
      local mount: Mount = { at = at, up = up, fore = if vector.magnitude(fore - facing({ at = at, up = up })) < 1e-3 then nil else fore }
      table.insert(found, { kind = kind :: string, index = tonumber(index) :: number, number = tonumber(number) :: number, mount = mount })
    end
  end
  table.sort(found, function(a: Found, c: Found): boolean
    if a.kind ~= c.kind then
      return a.kind < c.kind
    elseif a.index ~= c.index then
      return a.index < c.index
    end
    return a.number < c.number
  end)
  local turrets: { Hardpoint } = {}
  local launchers: { Hardpoint } = {}
  local last: { [string]: number } = {}
  for _, one in found do
    local into = if one.kind == "turret" then turrets else launchers
    if last[one.kind] ~= one.index then
      table.insert(into, {})
      last[one.kind] = one.index
    end
    table.insert(into[#into], one.mount)
  end
  read.turrets = if #turrets > 0 or #launchers > 0 then turrets else nil
  read.launchers = if #turrets > 0 or #launchers > 0 then launchers else nil
  -- Its dishes and antennas placed by hand: each an empty named for what
  -- it is, measured in halves of the hull's length (as it is drawn, from
  -- what was read).
  local lower, upper = vector.create(math.huge, math.huge, math.huge), vector.create(-math.huge, -math.huge, -math.huge)
  for _, surface in read.surfaces do
    local p = surface.points
    for at = 1, #p, 3 do
      local q = vector.create(p[at], p[at + 1], p[at + 2])
      lower, upper = vector.min(lower, q), vector.max(upper, q)
    end
  end
  local size = upper - lower
  local half = math.max(size.x, size.y, size.z) / 2
  local parts: { Placed } = {}
  for _, node in nodes do
    -- (Blender numbers a copy: "dish.3 s0.04 h0.03.001")
    local name = string.gsub(node.name, "%.%d%d%d$", "")
    local first = string.match(name, "^(%S+)") or ""
    local kind, rest = string.match(first, "^(%a+)%.?(.*)$")
    if not node.mesh and kind and PLACED[kind] and half > 0 then
      local design = if kind == "antenna" then string.match(rest or "", "^(%a+)") else nil
      local part: Placed = { kind = kind, design = design, at = {}, up = {}, fore = {}, size = 0.04, height = 0.03 }
      for word in string.gmatch(name, "%S+") do
        local letter, number = string.match(word, "^([shlnr])([%d%.%-e]+)$")
        local value = if number then tonumber(number) else nil
        if letter == "s" and value then
          part.size = value
        elseif letter == "h" and value then
          part.height = value
        elseif letter == "l" and value then
          part.lean = math.rad(value)
        elseif letter == "n" and value then
          part.sections = math.floor(value)
        elseif letter == "r" and value then
          part.rate = value
        elseif word == "red" or word == "white" then
          part.lamp = word
        elseif word == "twin" then
          part.mirror = true
        end
      end
      local p = column(node.place, 4)
      local y, z = column(node.place, 2), column(node.place, 3)
      -- (made bigger in Blender, it is bigger)
      local grown = vector.magnitude(column(node.place, 1)) / unit
      part.size *= grown
      part.height *= grown
      local at = back(p.x, p.y, p.z) / unit / half
      local up = vector.normalize(back(y.x, y.y, y.z))
      local fore = vector.normalize(back(z.x, z.y, z.z))
      part.at, part.up, part.fore = { at.x, at.y, at.z }, { up.x, up.y, up.z }, { fore.x, fore.y, fore.z }
      table.insert(parts, part)
    end
  end
  read.parts = if #parts > 0 then parts else nil
  readCache[type] = read
  return read, nil
end

-- Whether a point is inside what was read: through the faces above it,
-- a face that looks up counted in and one that looks down out (so that
-- plates laid over one another are inside where any one of them is).
function Remodel.Inside(caster: Shape.Caster): (p: vector) -> boolean
  return function(p: vector): boolean
    local heights, ups = caster.Cross(p.x, p.z)
    local winding = 0
    for index, height in heights do
      if height > p.y then
        winding += if ups[index] then 1 else -1
      end
    end
    return winding ~= 0
  end
end

return Remodel
