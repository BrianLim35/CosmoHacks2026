-- Procedural low-poly geometry for the explorable campus. Pure Lua: shapes are
-- appended to flat position/colour arrays that campus/mesh_buffer.lua uploads
-- to a Defold mesh. Lighting is baked into vertex colours from each face's
-- normal, so the shader stays as simple as the rehearsal's world.material.
-- Every face is wound counter-clockwise around its declared normal, because the
-- default render script culls back faces for the "model" predicate.
local M = {}

local LIGHT_X, LIGHT_Y, LIGHT_Z = -0.36, 0.84, 0.41 -- normalised sun direction
local AMBIENT, DIFFUSE = 0.58, 0.42

-- Surfaces whose pattern the shader draws (campus.fp), carried in the alpha of
-- a colour. Alpha of 1 or less still means how much a colour glows after dark.
M.SURFACE = { brick = 2, stone = 3, paving = 4, grass = 5, tiles_x = 6, tiles_z = 7, boards = 8, water = 9 }

-- The same colour as that surface.
function M.surface(color, kind)
  return { color[1], color[2], color[3], M.SURFACE[kind] or error("unknown surface " .. tostring(kind)) }
end

function M.builder()
  return { positions = {}, colors = {}, count = 0 }
end

-- Warm sunlight on lit faces, cool sky-tinted light in shade, and a little
-- less light under overhangs. Colours stay inside 0..1.
function M.shade(color, nx, ny, nz)
  local d = nx * LIGHT_X + ny * LIGHT_Y + nz * LIGHT_Z
  if d < 0 then d = 0 end
  local k = AMBIENT + DIFFUSE * d + 0.05 * ny
  local r = k * (0.95 + 0.07 * d)
  local g = k * (0.97 + 0.03 * d)
  local b = k * (1.03 - 0.07 * d)
  return math.min(1, color[1] * r), math.min(1, color[2] * g), math.min(1, color[3] * b), color[4] or 1
end

local function push(b, x, y, z, r, g, bl, a)
  local n = b.count
  local p, c = b.positions, b.colors
  p[n * 3 + 1], p[n * 3 + 2], p[n * 3 + 3] = x, y, z
  c[n * 4 + 1], c[n * 4 + 2], c[n * 4 + 3], c[n * 4 + 4] = r, g, bl, a
  b.count = n + 1
end

-- Triangle a, b, c (tables {x, y, z}) facing along normal n.
-- Adds everything in `other` after what `b` holds.
function M.append(b, other)
  local p, c, np, nc = b.positions, b.colors, b.count * 3, b.count * 4
  for i = 1, other.count * 3 do p[np + i] = other.positions[i] end
  for i = 1, other.count * 4 do c[nc + i] = other.colors[i] end
  b.count = b.count + other.count
end

function M.triangle(b, pa, pb, pc, nx, ny, nz, color)
  local ux, uy, uz = pb[1] - pa[1], pb[2] - pa[2], pb[3] - pa[3]
  local vx, vy, vz = pc[1] - pa[1], pc[2] - pa[2], pc[3] - pa[3]
  local cx, cy, cz = uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx
  if cx * nx + cy * ny + cz * nz < 0 then pb, pc = pc, pb end
  local r, g, bl, a = M.shade(color, nx, ny, nz)
  push(b, pa[1], pa[2], pa[3], r, g, bl, a)
  push(b, pb[1], pb[2], pb[3], r, g, bl, a)
  push(b, pc[1], pc[2], pc[3], r, g, bl, a)
end

-- Convex quad p0..p3 (in order around its edge) facing along normal n.
function M.quad(b, p0, p1, p2, p3, nx, ny, nz, color)
  M.triangle(b, p0, p1, p2, nx, ny, nz, color)
  M.triangle(b, p0, p2, p3, nx, ny, nz, color)
end

-- Triangle with its normal computed from the points, flipped to face `up_hint`.
local function auto_triangle(b, pa, pb, pc, hint_x, hint_y, hint_z, color)
  local ux, uy, uz = pb[1] - pa[1], pb[2] - pa[2], pb[3] - pa[3]
  local vx, vy, vz = pc[1] - pa[1], pc[2] - pa[2], pc[3] - pa[3]
  local nx, ny, nz = uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx
  local len = math.sqrt(nx * nx + ny * ny + nz * nz)
  if len < 1e-9 then return end
  nx, ny, nz = nx / len, ny / len, nz / len
  if nx * hint_x + ny * hint_y + nz * hint_z < 0 then nx, ny, nz = -nx, -ny, -nz end
  M.triangle(b, pa, pb, pc, nx, ny, nz, color)
