-- A walk repeats the same stride, so each step of it is built once and reused:
-- building a person is by far the dearest thing the game does in a frame.
-- Poses are kept around the origin; the caller moves them into place. Pure Lua.
local geometry = require "campus.geometry"
local figures = require "campus.figures"

local M = {}

M.STEPS = 20     -- poses per stride, about 140 a second at walking pace
M.HEADINGS = 96  -- directions per turn, under two degrees from the true one
M.LIMIT = 80     -- poses kept before starting afresh (a few MB)
local TURN = 2 * math.pi

function M.new() return { poses = {}, count = 0, built = 0 } end

local function bucket(angle, n) return math.floor(angle / TURN * n + 0.5) % n end

-- The builder holding this moment of the walk.
function M.get(cache, yaw, phase, slump, shirt)
  local step, heading, bend = bucket(phase, M.STEPS), bucket(yaw, M.HEADINGS), math.floor((slump or 0) * 20 + 0.5)
  local key = (bend * M.HEADINGS + heading) * M.STEPS + step
  local b = cache.poses[key]
  if b then return b end
  if cache.count >= M.LIMIT then cache.poses, cache.count = {}, 0 end
  b = geometry.builder()
  figures.person(b, 0, 0, heading / M.HEADINGS * TURN, { shirt = shirt, phase = step / M.STEPS * TURN, moving = true,
    slump = bend / 20, bounce = 0, marker = true, sway = 0, glance = 0 })
  cache.poses[key], cache.count, cache.built = b, cache.count + 1, cache.built + 1
  return b
end

return M
