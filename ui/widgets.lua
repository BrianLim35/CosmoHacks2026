-- Immediate-style GUI helpers in the spirit of the rehearsal GUI: a screen is
-- rebuilt from state by calling these functions, and every interactive element
-- registers itself so mouse picking and keyboard focus share one list.
-- Keyboard focus is remembered by element id across rebuilds.
local theme = require "ui.theme"
local skin = require "ui.skin"

local M = {}
M.__index = M

function M.new()
  return setmetatable({ nodes = {}, items = {}, spots = {}, focus_id = nil, editing = nil, keyboard = false }, M)
end

function M:clear()
  for _, n in ipairs(self.nodes) do gui.delete_node(n) end
  self.nodes, self.items, self.spots, self.hot, self.said = {}, {}, {}, nil, {}
  self.low, self.alert = nil, nil
end

-- Remembers the lowest edge drawn so far, so a panel can end where its content does.
local function reach(self, bottom)
  if self.low and bottom < self.low then self.low = bottom end
end

local function track(self, node)
  self.nodes[#self.nodes + 1] = node
  return node
end

function M:box(x, y, w, h, color, pivot)
  local n = gui.new_box_node(vmath.vector3(x, y, 0), vmath.vector3(w, h, 0))
  gui.set_color(n, color)
  if pivot then gui.set_pivot(n, pivot) end
  reach(self, y - h / 2)
  return track(self, n)
end

-- A box with rounded corners, optionally floating on a soft shadow.
function M:card(x, y, w, h, color, shadow)
  if shadow then skin.shadow(self:box(x, y - 3, w + 24, h + 24, color)) end
  return skin.round(self:box(x, y, w, h, color))
end

-- Text node. opts: font (theme.fonts key), color, pivot, width (wraps), scale.
-- Returns the node and its laid-out height.
function M:text(x, y, value, opts)
  opts = opts or {}
  local font = opts.font or "body"
  if self.said and value ~= "" then self.said[#self.said + 1] = value end -- for screen readers (ui/page_text.lua)
  local n = gui.new_text_node(vmath.vector3(x, y, 0), value)
  gui.set_font(n, theme.fonts[font])
  gui.set_color(n, opts.color or theme.ink)
  gui.set_pivot(n, opts.pivot or gui.PIVOT_CENTER)
  if opts.scale then gui.set_scale(n, vmath.vector3(opts.scale, opts.scale, 1)) end
  local height = theme.line_height[font]
  if opts.width then
    gui.set_line_break(n, true)
    gui.set_size(n, vmath.vector3(opts.width, 0, 0))
    local metrics = resource.get_text_metrics(gui.get_font_resource(theme.fonts[font]), value,
      { width = opts.width, line_break = true, leading = 1, tracking = 0 })
    height = math.max(height, metrics.height)
  end
  reach(self, y - (opts.pivot == gui.PIVOT_NW and height or height / 2))
  track(self, n)
  return n, height
end

-- Shortens text to fit `width` pixels in `font` (monospace estimate).
function M.fit(value, width, font)
  local max_chars = math.floor(width / theme.char_width[font or "body"])
  if #value <= max_chars then return value end
  return value:sub(1, math.max(1, max_chars - 3)) .. "..."
end

local STYLES = {
  primary = { theme.blue, theme.white },
  secondary = { theme.panel_alt, theme.ink },
  selected = { theme.amber, theme.ink },
  danger = { theme.red, theme.white },
  story = { theme.story, theme.white },
  quiet = { vmath.vector4(1, 1, 1, 0.0), theme.ink },
}

-- Fill colour under the mouse: a little lighter on dark, darker on light.
local function hovered(c)
  local k = (c.x + c.y + c.z) / 3 > 0.6 and -0.06 or 0.07
  return vmath.vector4(c.x + k, c.y + k, c.z + k, math.max(c.w, 0.9))
end

-- Registers a clickable, focusable button. opts: id, style, enabled (default
-- true), font, hint (shown small under the label), description (for focus).
function M:button(x, y, w, h, label, fn, opts)
  opts = opts or {}
  local enabled = opts.enabled ~= false
  local style = STYLES[opts.style or "primary"]
  local fill, ink = style[1], style[2]
  if not enabled then fill, ink = theme.disabled, theme.muted end
  local node = skin.round(self:box(x, y, w, h, fill))
  local font = opts.font or "body"
  -- opts.name: what it is called when its words are drawn separately
  if label ~= "" then self:text(x, y + (opts.hint and 7 or 0), M.fit(label, w - 12, font), { font = font, color = ink }) end
  if opts.hint then self:text(x, y - 11, M.fit(opts.hint, w - 10, "small"), { font = "small", color = enabled and opts.hint_color or ink }) end
  if enabled then
    self.items[#self.items + 1] = { id = opts.id or label, kind = "button", node = node, fn = fn, x = x, y = y, w = w, h = h, fill = fill, label = opts.name or label,
      primary = opts.style == "story" }
  end
  return node
end

-- Single-line text input bound to model.value. opts: id, placeholder, max.
function M:field(x, y, w, h, model, opts)
  opts = opts or {}
  local id = opts.id or "field"
  local active = self.editing == id
  skin.round(self:box(x, y, w + 4, h + 4, active and theme.focus or theme.muted))
  local node = skin.round(self:box(x, y, w, h, theme.field))
  local shown = model.value
  local color = theme.ink
  if shown == "" and not active then shown, color = opts.placeholder or "", theme.muted end
  local max_chars = math.floor((w - 20) / theme.char_width.body)
  if #shown > max_chars then shown = "..." .. shown:sub(-(max_chars - 3)) end
  self:text(x - w / 2 + 10, y, shown .. (active and "_" or ""), { pivot = gui.PIVOT_W, color = color })
  self.items[#self.items + 1] = { id = id, kind = "field", node = node, model = model, max = opts.max or 60,
    x = x, y = y, w = w, h = h, on_submit = opts.on_submit, label = opts.name and (opts.name .. ", " .. (model.value == "" and "empty" or model.value)) }
end

-- The panel's main action: its first story-style button. Choices in a
-- decision are never a default; they must be picked deliberately.
function M:primary()
  for _, item in ipairs(self.items) do
    if item.primary and not tostring(item.id):find("^decide:") then return item end
  end
  return nil
end

-- An area that only answers the mouse, given where it was clicked. Whatever it
-- does must also be possible with buttons, for the keyboard.
-- opts: hover(x, y) follows the mouse and is called without a place when it
-- leaves; drag(x, y) follows it while the button is held; drop(x, y) ends that.
function M:spot(x, y, w, h, id, fn, opts)
  opts = opts or {}
  self.spots[#self.spots + 1] = { x = x, y = y, w = w, h = h, id = id, fn = fn, hover = opts.hover, drag = opts.drag, drop = opts.drop }
end

function M:spot_named(id)
  for _, s in ipairs(self.spots) do if s.id == id then return s end end
  return nil
end

-- Something the keyboard can work inside, such as the timetable. `keys` is a
-- table of functions by key name; the ones it leaves out do what they always do.
function M:area(x, y, w, h, id, label, keys)
  self.items[#self.items + 1] = { id = id, kind = "area", x = x, y = y, w = w, h = h, label = label, keys = keys }
end

function M:spot_at(x, y)
  for _, s in ipairs(self.spots) do
    if math.abs(x - s.x) <= s.w / 2 and math.abs(y - s.y) <= s.h / 2 then return s end
  end
  return nil
end

function M:item_at(x, y)
  for i = #self.items, 1, -1 do
    local item = self.items[i]
    if item.node and gui.pick_node(item.node, x, y) then return item end
  end
  return nil
end

-- A button that was just pressed answers with a short darker flash.
function M:flash(id)
  local item = id and self:find(id)
  if not item or item.kind ~= "button" then return end
  local c = item.fill
  gui.set_color(item.node, vmath.vector4(c.x * 0.72, c.y * 0.72, c.z * 0.72, math.max(c.w, 0.9)))
  gui.animate(item.node, "color", c, gui.EASING_OUTQUAD, 0.22)
end

-- Lights up the button under the mouse. Only colours change, nothing is rebuilt.
function M:hover(x, y)
  local item = self:item_at(x, y)
  local spot = not item and self:spot_at(x, y) or nil
  local before = self.under and self.under ~= (spot and spot.id) and self:spot_named(self.under)
  if before and before.hover then before.hover() end
  self.under = spot and spot.id
  if spot and spot.hover then spot.hover(x, y) end
  if item and item.kind ~= "button" then item = nil end
  if self.hot == (item and item.node) then return end
  for _, other in ipairs(self.items) do
    if self.hot and other.node == self.hot then gui.set_color(other.node, other.fill) end
  end
  self.hot = item and item.node
  if item then gui.set_color(item.node, hovered(item.fill)) end
end

-- Outlines the first of `ids` that is on screen (the tutorial's pointer).
function M:point_at(ids)
  for _, id in ipairs(ids or {}) do
    local item = self:find(id)
    if item then
      local n = self:card(item.x, item.y, item.w + 10, item.h + 10, theme.focus)
      gui.move_below(n, item.node)
      return item
    end
  end
  return nil
end

function M:find(id)
  for i, item in ipairs(self.items) do
    if item.id == id then return item, i end
  end
  return nil
end

-- Sends one item to the end of the keyboard order.
function M:focus_last(id)
  local item, index = self:find(id)
  if item then table.insert(self.items, table.remove(self.items, index)) end
end

function M:focused()
  if not self.focus_id then return nil end
  return (self:find(self.focus_id))
end

function M:move_focus(delta)
  if #self.items == 0 then return end
  local _, index = self:find(self.focus_id or "")
  if not index then index = delta > 0 and 0 or 1 end
  index = (index - 1 + delta) % #self.items + 1
  self.focus_id = self.items[index].id
  self.keyboard = true
end

-- Moves to the nearest item in a direction (dx, dy are -1, 0 or 1): what lies
-- straight ahead counts for more than what is merely close.
function M:move_towards(dx, dy)
  local from = self:focused()
  if not from then return self:move_focus((dx + dy * -1) >= 0 and 1 or -1) end
  local best, least
  for _, item in ipairs(self.items) do
    if item ~= from then
      -- how far its nearest edge is ahead, and how far it is off to the side
      local ahead, aside
      if dx ~= 0 then
        ahead = (item.x - from.x) * dx - (item.w + from.w) / 2
        aside = math.max(0, math.abs(item.y - from.y) - (item.h + from.h) / 2 + 4)
        if (item.x - from.x) * dx <= 4 then ahead = nil end
      else
        ahead = (item.y - from.y) * dy - (item.h + from.h) / 2
        aside = math.max(0, math.abs(item.x - from.x) - (item.w + from.w) / 2 + 4)
        if (item.y - from.y) * dy <= 4 then ahead = nil end
      end
      if ahead and ahead > -8 then
        local far = math.max(0, ahead) + aside * 3 + (dx ~= 0 and math.abs(item.y - from.y) or math.abs(item.x - from.x)) * 0.05
        if not least or far < least then best, least = item, far end
      end
    end
  end
  if best then self.focus_id = best.id end
  self.keyboard = true
end

-- Activates an item (click or Enter). Fields start editing instead.
function M:activate(item)
  if not item then return false end
  self.focus_id = item.id
  if item.kind == "field" then
    self.editing = item.id
    return true
  end
  self.editing = nil
  if item.fn then item.fn() end
  return true
end

-- Applies typed text or backspace to the field being edited. Returns true when
-- the input was consumed.
function M:edit(text, backspace)
  if not self.editing then return false end
  local item = self:find(self.editing)
  if not item then self.editing = nil; return false end
  local model = item.model
  if backspace then
    model.value = model.value:sub(1, -2)
  elseif text then
    -- Printable ASCII only: the bundled font has no other glyphs.
    local clean = text:gsub("[^\32-\126]", "")
    model.value = (model.value .. clean):sub(1, item.max)
  end
  return true
end

function M:draw_focus()
  if not self.keyboard then return end
  local item = self:focused()
  if not item then return end
  local w, h = item.w + 10, item.h + 10
  self:box(item.x, item.y + h / 2, w, 4, theme.focus)
  self:box(item.x, item.y - h / 2, w, 4, theme.focus)
  self:box(item.x - w / 2, item.y, 4, h, theme.focus)
  self:box(item.x + w / 2, item.y, 4, h, theme.focus)
end

return M
