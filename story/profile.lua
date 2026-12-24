-- The player, who plays as themself. Every field is a broad circumstance chosen
-- from a short list, whichever is closest: no health, identity or other
-- sensitive details. It stays in the player's own save.
local M = {}

M.NAME_MAX = 20
M.NO_NAME = "You" -- a name is welcome, never required

M.fields = {
  { id = "load", label = "Course load", options = {
    { id = "light", label = "Light" }, { id = "standard", label = "Standard" }, { id = "heavy", label = "Heavy" } } },
  { id = "job", label = "Part-time job", options = {
    { id = "none", label = "None" }, { id = "weekend", label = "Weekends" }, { id = "weekday", label = "Weekdays" } } },
  { id = "commute", label = "Commute", options = {
    { id = "campus", label = "Live on campus" }, { id = "long", label = "Long commute" } } },
  { id = "care", label = "Family duties", options = {
    { id = "none", label = "None" }, { id = "some", label = "Some" } } },
  { id = "focus", label = "Hoping for", options = {
    { id = "grades", label = "Grades" }, { id = "career", label = "Career" }, { id = "build", label = "Build" }, { id = "balance", label = "Balance" } } },
}

local valid = {}
for _, f in ipairs(M.fields) do
  valid[f.id] = {}
  for _, o in ipairs(f.options) do valid[f.id][o.id] = true end
end

function M.default()
  return { name = "", load = "standard", job = "weekend", commute = "campus", care = "none", focus = "balance" }
end

-- Returns a clean copy or nil, reason.
function M.validate(p)
  if type(p) ~= "table" then return nil, "No profile." end
  local name = type(p.name) == "string" and p.name:gsub("[^\32-\126]", ""):gsub("^%s+", ""):gsub("%s+$", "") or ""
  if name == "" then name = M.NO_NAME end
  local clean = { name = name:sub(1, M.NAME_MAX) }
  for _, f in ipairs(M.fields) do
    if not valid[f.id][p[f.id]] then return nil, "Choose an option for " .. f.label .. "." end
    clean[f.id] = p[f.id]
  end
  return clean
end

-- "Your semester, Sam." or "Your semester.": the name where there is one.
function M.called(p, words) return p.name ~= M.NO_NAME and p.name ~= "" and (words .. ", " .. p.name) or words end

function M.option_label(field_id, option_id)
  for _, f in ipairs(M.fields) do
    if f.id == field_id then
      for _, o in ipairs(f.options) do if o.id == option_id then return o.label end end
    end
  end
  return option_id
end

function M.describe(p)
  local parts = {}
  for _, f in ipairs(M.fields) do parts[#parts + 1] = f.label .. ": " .. M.option_label(f.id, p[f.id]) end
  return table.concat(parts, "; ")
end

return M
