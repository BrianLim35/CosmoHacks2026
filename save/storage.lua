-- Reads and writes the save file with Defold's sys.save/sys.load (stored in
-- the browser's IndexedDB on HTML5, in the user's app-data folder natively).
-- Local only: no accounts, no network.
--
-- Every start that reads the save cleanly leaves a second copy of it. If the
-- file is ever damaged, that copy is used, and the damaged bytes are set aside
-- before anything can write over them.
local schema = require "save.schema"
local checksum = require "save.checksum"

local M = {}

-- Two builds on one address would share a save; a build made for comparing can
-- set its own name with `[atlas] save_name` (never set in the released game).
local APP = sys and sys.get_config_string and sys.get_config_string("atlas.save_name", "OpportunityAtlas") or "OpportunityAtlas"
local FILE, BACKUP, GOOD, DAMAGED = "atlas_save", "atlas_save_backup", "atlas_save_good", "atlas_save_damaged"
local SUM, LIST = "sum", "story_history"

local function sum_of(data)
  local list = data[LIST]
  local own = {}
  for k, v in pairs(data) do if k ~= LIST and k ~= SUM then own[k] = v end end
  return checksum.of(own) .. "-" .. (type(list) == "table" and checksum.of_list(list) or 0)
end

local function path(name) return sys.get_save_file(APP, name) end

-- Copies a file as it is, readable or not. True when the copy was made.
local function copy_file(from_name, to_name)
  local ok, done = pcall(function()
    local from = io.open(path(from_name), "rb")
    if not from then return false end
    local bytes = from:read("*a")
    from:close()
    local to = assert(io.open(path(to_name), "wb"))
    to:write(bytes)
    to:close()
    return true
  end)
  return ok and done
end

-- False when the file reads but is not what was written. Saves from before the
-- number was kept have nothing to check.
local function intact(raw)
  return type(raw) ~= "table" or raw[SUM] == nil or raw[SUM] == sum_of(raw)
end

local function earlier_copy(story_sanitizer)
  local ok, raw = pcall(sys.load, path(GOOD))
  if not ok or type(raw) ~= "table" or next(raw) == nil or not intact(raw) then return nil end
  return (schema.sanitize(raw, story_sanitizer))
end

-- Returns data, notice. notice is nil or a sentence for the player.
function M.load(story_sanitizer)
  local ok, raw = pcall(sys.load, path(FILE))
  local altered = ok and not intact(raw)
  if altered then
    -- without an earlier copy, what can be read is still better than nothing
    altered = earlier_copy(story_sanitizer) == nil
    ok = altered
  end
  if not ok then
    local kept = copy_file(FILE, DAMAGED) and " The damaged file was set aside." or ""
    local data = earlier_copy(story_sanitizer)
    if data then
      return data, "Your latest save could not be opened, so the game went back to the copy from the last time you started it." .. kept
    end
    return schema.fresh(), "Your saved progress could not be opened, so a fresh plan was started." .. kept
  end
  local had_story = type(raw) == "table" and type(raw.story) == "table"
  local data, issues = schema.sanitize(raw, story_sanitizer)
  if #issues == 0 and altered then
    copy_file(FILE, BACKUP)
    return data, "Your save was slightly damaged. Everything in it could still be read, but a figure may be wrong. A backup was kept."
  end
  if #issues == 0 then
    if type(raw) == "table" and next(raw) ~= nil then copy_file(FILE, GOOD) end
    return data, nil
  end
  copy_file(FILE, BACKUP) -- the original, before anything overwrites it
  local unreadable = 0
  for _, issue in ipairs(issues) do
    if issue:sub(1, 9) ~= "migrated:" then unreadable = unreadable + 1 end
  end
  if unreadable == 0 then
    return data, "Your earlier semester was saved as a read-only record because the game now plans by the minute. " ..
      "A backup of the original save was kept."
  end
  if had_story and not data.story then
    local earlier = earlier_copy(story_sanitizer)
    if earlier and earlier.story then
      data.story = earlier.story
      return data, "Your semester could not be read, so it went back to the copy from the last time you started the game. " ..
        "A backup of the original save was kept."
    end
  end
  return data, "Some saved items could not be read (" .. unreadable .. ") and were skipped. " ..
    "A backup of the original save was kept."
end

function M.save(data)
  data[SUM] = sum_of(data)
  local ok, result = pcall(sys.save, path(FILE), data)
  if not ok or result == false then return false end
  return true
end

return M
