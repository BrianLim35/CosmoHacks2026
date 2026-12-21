-- Single source for the rehearsal map layout. The 3D world (world.script) and
-- the GUI signs (atlas.gui_script) both read destinations from here, and
-- routes, chapters and prerequisites come from content.lua, so adding or
-- reordering a card cannot desynchronise the map from the rules.
local content = require "main.content"

local M = {}

local COLUMNS = 4
local ORIGIN_X, ORIGIN_Y = 465, 500
local COLUMN_STEP, ROW_STEP = 185, 145

function M.position(index)
  local column = (index - 1) % COLUMNS
  local row = math.floor((index - 1) / COLUMNS)
  return ORIGIN_X + column * COLUMN_STEP, ORIGIN_Y - row * ROW_STEP
end

function M.index_of(id)
  for i, card in ipairs(content.cards) do
    if card.id == id then return i end
  end
  return nil
end

-- One entry per destination: screen position, first chapter and the index of
-- the destination that must be chosen first (nil when it is always open).
function M.destinations()
  local list = {}
  for i, card in ipairs(content.cards) do
    local x, y = M.position(i)
    local required = card.requires and M.index_of(card.requires) or nil
    if card.requires and not required then
      error("content.lua: card '" .. card.id .. "' requires unknown card '" .. card.requires .. "'")
    end
    list[i] = { x = x, y = y, round = card.round, required = required }
  end
  return list
end

-- Prerequisite routes as {from_index, to_index} pairs.
function M.links()
  local list = {}
  for i, destination in ipairs(M.destinations()) do
    if destination.required then list[#list + 1] = { destination.required, i } end
  end
  return list
end

-- Readable prerequisite label for a locked destination.
function M.requirement_label(card)
  local index = card.requires and M.index_of(card.requires)
  return index and ("NEEDS " .. content.cards[index].title) or ""
end

return M
