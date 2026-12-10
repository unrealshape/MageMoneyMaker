local SPECS = {
  "matcher_spec", "corpus_spec", "chat_spec", "services_spec", "messages_spec", "trade_spec",
  "merchant_spec", "stats_spec", "settings_spec", "group_spec", "payments_spec", "raidmarks_spec", "portallock_spec", "commands_spec", "scaling_spec", "grouppanel_spec", "ui_spec", "bar_spec",
  "inv_spec", "names_spec", "robust_spec", "limits_spec",
  "layers_spec",
}

ROOT = arg[0]:match("^(.*)[/\\]tests[/\\][^/\\]+$") or (arg[0]:match("[/\\]") and "." or "..")
package.path = ROOT .. "/tests/?.lua;" .. package.path

local harness = require("harness")
Wow = require("wow")
test, eq, ok, has = harness.test, harness.eq, harness.ok, harness.has

local files = Wow.tocFiles(ROOT)
for _, name in ipairs({ "run", "harness", "wow", "corpus" }) do
  files[#files + 1] = "tests/" .. name .. ".lua"
end
for _, name in ipairs(SPECS) do
  files[#files + 1] = "tests/" .. name .. ".lua"
end

local broken = 0
for _, path in ipairs(files) do
  local chunk, message = loadfile(ROOT .. "/" .. path)
  if not chunk then
    broken = broken + 1
    io.write("FAIL syntax ", path, "\n", message, "\n")
  end
end
if broken > 0 then
  io.write("0 passed, ", broken, " failed\n")
  os.exit(1)
end

for _, name in ipairs(SPECS) do
  dofile(ROOT .. "/tests/" .. name .. ".lua")
end

os.exit(harness.run() == 0 and 0 or 1)
