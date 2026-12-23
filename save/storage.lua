-- Reads and writes the save file with Defold's sys.save/sys.load (stored in
-- the browser's IndexedDB on HTML5, in the user's app-data folder natively).
-- Local only: no accounts, no network.
local schema = require "save.schema"

local M = {}

local APP = "OpportunityAtlas"
local FILE, BACKUP = "atlas_save", "atlas_save_backup"

local function path(name) return sys.get_save_file(APP, name) end

-- Returns data, notice. notice is nil or a sentence for the player.
function M.load(story_sanitizer)
  local ok, raw = pcall(sys.load, path(FILE))
  if not ok then
    return schema.fresh(), "Your saved progress could not be opened, so a fresh plan was started. " ..
      "The original file was left untouched."
  end
  local data, issues = schema.sanitize(raw, story_sanitizer)
  if #issues > 0 then
    -- Keep the original before anything overwrites it.
    pcall(sys.save, path(BACKUP), raw)
    local unreadable = 0
    for _, issue in ipairs(issues) do
      if issue:sub(1, 9) ~= "migrated:" then unreadable = unreadable + 1 end
    end
    if unreadable == 0 then
      return data, "Your earlier semester was saved as a read-only record because the game now plans by the minute. " ..
        "A backup of the original save was kept."
    end
    return data, "Some saved items could not be read (" .. unreadable .. ") and were skipped. " ..
      "A backup of the original save was kept."
  end
  return data, nil
end

function M.save(data)
  local ok, result = pcall(sys.save, path(FILE), data)
  if not ok or result == false then return false end
  return true
end

return M
