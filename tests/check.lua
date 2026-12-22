-- Minimal test helper shared by tests/*_test.lua. Each test file builds a suite
-- with check.suite(), registers cases with suite:test(name, fn) and returns
-- suite:run() so tests/run_tests.py can report results.
local M = {}

local function describe(value)
  if type(value) == "string" then return string.format("%q", value) end
  return tostring(value)
end

function M.equal(actual, expected, label)
  if actual ~= expected then
    error((label or "value") .. ": expected " .. describe(expected) .. ", got " .. describe(actual), 2)
  end
end

function M.truthy(value, label)
  if not value then error((label or "condition") .. " should be true", 2) end
end

function M.falsy(value, label)
  if value then error((label or "condition") .. " should be false", 2) end
end

function M.contains(text, fragment, label)
  if type(text) ~= "string" or not text:find(fragment, 1, true) then
    error((label or "text") .. ": " .. describe(text) .. " should contain " .. describe(fragment), 2)
  end
end

function M.suite()
  local suite = { cases = {} }
  function suite:test(name, fn) self.cases[#self.cases + 1] = { name = name, fn = fn } end
  function suite:run()
    local passed, failures = 0, {}
    for _, case in ipairs(self.cases) do
      local ok, err = pcall(case.fn)
      if ok then passed = passed + 1 else failures[#failures + 1] = case.name .. ": " .. tostring(err) end
    end
    return { passed = passed, total = #self.cases, failures = failures }
  end
  return suite
end

return M
