--!strict
-- Tool/shiplist: the ship list page (docs/ships.md) from the game's own
-- data: every hull a pilot can own, by faction and then by size, with a
-- picture of it (docs/ships/<id>.jpg, taken by script/shiplist), its
-- name, what kind of hull it is, its role (Data/ShipNotes), its bonuses
-- (Data/HullBonuses), its faction, and whether its design is final: the
-- "Final asset" column is the owner's to fill in (2026-11-28), and what
-- is written there is carried over from the page as it is whenever the
-- page is made again. Run by script/shiplist.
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

local mode = Host.args[1] or "page"
if mode == "ids" then
  for _, hull in list() do
    print(hull.id)
  end
  return
end

-- What the "Final asset" column says of each hull now, by its id (read
-- back from the page, so that what is written there is kept).
local PAGE = "docs/ships.md"
local final: { [string]: string } = {}
local was = Host.ReadFile(PAGE)
if was then
  for line in string.gmatch(buffer.tostring(was), "[^\n]+") do
    local id = string.match(line, "^| !%[[^%]]*%]%(ships/(.-)%.jpg%)")
    if id then
      local cells: { string } = {}
      for one in string.gmatch(line, "|([^|]*)") do
        table.insert(cells, one)
      end
      -- (the seventh cell, the last before the closing bar)
      local said = cells[7] and string.match(cells[7], "^%s*(.-)%s*$") or ""
      final[id] = said
    end
  end
end

local lines: { string } = {
  "# Ships",
  "",
  "Every hull a pilot can own: its picture, name, kind, role, bonuses and faction. Made from the game's own data by",
  "`script/shiplist` (the pictures by the viewer, in each faction's livery and the Cel V2 look); run it again after",
  "changing a hull, its description (`Core/Data/ShipNotes`) or its bonuses (`Core/Data/HullBonuses`). The **Final asset**",
  "column is filled in by hand as a ship's design is made final (\"yes\", a date, a note): what is written there is kept when",
  "the page is made again.",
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
print(table.concat(lines, "\n"))
