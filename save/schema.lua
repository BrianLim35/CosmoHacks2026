-- Save-file schema and validation (pure Lua). The save keeps the player's real
-- plan ("real") and the fictional story ("story") in separate sections so a
-- story event can never change real tasks. Invalid entries are dropped one by
-- one and reported; the caller keeps a backup of the original file before
-- writing a cleaned version, so nothing is deleted silently.
local dates = require "planner.dates"
local tasks = require "planner.tasks"
local progress = require "planner.progress"

local M = {}

M.VERSION = 1

function M.fresh()
  local real = tasks.new_state()
  real.progress = progress.new_state()
  return { version = M.VERSION, real = real, story = nil, story_archive = {}, story_history = {}, settings = { reduced_motion = false, tips_off = false, tips_seen = {} } }
end

local function is_table(v) return type(v) == "table" end

local function date_map(raw, check_value, issues, label)
  local out = {}
  if raw ~= nil and not is_table(raw) then issues[#issues + 1] = label .. " was not readable" return out end
  for k, v in pairs(raw or {}) do
    if dates.valid(k) and check_value(v) then out[k] = v else issues[#issues + 1] = label .. " entry skipped" end
  end
  return out
end

local function number_map(raw, issues, label)
  return date_map(raw, function(v) return type(v) == "number" and v >= 0 end, issues, label)
end

local function sanitize_progress(raw, issues)
  local clean = progress.new_state()
  if raw == nil then return clean end
  if not is_table(raw) then issues[#issues + 1] = "progress was not readable" return clean end
  for _, skill in ipairs(progress.SKILLS) do
    local v = is_table(raw.xp) and raw.xp[skill.id]
    if type(v) == "number" and v >= 0 then clean.xp[skill.id] = math.floor(v) end
  end
  clean.counted = number_map(raw.counted, issues, "daily count")
  clean.replans = number_map(raw.replans, issues, "replan count")
  clean.rest_days = date_map(raw.rest_days, function(v) return v == true end, issues, "rest day")
  for place, days in pairs(is_table(raw.place_days) and raw.place_days or {}) do
    if type(place) == "string" then
      clean.place_days[place] = date_map(days, function(v) return v == true end, issues, "place day")
    end
  end
  for id, when in pairs(is_table(raw.achievements) and raw.achievements or {}) do
    if type(id) == "string" and dates.valid(when) then clean.achievements[id] = when end
  end
  for key, v in pairs(is_table(raw.paid) and raw.paid or {}) do
    if type(key) == "string" and type(v) == "number" then clean.paid[key] = v end
  end
  for key, v in pairs(is_table(raw.bonus) and raw.bonus or {}) do
    if type(key) == "string" and v == true then clean.bonus[key] = true end
  end
  return clean
end

local function sanitize_real(raw, issues)
  local clean = tasks.new_state()
  if raw == nil then clean.progress = progress.new_state() return clean end
  if not is_table(raw) then
    issues[#issues + 1] = "real plan was not readable"
    clean.progress = progress.new_state()
    return clean
  end
  local seen, max_id = {}, 0
  for _, t in ipairs(is_table(raw.tasks) and raw.tasks or {}) do
    local ok = is_table(t)
    local task = ok and tasks.validate(t)
    local id = ok and t.id
    if task and type(id) == "number" and id >= 1 and not seen[id] and tasks.STATUSES[t.status]
      and dates.valid(t.created) then
      task.id, task.status, task.created = id, t.status, t.created
      task.moved = type(t.moved) == "number" and t.moved or 0
      task.checked_on = dates.valid(t.checked_on) and t.checked_on or nil
      task.repeated = t.repeated == true or nil
      seen[id] = true
      max_id = math.max(max_id, id)
      clean.tasks[#clean.tasks + 1] = task
    else
      issues[#issues + 1] = "a task could not be read"
    end
  end
  clean.next_id = math.max(max_id + 1, type(raw.next_id) == "number" and raw.next_id or 1)
  clean.days = date_map(raw.days, function(v)
    return is_table(v) and (v.rough == nil or type(v.rough) == "string")
  end, issues, "day note")
  clean.reviews = date_map(raw.reviews, function(v) return is_table(v) and dates.valid(v.completed) end, issues,
    "weekly review")
  local profile = is_table(raw.profile) and raw.profile or {}
  if type(profile.weekly_hours) == "number" and profile.weekly_hours >= 0 and profile.weekly_hours <= 80 then
    clean.profile.weekly_hours = profile.weekly_hours
  end
  for _, p in ipairs(is_table(profile.priorities) and profile.priorities or {}) do
    if type(p) == "number" and p >= 1 and p <= 4 and #clean.profile.priorities < 2 then
      clean.profile.priorities[#clean.profile.priorities + 1] = p
    end
  end
  clean.progress = sanitize_progress(raw.progress, issues)
  return clean
end

-- Returns a usable save and a list of readable issues (empty when clean).
-- story_sanitizer (optional) validates the fictional section.
function M.sanitize(raw, story_sanitizer)
  local issues = {}
  if not is_table(raw) or next(raw) == nil then return M.fresh(), issues end
  if type(raw.version) ~= "number" then issues[#issues + 1] = "save version missing" end
  if type(raw.version) == "number" and raw.version > M.VERSION then
    issues[#issues + 1] = "save was written by a newer version"
  end
  local data = M.fresh()
  data.real = sanitize_real(raw.real, issues)
  -- Stories from earlier formats are kept verbatim, read-only, never discarded.
  data.story_archive = is_table(raw.story_archive) and raw.story_archive or {}
  -- earlier semesters: only well-formed records, in order (never reordered)
  for _, h in ipairs(is_table(raw.story_history) and raw.story_history or {}) do
    if is_table(h) then data.story_history[#data.story_history + 1] = h end
  end
  if story_sanitizer then
    data.story = story_sanitizer(raw.story, issues, data)
  elseif raw.story ~= nil then
    data.story = raw.story -- kept untouched until a story module validates it
  end
  local settings = is_table(raw.settings) and raw.settings or {}
  data.settings.reduced_motion = settings.reduced_motion == true
  data.settings.tips_off = settings.tips_off == true
  data.settings.sound_off = settings.sound_off == true or nil
  data.settings.tutorial_seen = settings.tutorial_seen == true or nil
  data.settings.tips_seen = {}
  for id, seen in pairs(is_table(settings.tips_seen) and settings.tips_seen or {}) do
    if type(id) == "string" and seen == true then data.settings.tips_seen[id] = true end
  end
  return data, issues
end

return M
