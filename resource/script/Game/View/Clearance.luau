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
