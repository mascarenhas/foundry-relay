-- `luarocks test` driver. LuaRocks passes its tool directory (where titanc
-- lives) and the SDK prefix; remaining arguments go to the native test
-- runner, except a leading `--coverage`, which builds and runs the
-- instrumented images instead (Linux/macOS).
local scripts_dir, sdk_dir = arg[1], arg[2]
if not (scripts_dir and sdk_dir) then
   io.stderr:write("usage: lua scripts/rock-test.lua SCRIPTS_DIR LUA_DIR [--coverage] [runner arguments...]\n")
   os.exit(2)
end
local windows = package.config:sub(1, 1) == "\\"
local coverage = arg[3] == "--coverage"
local runner_args = {}
for index = coverage and 4 or 3, #arg do runner_args[#runner_args + 1] = arg[index] end

local function quote(text)
   if windows then return '"' .. text .. '"' end
   return "'" .. text:gsub("'", "'\\''") .. "'"
end

local function run(command)
   io.stderr:write("+ " .. command .. "\n")
   if not os.execute(command) then os.exit(1) end
end

local function output(command)
   local pipe = assert(io.popen(command))
   local text = pipe:read("a"):gsub("%s+$", "")
   local ok = pipe:close()
   return ok and text or nil
end

local function arguments()
   local quoted = {}
   for index = 1, #runner_args do quoted[index] = quote(runner_args[index]) end
   return #quoted > 0 and (" " .. table.concat(quoted, " ")) or ""
end

if windows then
   if coverage then
      io.stderr:write("rock-test.lua: --coverage is supported on Linux and macOS\n")
      os.exit(2)
   end
   local env = 'set "CC=clang" && set "AR=llvm-ar" && set "RANLIB=llvm-ranlib" && set "RC=llvm-rc" && '
      .. 'set "TITAN_RUNTIME_PREBUILT=1" && set "TITAN_PROBE_CACHE_DISABLE=1" && '
   local titanc = quote(scripts_dir .. "\\titanc.exe") .. " --incremental --output build"
      .. " -DUSING_UV_SHARED=1 -I" .. quote(sdk_dir .. "\\include") .. " -L" .. quote(sdk_dir .. "\\lib")
      .. " -lcrypto --ldflag=-Wl,--stack,8388608"
   run(env .. titanc .. " --exe build\\bin\\foundry-relay.exe foundry_relay")
   -- The standalone-process test relocates a static executable (Linux/macOS).
   run(env .. titanc .. " --test --tree . --test-dir tests --test-exclude tests.process_test"
      .. " --exe build\\bin\\relay-tests.exe")
   -- The suite loads lua55.dll and native DLLs from the SDK bin directory,
   -- its compiled test DLL from build\lib\titan\0.7, and titan.dll/mk.dll
   -- from the SDK provider directory.
   run('set "PATH=' .. scripts_dir .. ';%PATH%" && set "TITAN_PATH_0_7=%CD%\\build\\lib\\titan\\0.7;'
      .. sdk_dir .. '\\lib\\titan\\0.7" && '
      .. "build\\bin\\relay-tests.exe" .. arguments())
   os.exit(0)
end

local titanc = quote(scripts_dir .. "/titanc")

if not coverage then
   run(titanc .. " --incremental --static --output build --exe build/foundry-relay foundry_relay")
   run(titanc .. " --incremental --static --output build --test --tree . --test-dir tests"
      .. " --exe build/relay-tests")
   run("RELAY_TEST_EXECUTABLE=build/foundry-relay build/relay-tests" .. arguments())
   os.exit(0)
end

-- Coverage objects live in their own output trees, so ordinary builds are
-- unaffected. The server and the suite reset and dump their counters
-- independently, so each image owns a separate tree. Titan 0.7 uses built-in
-- relaxed-atomic LLVM line counters and writes reports without gcov or Python.
local root = assert(output("pwd"), "cannot determine the working directory")
local clean_env = "env -u TITAN_FILTER "
run("rm -rf build/coverage-app build/coverage-tests")
run(clean_env .. titanc .. " --static --output build/coverage-app --coverage"
   .. " --exe build/coverage-app/foundry-relay foundry_relay")
run(clean_env .. titanc .. " --static --output build/coverage-tests --coverage"
   .. " --test --tree . --test-dir tests --exe build/coverage-tests/relay-tests foundry_relay")
run("mkdir -p build/coverage-app/.coverage/report build/coverage-tests/.coverage/report")
run(clean_env .. "RELAY_TEST_EXECUTABLE=build/coverage-app/foundry-relay RELAY_TEST_COVERAGE_REPORT="
   .. quote(root .. "/build/coverage-app/.coverage/report") .. " build/coverage-tests/relay-tests" .. arguments())
