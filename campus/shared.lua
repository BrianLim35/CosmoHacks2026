-- Hand-off between the campus scripts, which share one Lua state in Defold.
-- Each field has a single writer:
--   input    written by the GUI script (the only input handler), read by actors
--   player   written by actors.script, read by the GUI and camera
--   pose     written by the GUI from story state, read by actors
--   npc      written by the GUI (alerts), read by actors
--   settings written by the GUI from the save file
--   time     written by the GUI, read by the crowd: the minute the light shows
--   camera   written by the GUI (a panel is open), read by the camera
--   scene    written by the GUI: the building the player is in (place) and what
--            they do there (kind), read by the room, actors and camera
local M = {
  input = { x = 0, y = 0, target = nil, turn = 0, zoom = 0 },
  player = { x = 0, z = 0, yaw = 0 },
  pose = { slump = 0, speed = 1, cheer = false, prop = nil, act = nil },
  npc = { alert = {} },
  settings = { reduced_motion = false },
  time = { minute = 720, weekend = false },
  camera = { panel = false },
  scene = { place = nil, kind = "in" },
}

function M.stop()
  M.input.x, M.input.y, M.input.target, M.input.zoom = 0, 0, nil, 0
end

return M