end

---------------------------------------------------------------------------
-- 3x3 rotations, stored row-major as 9 numbers, for animated figures.
---------------------------------------------------------------------------
M.IDENTITY = { 1, 0, 0, 0, 1, 0, 0, 0, 1 }

function M.rot_y(t)
  local c, s = math.cos(t), math.sin(t)
  return { c, 0, s, 0, 1, 0, -s, 0, c }
end

function M.rot_x(t)
  local c, s = math.cos(t), math.sin(t)
  return { 1, 0, 0, 0, c, -s, 0, s, c }
end

function M.mul(a, b)
  local r = {}
  for row = 0, 2 do
    for col = 1, 3 do
      r[row * 3 + col] = a[row * 3 + 1] * b[col] + a[row * 3 + 2] * b[3 + col] + a[row * 3 + 3] * b[6 + col]
    end
  end
  return r
end

function M.apply(m, x, y, z)
  return m[1] * x + m[2] * y + m[3] * z, m[4] * x + m[5] * y + m[6] * z, m[7] * x + m[8] * y + m[9] * z
end

---------------------------------------------------------------------------
-- Shapes
---------------------------------------------------------------------------
local BOX_FACES = {
  -- normal, then the four corner sign patterns around that face
  { 0, 1, 0, { -1, 1, -1 }, { 1, 1, -1 }, { 1, 1, 1 }, { -1, 1, 1 } },
  { 0, -1, 0, { -1, -1, -1 }, { 1, -1, -1 }, { 1, -1, 1 }, { -1, -1, 1 } },
  { 1, 0, 0, { 1, -1, -1 }, { 1, 1, -1 }, { 1, 1, 1 }, { 1, -1, 1 } },
  { -1, 0, 0, { -1, -1, -1 }, { -1, 1, -1 }, { -1, 1, 1 }, { -1, -1, 1 } },
  { 0, 0, 1, { -1, -1, 1 }, { 1, -1, 1 }, { 1, 1, 1 }, { -1, 1, 1 } },
  { 0, 0, -1, { -1, -1, -1 }, { 1, -1, -1 }, { 1, 1, -1 }, { -1, 1, -1 } },
}

