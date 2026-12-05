local harness = {}
local tests = {}

local function show(value, seen)
  if type(value) == "string" then return string.format("%q", value) end
  if type(value) ~= "table" then return tostring(value) end
  seen = seen or {}
  if seen[value] then return "<cycle>" end
  seen[value] = true
  local parts = {}
  for k, v in pairs(value) do
    parts[#parts + 1] = "[" .. show(k, seen) .. "] = " .. show(v, seen)
  end
  seen[value] = nil
  table.sort(parts)
  return "{ " .. table.concat(parts, ", ") .. " }"
end

local function same(a, b)
  if type(a) ~= "table" or type(b) ~= "table" then return a == b end
  for k, v in pairs(a) do
    if not same(v, b[k]) then return false end
  end
  for k in pairs(b) do
    if a[k] == nil then return false end
  end
  return true
end

function harness.test(name, fn)
  tests[#tests + 1] = { name = name, fn = fn }
end

function harness.eq(actual, expected, label)
  if not same(actual, expected) then
    error((label and (label .. ": ") or "") .. "expected " .. show(expected) .. ", got " .. show(actual), 2)
  end
end

function harness.ok(cond, label)
  if not cond then error(label or "condition is false", 2) end
end

function harness.has(haystack, needle, label)
  if type(haystack) ~= "string" or not haystack:find(needle, 1, true) then
    error((label and (label .. ": ") or "") .. show(needle) .. " not found in " .. show(haystack), 2)
  end
end

-- io.write because the game stubs replace the global print
function harness.run()
  local passed, failed = 0, 0
  for _, t in ipairs(tests) do
    local success, message = xpcall(t.fn, debug.traceback)
    if success then
      passed = passed + 1
    else
      failed = failed + 1
      io.write("FAIL ", t.name, "\n", tostring(message), "\n")
    end
  end
  io.write(passed, " passed, ", failed, " failed\n")
  return failed
end

return harness
