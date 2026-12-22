local check = require "tests.check"
local layout = require "main.atlas_layout"
local content = require "main.content"

local suite = check.suite()

suite:test("positions match the original 4-column map grid", function()
  local expected = {
    {465,500},{650,500},{835,500},{1020,500},
    {465,355},{650,355},{835,355},{1020,355},
    {465,210},{650,210},{835,210},{1020,210},
  }
  for i, xy in ipairs(expected) do
    local x, y = layout.position(i)
    check.equal(x, xy[1], "x of " .. i)
    check.equal(y, xy[2], "y of " .. i)
  end
end)

suite:test("routes are derived from card prerequisites", function()
  local links = layout.links()
  local expected = {{1,7},{2,8},{2,9},{6,12}}
  check.equal(#links, #expected, "route count")
  for i, pair in ipairs(expected) do
    check.equal(links[i][1], pair[1], "route " .. i .. " from")
    check.equal(links[i][2], pair[2], "route " .. i .. " to")
  end
end)

suite:test("destinations carry each card's chapter and prerequisite", function()
  local destinations = layout.destinations()
  check.equal(#destinations, #content.cards, "one destination per card")
  check.equal(destinations[11].round, 3, "summer role search opens in chapter 3")
  check.equal(destinations[7].required, 1, "study group needs extra study blocks")
  check.equal(destinations[1].required, nil, "extra study blocks always open")
end)

suite:test("locked labels use readable titles, not internal ids", function()
  check.equal(layout.requirement_label(content.cards[7]), "NEEDS Extra study blocks")
  check.equal(layout.requirement_label(content.cards[1]), "")
end)

return suite:run()
