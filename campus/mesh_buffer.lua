-- Uploads geometry builders (campus/geometry.lua) to Defold mesh resources.
local M = {}

local STREAMS = {
  { name = hash("position"), type = buffer.VALUE_TYPE_FLOAT32, count = 3 },
  { name = hash("color0"), type = buffer.VALUE_TYPE_FLOAT32, count = 4 },
}
local AABB = hash("AABB")

function M.create(capacity)
  local buf = buffer.create(capacity, STREAMS)
  return { buffer = buf, capacity = capacity, used = 0,
    positions = buffer.get_stream(buf, "position"), colors = buffer.get_stream(buf, "color0") }
end

-- Writes `builder` into the fixed-size slot starting at vertex `first` (slot
-- holds `slot_cap` vertices), zeroing what a larger previous write left in it.
-- `previous` is the vertex count last written there; returns the new count.
-- Only this slot's vertices are touched, so unchanged actors cost nothing.
-- dx, dz: moves a builder made around the origin into place.
function M.write_slot(target, builder, first, slot_cap, previous, dx, dz)
  local n = builder.count
  if n > slot_cap then error("mesh_buffer: " .. n .. " vertices exceed slot " .. slot_cap) end
  local positions, colors = target.positions, target.colors
  local p, c = builder.positions, builder.colors
  local po, co = first * 3, first * 4
  dx, dz = dx or 0, dz or 0
  for i = 1, n * 3, 3 do
    positions[po + i], positions[po + i + 1], positions[po + i + 2] = p[i] + dx, p[i + 1], p[i + 2] + dz
  end
  for i = 1, n * 4 do colors[co + i] = c[i] end
  for i = n * 3 + 1, previous * 3 do positions[po + i] = 0 end
  return n
end

-- Sends the whole buffer to the GPU after write_slot calls.
function M.commit(resource_path, target, bounds)
  buffer.set_metadata(target.buffer, AABB, bounds, buffer.VALUE_TYPE_FLOAT32)
  resource.set_buffer(resource_path, target.buffer)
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
