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

return Audit
