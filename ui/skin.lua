-- Rounded shapes and soft shadows for the interface. The two small textures
-- are drawn here at start-up, so there are no image files to load or license.
-- Without them (tests, or a device that refuses) everything stays a plain box.
local M = { ready = false }

local ROUND, SHADOW = "skin_round", "skin_shadow"
local SIZE, RADIUS = 24, 7
local EDGE = vmath.vector4(8, 8, 8, 8)
local SHADOW_SIZE, SHADOW_EDGE = 48, vmath.vector4(22, 22, 22, 22)

-- Distance from a pixel to a rounded square of half-size `half`.
local function rounded(x, y, half, radius)
  local qx, qy = math.abs(x) - half + radius, math.abs(y) - half + radius
  local ox, oy = math.max(qx, 0), math.max(qy, 0)
  return math.sqrt(ox * ox + oy * oy) + math.min(math.max(qx, qy), 0) - radius
end

function M.init()
  if not (gui and gui.new_texture) then return end
  local out = {}
  for y = 0, SIZE - 1 do
    for x = 0, SIZE - 1 do
      local d = rounded(x + 0.5 - SIZE / 2, y + 0.5 - SIZE / 2, SIZE / 2, RADIUS)
      local a = math.max(0, math.min(1, 0.5 - d))
      local v = a * (y >= SIZE - 2 and 0.88 or 1) -- a slightly darker lower lip
      out[#out + 1] = string.char(math.floor(v * 255), math.floor(v * 255), math.floor(v * 255), math.floor(a * 255))
    end
  end
  local ok = gui.new_texture(ROUND, SIZE, SIZE, "rgba", table.concat(out), false)
  out = {}
  for y = 0, SHADOW_SIZE - 1 do
    for x = 0, SHADOW_SIZE - 1 do
      local d = rounded(x + 0.5 - SHADOW_SIZE / 2, y + 0.5 - SHADOW_SIZE / 2, SHADOW_SIZE / 2 - 12, 10)
      local a = math.max(0, math.min(1, 0.5 - d / 24)) ^ 2 * 0.45
      out[#out + 1] = string.char(0, 0, 0, math.floor(a * 255))
    end
  end
  local ok2 = gui.new_texture(SHADOW, SHADOW_SIZE, SHADOW_SIZE, "rgba", table.concat(out), false)
  M.ready = ok and ok2 or false
end

function M.final()
  if not M.ready then return end
  gui.delete_texture(ROUND)
  gui.delete_texture(SHADOW)
  M.ready = false
end

-- Rounds an existing box node.
function M.round(node)
  if not M.ready then return node end
  gui.set_texture(node, ROUND)
  gui.set_slice9(node, EDGE)
  return node
end

-- Turns a box node into a soft shadow; make it 24 larger than what it is under.
function M.shadow(node)
  if not M.ready then gui.set_color(node, vmath.vector4(0, 0, 0, 0)); return node end
  gui.set_texture(node, SHADOW)
  gui.set_slice9(node, SHADOW_EDGE)
  gui.set_color(node, vmath.vector4(1, 1, 1, 1))
  return node
end

return M
