-- The fictional student's profile. Every field is a broad, made-up life
-- circumstance chosen from a short list: no health, identity or other
-- sensitive details, and nothing is taken from the player's real plan.
local M = {}

M.NAME_MAX = 20

M.fields = {
  { id = "load", label = "Course load", options = {
    { id = "light", label = "Light" }, { id = "standard", label = "Standard" }, { id = "heavy", label = "Heavy" } } },
  { id = "job", label = "Part-time job", options = {
    { id = "none", label = "None" }, { id = "weekend", label = "Weekends" }, { id = "weekday", label = "Weekdays" } } },
  { id = "commute", label = "Commute", options = {
    { id = "campus", label = "Lives on campus" }, { id = "long", label = "Long commute" } } },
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
  return { name = "Alex", load = "standard", job = "weekend", commute = "campus", care = "none", focus = "balance" }
end

-- Returns a clean copy or nil, reason.
function M.validate(p)
  if type(p) ~= "table" then return nil, "No profile." end
  local name = type(p.name) == "string" and p.name:gsub("[^\32-\126]", ""):gsub("^%s+", ""):gsub("%s+$", "") or ""
  if name == "" then return nil, "Give your fictional student a first name." end
  local clean = { name = name:sub(1, M.NAME_MAX) }
  for _, f in ipairs(M.fields) do
    if not valid[f.id][p[f.id]] then return nil, "Choose an option for " .. f.label .. "." end
    clean[f.id] = p[f.id]
  end
  return clean
end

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