-- Box centred on (cx, cy, cz) with full sizes sx, sy, sz.
-- opts.rotation: 3x3 rotation about the centre; opts.top: colour of the top face;
-- opts.bottom: include the bottom face (omitted by default; it is rarely visible).
function M.box(b, cx, cy, cz, sx, sy, sz, color, opts)
  opts = opts or {}
  local rot = opts.rotation
  local hx, hy, hz = sx / 2, sy / 2, sz / 2
  for i, face in ipairs(BOX_FACES) do
    if i ~= 2 or opts.bottom then
      local nx, ny, nz = face[1], face[2], face[3]
      if rot then nx, ny, nz = M.apply(rot, nx, ny, nz) end
      local corners = {}
      for k = 4, 7 do
        local s = face[k]
        local x, y, z = s[1] * hx, s[2] * hy, s[3] * hz
        if rot then x, y, z = M.apply(rot, x, y, z) end
        corners[#corners + 1] = { cx + x, cy + y, cz + z }
      end
      local c = (i == 1 and opts.top) or color
      M.quad(b, corners[1], corners[2], corners[3], corners[4], nx, ny, nz, c)
    end
  end
end

-- Axis-aligned box from ground height y0 to y1 (convenient for buildings).
function M.block(b, cx, cz, sx, sz, y0, y1, color, top)
  M.box(b, cx, (y0 + y1) / 2, cz, sx, y1 - y0, sz, color, { top = top })
end

-- Flat horizontal rectangle facing up.
function M.flat(b, x0, z0, x1, z1, y, color)
  M.quad(b, { x0, y, z0 }, { x1, y, z0 }, { x1, y, z1 }, { x0, y, z1 }, 0, 1, 0, color)
end

-- Flat strip (path) of the given width between two ground points.
function M.strip(b, x1, z1, x2, z2, width, y, color)
  local dx, dz = x2 - x1, z2 - z1
  local len = math.sqrt(dx * dx + dz * dz)
  if len < 1e-6 then return end
  local ox, oz = -dz / len * width / 2, dx / len * width / 2
  M.quad(b, { x1 - ox, y, z1 - oz }, { x2 - ox, y, z2 - oz }, { x2 + ox, y, z2 + oz }, { x1 + ox, y, z1 + oz }, 0, 1, 0, color)
end

-- Flat regular polygon (disc) facing up.
function M.disc(b, cx, y, cz, radius, sides, color, radius_z)
  radius_z = radius_z or radius
  local centre = { cx, y, cz }
  for i = 0, sides - 1 do
    local a1, a2 = i / sides * math.pi * 2, (i + 1) / sides * math.pi * 2
    M.triangle(b, centre, { cx + math.cos(a1) * radius, y, cz + math.sin(a1) * radius_z },
      { cx + math.cos(a2) * radius, y, cz + math.sin(a2) * radius_z }, 0, 1, 0, color)
  end
end

-- A disc whose alpha runs from `alpha` in the middle to 1 at the rim: light
-- on the ground that fades out (campus.fp).
function M.pool(b, cx, y, cz, radius, sides, c, alpha)
  local r, gr, bl = M.shade(c, 0, 1, 0)
  for i = 0, sides - 1 do
    local a1, a2 = i / sides * math.pi * 2, (i + 1) / sides * math.pi * 2
    push(b, cx, y, cz, r, gr, bl, alpha)
    push(b, cx + math.cos(a2) * radius, y, cz + math.sin(a2) * radius, r, gr, bl, 0.998)
    push(b, cx + math.cos(a1) * radius, y, cz + math.sin(a1) * radius, r, gr, bl, 0.998)
  end
end

-- Vertical regular prism (column, dome base, fountain rim) from y0 to y1.
function M.prism(b, cx, cz, radius, y0, y1, sides, color, top)
  for i = 0, sides - 1 do
    local a1, a2 = i / sides * math.pi * 2, (i + 1) / sides * math.pi * 2
    local am = (a1 + a2) / 2
    local x1, z1 = cx + math.cos(a1) * radius, cz + math.sin(a1) * radius
    local x2, z2 = cx + math.cos(a2) * radius, cz + math.sin(a2) * radius
    M.quad(b, { x1, y0, z1 }, { x2, y0, z2 }, { x2, y1, z2 }, { x1, y1, z1 }, math.cos(am), 0, math.sin(am), color)
  end
  M.disc(b, cx, y1, cz, radius, sides, top or color)
end

-- Pyramid or cone (many sides) with its base at y0 and apex at y1.
function M.cone(b, cx, cz, radius, y0, y1, sides, color, radius_z)
  radius_z = radius_z or radius
  local apex = { cx, y1, cz }
  for i = 0, sides - 1 do
    local a1, a2 = i / sides * math.pi * 2, (i + 1) / sides * math.pi * 2
    local am = (a1 + a2) / 2
    auto_triangle(b, apex, { cx + math.cos(a1) * radius, y0, cz + math.sin(a1) * radius_z },
      { cx + math.cos(a2) * radius, y0, cz + math.sin(a2) * radius_z }, math.cos(am), 0.5, math.sin(am), color)
  end
end

-- Gable roof over a rectangle, ridge running along the x axis ("x") or z axis ("z").
function M.gable(b, cx, cz, sx, sz, y0, height, color, axis, end_color)
  local hx, hz = sx / 2, sz / 2
  local y1 = y0 + height
  end_color = end_color or color
  if axis == "z" then
    local r1, r2 = { cx, y1, cz - hz }, { cx, y1, cz + hz }
    auto_triangle(b, { cx - hx, y0, cz - hz }, { cx - hx, y0, cz + hz }, r2, -1, 0.5, 0, color)
    auto_triangle(b, { cx - hx, y0, cz - hz }, r2, r1, -1, 0.5, 0, color)
    auto_triangle(b, { cx + hx, y0, cz - hz }, { cx + hx, y0, cz + hz }, r2, 1, 0.5, 0, color)
    auto_triangle(b, { cx + hx, y0, cz - hz }, r2, r1, 1, 0.5, 0, color)
    M.triangle(b, { cx - hx, y0, cz + hz }, { cx + hx, y0, cz + hz }, r2, 0, 0, 1, end_color)
    M.triangle(b, { cx - hx, y0, cz - hz }, { cx + hx, y0, cz - hz }, r1, 0, 0, -1, end_color)
  else
    local r1, r2 = { cx - hx, y1, cz }, { cx + hx, y1, cz }
    auto_triangle(b, { cx - hx, y0, cz - hz }, { cx + hx, y0, cz - hz }, r2, 0, 0.5, -1, color)
    auto_triangle(b, { cx - hx, y0, cz - hz }, r2, r1, 0, 0.5, -1, color)
    auto_triangle(b, { cx - hx, y0, cz + hz }, { cx + hx, y0, cz + hz }, r2, 0, 0.5, 1, color)
    auto_triangle(b, { cx - hx, y0, cz + hz }, r2, r1, 0, 0.5, 1, color)
    M.triangle(b, { cx + hx, y0, cz - hz }, { cx + hx, y0, cz + hz }, r2, 1, 0, 0, end_color)
    M.triangle(b, { cx - hx, y0, cz - hz }, { cx - hx, y0, cz + hz }, r1, -1, 0, 0, end_color)
  end
end

-- Gable roof laid in courses: like M.gable, with alternating bands of tile so
-- a large roof does not read as one flat plane.
function M.tiled_gable(b, cx, cz, sx, sz, y0, height, color, axis, end_color, courses)
  local along, across = axis == "z" and sz / 2 or sx / 2, axis == "z" and sx / 2 or sz / 2
  color = M.surface(color, axis == "z" and "tiles_z" or "tiles_x")
  local dark = { color[1] * 0.95, color[2] * 0.95, color[3] * 0.95, color[4] }
  courses = courses or 7
  local len = math.sqrt(across * across + height * height)
  local ny, na = across / len, height / len
  local function at(u, side, t) -- u along the ridge, t from eave (0) to ridge (1)
    local a, y = side * across * (1 - t), y0 + height * t
    if axis == "z" then return { cx + a, y, cz + u } end
    return { cx + u, y, cz + a }
  end
  for _, side in ipairs({ -1, 1 }) do
    for i = 0, courses - 1 do
      local t0, t1 = i / courses, (i + 1) / courses
      M.quad(b, at(-along, side, t0), at(along, side, t0), at(along, side, t1), at(-along, side, t1),
        axis == "z" and side * na or 0, ny, axis == "z" and 0 or side * na, i % 2 == 0 and dark or color)
    end
  end
  for _, u in ipairs({ -along, along }) do
    local s = u < 0 and -1 or 1
    M.triangle(b, at(u, -1, 0), at(u, 1, 0), at(u, 1, 1), axis == "z" and 0 or s, 0, axis == "z" and s or 0, end_color or color)
  end
end

-- Four walls whose colour deepens towards the ground, where less light reaches.
function M.walls(b, cx, cz, sx, sz, y0, y1, color, foot)
  local hx, hz = sx / 2, sz / 2
  local kind = color[4] or 1
  local low = { color[1] * foot, color[2] * foot, color[3] * (foot + 0.04), kind }
  local mid = y0 + math.min(2.4, (y1 - y0) * 0.5)
  for _, f in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
    local nx, nz = f[1], f[2]
    local function at(s, y)
      if nx ~= 0 then return { cx + nx * hx, y, cz + s * hz } end
      return { cx + s * hx, y, cz + nz * hz }
    end
    local r0, g0, b0 = M.shade(low, nx, 0, nz)
    local r1, g1, b1 = M.shade(color, nx, 0, nz)
    local a, c, d, e = at(-1, y0), at(1, y0), at(1, mid), at(-1, mid)
    -- winding: counter-clockwise from outside
    if (nx > 0) or (nz < 0) then a, c, d, e = c, a, e, d end
    push(b, a[1], a[2], a[3], r0, g0, b0, kind); push(b, c[1], c[2], c[3], r0, g0, b0, kind); push(b, d[1], d[2], d[3], r1, g1, b1, kind)
    push(b, a[1], a[2], a[3], r0, g0, b0, kind); push(b, d[1], d[2], d[3], r1, g1, b1, kind); push(b, e[1], e[2], e[3], r1, g1, b1, kind)
    M.quad(b, at(-1, mid), at(1, mid), at(1, y1), at(-1, y1), nx, 0, nz, color)
  end
end

-- Rounded solid: rings { height, radius_x, radius_z, offset_z } stacked along
-- the local y axis, shaded smoothly around so few sides still look round.
-- (ox, oy, oz) is the origin and `rot` its orientation.
function M.lathe(b, ox, oy, oz, rot, rings, sides, color)
  local pts = {}
  for r, ring in ipairs(rings) do
    local prev, nxt = rings[math.max(1, r - 1)], rings[math.min(#rings, r + 1)]
    local dy, dr = nxt[1] - prev[1], (nxt[2] + nxt[3]) - (prev[2] + prev[3])
    local slope = math.abs(dy) > 1e-6 and -dr / 2 / dy or 0 -- >0 faces up
    pts[r] = {}
    for i = 0, sides do
      local a = i / sides * math.pi * 2
      local ca, sa = math.cos(a), math.sin(a)
      local x, y, z = M.apply(rot, ca * ring[2], ring[1], sa * ring[3] + (ring[4] or 0))
      local n = math.sqrt(1 + slope * slope)
      local nx, ny, nz = M.apply(rot, ca / n, slope / n, sa / n)
      local cr, cg, cb = M.shade(color, nx, ny, nz)
      pts[r][i] = { ox + x, oy + y, oz + z, cr, cg, cb }
    end
  end
  local down = rings[2][1] < rings[1][1]
  local function tri(p, q, s)
    push(b, p[1], p[2], p[3], p[4], p[5], p[6], 1)
    push(b, q[1], q[2], q[3], q[4], q[5], q[6], 1)
    push(b, s[1], s[2], s[3], s[4], s[5], s[6], 1)
  end
  for r = 1, #rings - 1 do
    local closed_lo, closed_hi = rings[r][2] == 0, rings[r + 1][2] == 0
    for i = 0, sides - 1 do
      local a, c, d, e = pts[r][i], pts[r][i + 1], pts[r + 1][i + 1], pts[r + 1][i]
      if down then a, c, d, e = c, a, e, d end
      if not closed_lo then tri(a, d, c) end
      if not closed_hi then tri(a, e, d) end
    end
  end
end

-- Flat convex polygon facing up, from { x, z } points in order.
function M.polygon(b, points, y, color)
  for i = 2, #points - 1 do
    local p, q, r = points[1], points[i], points[i + 1]
    M.triangle(b, { p[1], y, p[2] }, { q[1], y, q[2] }, { r[1], y, r[2] }, 0, 1, 0, color)
  end
end

-- Thin rectangle standing on a building face (window, door, sign). `face` is
-- "+x", "-x", "+z" or "-z"; u runs along the face, v is height.
function M.panel(b, face, plane, u, v, w, h, color, offset)
  offset = offset or 0.03
  local u0, u1, v0, v1 = u - w / 2, u + w / 2, v - h / 2, v + h / 2
  if face == "+x" or face == "-x" then
    local sign = face == "+x" and 1 or -1
    local x = plane + sign * offset
    M.quad(b, { x, v0, u0 }, { x, v0, u1 }, { x, v1, u1 }, { x, v1, u0 }, sign, 0, 0, color)
  else
    local sign = face == "+z" and 1 or -1
    local z = plane + sign * offset
    M.quad(b, { u0, v0, z }, { u1, v0, z }, { u1, v1, z }, { u0, v1, z }, 0, 0, sign, color)
  end
end

-- Rounded organic mass (tree canopy, shrub): a ring-stacked ellipsoid with a
-- gentle deterministic wobble so no two look identical. `seed` varies the
-- wobble; `top` tints the upper rings lighter than `color`.
function M.blob(b, cx, cy, cz, rx, ry, rz, sides, color, top, seed)
  top = top or color
  seed = seed or 0
  local rings = { { -1, 0 }, { -0.62, 0.78 }, { 0, 1 }, { 0.62, 0.8 }, { 1, 0 } }
  local function point(ring, i)
    local a = i / sides * math.pi * 2
    local wobble = 1 + 0.1 * math.sin(a * 3 + seed) + 0.06 * math.sin(a * 5 + seed * 2.3)
    local r = ring[2] * wobble
    return { cx + math.cos(a) * rx * r, cy + ring[1] * ry, cz + math.sin(a) * rz * r }, a
  end
  for ri = 1, #rings - 1 do
    local lo, hi = rings[ri], rings[ri + 1]
    local mix = (ri - 1) / (#rings - 2)
    local c = { color[1] + (top[1] - color[1]) * mix, color[2] + (top[2] - color[2]) * mix,
      color[3] + (top[3] - color[3]) * mix, 1 }
    for i = 0, sides - 1 do
      local p1, a1 = point(lo, i)
      local p2 = point(lo, i + 1)
      local p3 = point(hi, i + 1)
      local p4 = point(hi, i)
      local am = a1 + math.pi / sides
      local ny = (ri <= 2) and -0.2 or 0.7
      if ri == 1 then ny = -0.5 elseif ri == #rings - 1 then ny = 0.9 end
      local hx, hz = math.cos(am), math.sin(am)
      if lo[2] == 0 then
        auto_triangle(b, p3, p4, p1, hx, ny, hz, c) -- apex below: skip degenerate edge
      elseif hi[2] == 0 then
        auto_triangle(b, p1, p2, p3, hx, ny, hz, c)
      else
        auto_triangle(b, p1, p2, p3, hx, ny, hz, c)
        auto_triangle(b, p1, p3, p4, hx, ny, hz, c)
      end
    end
  end
end

return M
