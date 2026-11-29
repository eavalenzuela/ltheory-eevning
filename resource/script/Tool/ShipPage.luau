--!strict
-- Tool/ShipPage: the ship list page (docs/ships.md) from the game's own
-- data: every hull a pilot can own, by faction and then by size, with a
-- picture of it (docs/ships/<id>.jpg, taken by script/shiplist), its
-- name, what kind of hull it is, its role (Data/ShipNotes), its bonuses
-- (Data/HullBonuses), its faction, and whether its design is final: the
-- "Final asset" column is the owner's (2026-11-28), kept in each ship's
-- file (resource/hull/ships/<id>.json, 'final'). Tool/shiplist prints it
-- for script/shiplist; the hull browser writes it when a hull is marked
-- final (ShipPage.Write).
--
--   bin/ltcore Tool/shiplist page     the page, printed
--   bin/ltcore Tool/shiplist ids      the hulls, one id a line

local Factions = require("@lt/Core/Data/Factions")
local ShipNotes = require("@lt/Core/Data/ShipNotes")
local Ships = require("@lt/Core/Data/Ships")

-- The order the classes are listed in, smallest first.
local ORDER = { "capsule", "frigate", "destroyer", "cruiser", "attackbattlecruiser", "battlecruiser", "battleship", "industrial",
  "barge", "freighter", "capitalindustrial", "carrier", "dreadnought", "siegedreadnought", "supercarrier", "ultracapital" }
local RANK: { [string]: number } = {}
for index, class in ORDER do
  RANK[class] = index
end
-- The factions in the order they are listed: the human peoples, the
-- pirates, the aliens, and nobody's.
local PEOPLE = { "vessari", "kethri", "talmar", "orun", "unbound", "vail", "nimia", "drowned", "" }

local function className(class: string): string
  local called = Ships.CLASS_NAMES[class]
  return if called then called[1] else class
end

local function kindOf(hull: Ships.ShipType): string
  local class = className(hull.class)
  local what = if hull.role == "combat" then "Combat hauler"
    elseif hull.role == "transport" then "Logistics capital"
    elseif hull.stealth then `Black ops {string.lower(class)}`
    elseif hull.explorer then `Exploration {string.lower(class)}`
    elseif hull.interdictor then "Interdictor"
    elseif hull.ewar then `Electronic warfare {string.lower(class)}`
    else class
  local tags: { string } = {}
  if hull.tech == 2 then
    table.insert(tags, "tech 2")
  end
  if hull.donor then
    table.insert(tags, "pirate")
  elseif string.find(hull.id, "navy$") then
    table.insert(tags, "navy")
  end
  return what .. (if #tags > 0 then ` ({table.concat(tags, ", ")})` else "")
end

-- (a cell's text: no bars, no line breaks)
local function cell(s: string): string
  return (string.gsub(string.gsub(s, "|", "/"), "\n", " "))
end

local function list(): { Ships.ShipType }
  local out: { Ships.ShipType } = {}
  for _, hull in Ships.list do
    if not hull.restricted then
      table.insert(out, hull)
    end
  end
  local people: { [string]: number } = {}
  for index, id in PEOPLE do
    people[id] = index
  end
  table.sort(out, function(a, b)
    local pa, pb = people[a.lineage] or 99, people[b.lineage] or 99
    if pa ~= pb then
      return pa < pb
    end
    local ra, rb = RANK[a.class] or 99, RANK[b.class] or 99
    if ra ~= rb then
      return ra < rb
    end
    return a.name < b.name
  end)
  return out
end

local ShipPage = {}

-- The hulls on the page, in its order.
function ShipPage.Hulls(): { Ships.ShipType }
  return list()
end

-- The page, as markdown.
function ShipPage.Page(): string

  -- What the "Final asset" column says of each hull, by its id: its file's
  -- 'final' (resource/hull/ships/<its id>.json, the owner's, 2026-11-29: the
  -- column is kept in the ships' own files, and this page made from them).
  local SHIPS = "resource/hull/ships/"
  local Json = require("@lt/Tool/Mesh/Json")
  local final: { [string]: string } = {}
  for _, hull in list() do
    local data = Host.ReadFile(`{SHIPS}{hull.id}.json`)
    if data then
      local ok, doc: any = pcall(Json.Decode, buffer.tostring(data))
      if ok and typeof(doc) == "table" and typeof(doc.final) == "string" then
        final[hull.id] = doc.final
      end
    end
  end

  local lines: { string } = {
    "# Ships",
    "",
    "Every hull a pilot can own: its picture, name, kind, role, bonuses and faction. Made from the game's own data by",
    "`script/shiplist` (the pictures by the viewer, in each faction's livery and the Cel V2 look); run it again after",
    "changing a hull, its description (`Core/Data/ShipNotes`) or its bonuses (`Core/Data/HullBonuses`). The **Final asset**",
    "column is each ship's `final` in its file, `resource/hull/ships/<id>.json` (\"Yes\", a date, a note): press Y on the hull in",
    "the hull browser (`bin/launch hulls`), which makes this page again, or set it in the file and run `script/shiplist page`.",
    "",
  }
  local current = "?"
  for _, hull in list() do
    if hull.lineage ~= current then
      current = hull.lineage
      local faction = Factions.byId[current]
      table.insert(lines, "")
      table.insert(lines, `## {if faction then faction.name else "Nobody's"}`)
      table.insert(lines, "")
      table.insert(lines, "| Image | Name | Type | Role | Bonuses | Faction | Final asset |")
      table.insert(lines, "|---|---|---|---|---|---|---|")
    end
    local faction = Factions.byId[hull.lineage]
    local bonuses: { string } = {}
    local carried: { any } = (hull.bonuses or {}) :: any
    for _, bonus in carried do
      table.insert(bonuses, (if bonus.skill then "per level: " else "") .. bonus.note)
    end
    local role = ShipNotes[hull.id] or ""
    table.insert(lines, string.format("| ![%s](ships/%s.jpg) | **%s** | %s | %s | %s | %s | %s |", cell(hull.name), hull.id,
      cell(hull.name), cell(kindOf(hull)), cell(role), cell(if #bonuses > 0 then table.concat(bonuses, "<br>") else "—"),
      cell(if faction then faction.name else "—"), cell(final[hull.id] or "")))
  end
  return table.concat(lines, "\n")
end

-- The page written to docs/ships.md. Returns whether it was.
function ShipPage.Write(): boolean
  local text = ShipPage.Page() .. "\n"
  return Host.WriteFile("docs/ships.md", text, #text)
end

return ShipPage
