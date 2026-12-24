-- Loading and saving against a stand-in for Defold's sys.save and a scratch
-- file system held in memory, so damage can be done to a save on purpose.
local check = require "tests.check"
local suite = check.suite()

local files = {}
local function copy(v)
  if type(v) ~= "table" then return v end
  local out = {}
  for k, x in pairs(v) do out[k] = copy(x) end
  return out
end
local real_open, real_sys = io.open, sys
local function with_files(fn)
  files = {}
  sys = {
    get_save_file = function(_, name) return "mem:" .. name end,
    load = function(p) local f = files[p]; if f == "damaged" then error("bad file") end; return copy(f or {}) end,
    save = function(p, t) files[p] = copy(t); return true end,
  }
  io.open = function(p, mode)
    if p:sub(1, 4) ~= "mem:" then return real_open(p, mode) end
    if mode == "rb" then
      if files[p] == nil then return nil end
      return { read = function() return files[p] end, close = function() end }
    end
    return { write = function(_, bytes) files[p] = copy(bytes) end, close = function() end }
  end
  local ok, err = pcall(fn)
  io.open, sys = real_open, real_sys
  if not ok then error(err, 0) end
end

local storage = require "save.storage"
local schema = require "save.schema"
local sim = require "story.sim"
local profile = require "story.profile"
local SAVE = "mem:atlas_save"

local function semester()
  local data = schema.fresh()
  data.story = assert(sim.new(profile.default(), 9))
  assert(sim.plan_autoplan(data.story))
  assert(sim.confirm_plan(data.story))
  return data
end

suite:test("a damaged save is set aside and the copy from the last start is used", function()
  with_files(function()
    storage.save(semester())
    local data, notice = storage.load(sim.sanitize)
    check.equal(notice, nil)
    check.equal(data.story.phase, "locked")
    files[SAVE] = "damaged"
    data, notice = storage.load(sim.sanitize)
    check.contains(notice, "went back")
    check.equal(data.story.phase, "locked")
    storage.save(data)
    check.equal(files["mem:atlas_save_damaged"], "damaged", "the bytes survive the next save")
  end)
end)

suite:test("a damaged save with no earlier copy starts fresh but is not destroyed", function()
  with_files(function()
    files[SAVE] = "damaged"
    local data, notice = storage.load(sim.sanitize)
    check.contains(notice, "fresh plan")
    check.equal(data.story, nil)
    storage.save(data)
    check.equal(files["mem:atlas_save_damaged"], "damaged")
  end)
end)

suite:test("a timetable that was tampered with is not played; the earlier copy is", function()
  with_files(function()
    storage.save(semester())
    storage.load(sim.sanitize)
    files[SAVE].story.baseline.items[1].estimate = 15
    files[SAVE].sum = nil
    local data, notice = storage.load(sim.sanitize)
    check.contains(notice, "went back")
    check.equal(data.story.baseline.items[1].estimate, 180)
    check.equal(files["mem:atlas_save_backup"].story.baseline.items[1].estimate, 15, "original kept as it was")
  end)
end)

suite:test("one changed figure in a save that still reads is noticed", function()
  with_files(function()
    storage.save(semester())
    storage.load(sim.sanitize)
    files[SAVE].story.stress = files[SAVE].story.stress + 1
    local data, notice = storage.load(sim.sanitize)
    check.contains(notice, "went back")
    check.equal(data.story.stress, 2)
    -- with no earlier copy the readable save is kept, and said to be doubtful
    files["mem:atlas_save_good"] = nil
    data, notice = storage.load(sim.sanitize)
    check.contains(notice, "slightly damaged")
    check.equal(data.story.stress, 3)
    storage.save(data)
    local _, after = storage.load(sim.sanitize)
    check.equal(after, nil, "the next save is sound again")
  end)
end)

suite:test("damage to an old semester is noticed too, and an ordinary one is not mistaken for it", function()
  with_files(function()
    local data = semester()
    for i = 1, 12 do data.story_history[i] = { overall = 60 + i, name = "Alex", record = i > 4 and { day = i } or nil } end
    storage.save(data)
    data.story_history[5].record = nil -- what the game does to its oldest full record
    data.story_history[13] = { overall = 99, name = "Alex" }
    storage.save(data)
    local _, notice = storage.load(sim.sanitize)
    check.equal(notice, nil)
    files[SAVE].story_history[2].overall = 7
    _, notice = storage.load(sim.sanitize)
    check.contains(notice, "went back")
  end)
end)

suite:test("a save from before the check was kept still opens", function()
  with_files(function()
    storage.save(semester())
    files[SAVE].sum = nil
    local data, notice = storage.load(sim.sanitize)
    check.equal(notice, nil)
    check.equal(data.story.phase, "locked")
  end)
end)

suite:test("a first start has nothing to copy and nothing to say", function()
  with_files(function()
    local data, notice = storage.load(sim.sanitize)
    check.equal(notice, nil)
    check.equal(data.story, nil)
    check.equal(files["mem:atlas_save_good"], nil)
  end)
end)

return suite:run()
