-- Uploads geometry builders (campus/geometry.lua) to Defold mesh resources.
local M = {}

local STREAMS = {
  { name = hash("position"), type = buffer.VALUE_TYPE_FLOAT32, count = 3 },
  { name = hash("color0"), type = buffer.VALUE_TYPE_FLOAT32, count = 4 },
}
local AABB = hash("AABB")

function M.create(capacity)
  return { buffer = buffer.create(capacity, STREAMS), capacity = capacity, used = 0 }
end

-- Copies the builder into `target` (from M.create), zeroing any vertices left
-- over from a larger previous frame so they collapse to nothing, and sets the
-- mesh resource. bounds: {min_x, min_y, min_z, max_x, max_y, max_z} for culling.
function M.upload(resource_path, target, builder, bounds)
  if builder.count > target.capacity then
    error("mesh_buffer: " .. builder.count .. " vertices exceed capacity " .. target.capacity)
  end
  local positions = buffer.get_stream(target.buffer, "position")
  local colors = buffer.get_stream(target.buffer, "color0")
  local p, c = builder.positions, builder.colors
  for i = 1, builder.count * 3 do positions[i] = p[i] end
  for i = 1, builder.count * 4 do colors[i] = c[i] end
  for i = builder.count * 3 + 1, target.used * 3 do positions[i] = 0 end
  target.used = builder.count
  buffer.set_metadata(target.buffer, AABB, bounds, buffer.VALUE_TYPE_FLOAT32)
  resource.set_buffer(resource_path, target.buffer)
end

-- One-off upload sized exactly to the builder (static scenery).
function M.upload_exact(resource_path, builder, bounds)
  local target = M.create(math.max(3, builder.count))
  M.upload(resource_path, target, builder, bounds)
end

return M
