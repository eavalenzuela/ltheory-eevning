--!strict
-- Tool/shiplist: the ship list page (docs/ships.md, Tool/ShipPage),
-- printed, for script/shiplist.
--
--   bin/ltcore Tool/shiplist page     the page, printed
--   bin/ltcore Tool/shiplist ids      the hulls, one id a line

local ShipPage = require("@lt/Tool/ShipPage")

local mode = Host.args[1] or "page"
if mode == "ids" then
  for _, hull in ShipPage.Hulls() do
    print(hull.id)
  end
else
  print(ShipPage.Page())
end
