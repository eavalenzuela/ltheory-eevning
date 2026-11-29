--!strict
-- Every hull of the game, as the game builds it, looked over for what a
-- person may want to put right by hand (the owner, 2026-11-29: a
-- checklist for the final asset pass): its moving parts that go into the
-- hull or hang off it through anything they do, or meet one another
-- (Game/View/Clearance); its engines with no hull just forward of them
-- (one floating in space); its hardpoints whose foot is not all on the
-- hull (Hull.Build's 'hanging'). Written as markdown to 'path'
-- (cache/hull-audit.md if not said); returns where, and how many hulls
-- want a look.
--
--   bin/launch hulls --no-present --do "lua require('@lt/Game/View/HullAudit').Run(); quit"

local Clearance = require("@lt/Game/View/Clearance")
local Hull = require("@lt/Game/View/Hull")
local Ships = require("@lt/Core/Data/Ships")

local Audit = {}

type Finding = { hull: string, class: string, lines: { string } }

function Audit.Run(path: string?): (string, number)
  local where = path or "cache/hull-audit.md"
  local found: { Finding } = {}
  local checked = 0
  local styleOf: { [string]: string } = {}
  for _, line in Hull.SEEDED do
    styleOf[line.name] = line.style or ""
  end
  for _, ship in Ships.list do
    if Hull.Has(ship.id) then
      local made = Hull.Build(ship.id)
      if made then
        checked += 1
        local lines: { string } = {}
        local solid = Clearance.Hull(made.meshes)
        -- Its moving parts.
        local movers: { Hull.Mover } = made.movers or {}
        for index, m in movers do
          -- (a fin folds onto the hull in warp, and a capsule's antennas into it: as they are meant to)
          if m.kind ~= "fin" and m.kind ~= "telescope" and m.kind ~= "limb" then
            local report = Clearance.Part(solid, m)
            if not Clearance.Clear(report) then
              table.insert(lines, string.format("moving part %d (%s%s): %.0f%% in the hull, %.0f%% of its foot off it", index, m.kind,
                if m.design then " " .. m.design else "", 100 * report.inside / math.max(report.asked, 1),
                100 * report.hanging / math.max(report.under, 1)))
            end
          end
        end
        local clashes = 0
        for _, pair in Clearance.Clashes(movers, solid.size * 0.004) do
          local one, other = movers[pair[1]], movers[pair[2]]
          if one.kind ~= "fin" and other.kind ~= "fin" then
            clashes += 1
            if clashes <= 4 then
              table.insert(lines, `moving parts {pair[1]} ({one.kind}) and {pair[2]} ({other.kind}) meet as they move`)
            end
          end
        end
        if clashes > 4 then
          table.insert(lines, `and {clashes - 4} more pairs of moving parts that meet`)
        end
        -- Its engines: hull just forward of each, or it is floating.
        for index, e in made.engines do
          local held = false
          for _, k in { 3, 5, 8 } do
            if solid.inside(e.at + vector.create(0, 0, e.radius * k)) then
              held = true
            end
          end
          if not held then
            table.insert(lines, string.format("engine %d at (%.2f, %.2f, %.2f): no hull forward of it", index, e.at.x, e.at.y, e.at.z))
          end
        end
        -- Its hardpoints.
        for _, line in made.hanging do
          table.insert(lines, `hardpoint: {line}`)
        end
        if #lines > 0 then
          local style = styleOf[ship.id] or ""
          table.insert(found, { hull = ship.id, class = ship.class .. (if style ~= "" then `, {style}` else ""), lines = lines })
        end
      end
    end
  end
  table.sort(found, function(a: Finding, b: Finding): boolean
    return a.hull < b.hull
  end)
  local out: { string } = {
    "# Hull audit",
    "",
    `Every hull the game builds ({checked} of them), as it builds them: {#found} want a look. Made by Game/View/HullAudit`
      .. " (Game/View/Clearance's checks: moving parts through all they do, against the finished hull and each other; engines with"
      .. " no hull just forward of them; hardpoints whose foot is not all on the hull). Fins folding onto the hull in warp are"
      .. " left out, as they are meant to.",
    "",
    "| hull | class | what |",
    "|---|---|---|",
  }
  for _, finding in found do
    table.insert(out, `| {finding.hull} | {finding.class} | {table.concat(finding.lines, "<br>")} |`)
  end
  local text = table.concat(out, "\n") .. "\n"
  Host.WriteFile(where, text, #text)
  return where, #found
end

-- A hull's antennas put right (the owner, 2026-11-29: "try the antenna
-- fixes yourself"): its generator's moving parts baked into a parts file
-- (Hull.BakeParts; its engines left to the generator), and each antenna
-- that goes into the hull, hangs off it or meets another part moved to
-- the nearest place about it on the hull that is clear, standing square
-- to the face there; failing that, made smaller there; failing that,
-- taken off. Saved (Hull.SaveParts) unless 'dry'. Returns what was done,
-- in words.
function Audit.FixAntennas(type: string, dry: boolean?): string
  Hull.Forget(type)
  Hull.editing = true
  local base = Hull.Build(type)
  Hull.editing = false
  if base == nil then
    return `{type}: no design`
  end
  local r = base.radius
  local ship = Ships.byId[type]
  local mode = if ship then Hull.MODES[ship.class] else nil
  local solid = Clearance.Hull(base.meshes)
  local surface = Clearance.SurfaceOf(base.meshes)
  local pick = Clearance.Picker({}, surface.corners)
  local parts: { Hull.Placed } = {}
  for _, part in Hull.BakeParts(type) do
    if part.kind ~= "engine" then
      table.insert(parts, part)
    end
  end
  -- (the hull's other moving parts, but fins: they fold onto everything in warp, as they are meant to)
  local others: { Hull.Mover } = {}
  local generated: { Hull.Mover } = base.movers or {}
  for _, m in generated do
    if m.kind ~= "fin" then
      table.insert(others, m)
    end
  end
  local gap = solid.size * 0.004
  -- Whether a part (and its twin) is clear: of the hull, and of every other part.
  local function clear(index: number): boolean
    local made = Hull.PlacedMovers(base, parts, mode)
    local all: { Hull.Mover } = table.clone(others)
    local mine: { [number]: boolean } = {}
    for _, m in made do
      table.insert(all, m)
      if m.owner == index then
        mine[#all] = true
        if not Clearance.Clear(Clearance.Part(solid, m)) then
          return false
        end
      end
    end
    for _, pair in Clearance.Clashes(all, gap) do
      if mine[pair[1]] or mine[pair[2]] then
        return false
      end
    end
    return true
  end
  local function vec(t: { number }): vector
    return vector.create(t[1], t[2], t[3])
  end
  local function arr(p: vector): { number }
    return { p.x, p.y, p.z }
  end
  local function along(n: vector, was: vector): vector
    local level = was - n * vector.dot(was, n)
    if vector.magnitude(level) < 1e-4 then
      level = vector.create(0, 0, -1) - n * -n.z
    end
    return vector.normalize(level)
  end
  local words: { string } = {}
  local moved, smaller, dropped = 0, 0, 0
  local index = 1
  while index <= #parts do
    local part = parts[index]
    if part.kind == "antenna" and not clear(index) then
      local home, up, fore = vec(part.at) * r, vec(part.up), vec(part.fore)
      local a = vector.normalize(along(up, vector.create(1, 0, 0)))
      local b = vector.cross(up, a)
      local was = table.clone(part)
      local fixed = false
      for _, shrink in { 1, 0.75, 0.55 } do
        part.size, part.height = was.size * shrink, was.height * shrink
        -- (nearest first: rings round where it stood, wider and wider)
        for _, d in { 0, 0.015, 0.03, 0.05, 0.075, 0.1, 0.14 } do
          for k = 0, (if d == 0 then 0 else 11) do
            local t = k / 12 * 2 * math.pi
            local spot = home + (a * math.cos(t) + b * math.sin(t)) * (d * r)
            -- (onto the hull there, from above its face)
            local hit, p, n = pick(spot + up * (0.25 * r), -up)
            if hit and vector.dot(n, up) > 0.8 then
              -- (a twin stays a twin only clear of the centre line; one on it has none)
              part.at, part.up, part.fore = arr(p / r), arr(n), arr(along(n, fore))
              part.mirror = was.mirror and math.abs(p.x) > 0.02 * r
              if clear(index) then
                fixed = true
                break
              end
            end
          end
          if fixed then
            break
          end
        end
        if fixed then
          if shrink < 1 then
            smaller += 1
          else
            moved += 1
          end
          break
        end
      end
      if not fixed then
        table.remove(parts, index)
        dropped += 1
        continue
      end
    end
    index += 1
  end
  table.insert(words, `{type}: {moved} moved, {smaller} moved and made smaller, {dropped} taken off`)
  if not dry then
    local path, why = Hull.SaveParts(type, parts)
    table.insert(words, if path then `saved {path}` else `not saved: {tostring(why)}`)
  end
  return table.concat(words, "; ")
end

return Audit
