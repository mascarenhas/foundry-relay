rockspec_format = "3.0"
package = "foundry-relay"
version = "0.2.0-1"
source = {
   url = "git+https://github.com/mascarenhas/foundry-relay.git",
   tag = "v0.2.0",
}
description = {
   summary = "Foundry VTT REST and WebSocket relay written in Titan with titan-mk",
   homepage = "https://github.com/mascarenhas/foundry-relay",
   license = "MIT",
}
dependencies = {
   "lua ~> 5.5",
   "titan ~> 0.7",
   "titan-mk ~> 0.2",
}

-- LuaRocks loads rockspecs with an empty _ENV: only string literals and
-- concatenation below.

-- Linux/macOS link one --static executable; Titan 0.7 replays any required
-- OpenSSL link flags recorded for titan.ssl automatically at final link.
local unix_openssl = ''

-- Windows (MSYS2 CLANG64 SDK) builds a single executable linking the app's
-- modules directly (against titan.dll and mk.dll); --static is unsupported there.
local windows_env = 'set "CC=clang" && set "AR=llvm-ar" && set "RANLIB=llvm-ranlib" && set "RC=llvm-rc" && '
   .. 'set "TITAN_RUNTIME_PREBUILT=1" && set "TITAN_PROBE_CACHE_DISABLE=1" && '
local windows_flags = ' -DUSING_UV_SHARED=1 -I"$(LUA_DIR)\\include" -L"$(LUA_DIR)\\lib" -lcrypto'
   .. ' --ldflag=-Wl,--stack,8388608'

build = {
   type = "command",
   build_command = unix_openssl
      .. '"$(SCRIPTS_DIR)/titanc" --incremental --static --output build --exe build/foundry-relay foundry_relay',
   platforms = {
      unix = {
         install = {
            bin = { ["foundry-relay"] = "build/foundry-relay" },
         },
      },
      windows = {
         build_command = windows_env .. '"$(SCRIPTS_DIR)\\titanc.exe" --incremental --output build'
            .. windows_flags .. ' --exe build\\bin\\foundry-relay.exe foundry_relay',
         -- The executable finds titan.dll and mk.dll through the default Titan
         -- path (`<bin>/../lib/titan/0.7`); Titan 0.7 links app modules into the .exe.
         install = {
            bin = { ["foundry-relay.exe"] = "build/bin/foundry-relay.exe" },
         },
      },
   },
}

-- `luarocks test [-- --coverage] [-- runner arguments]`: builds the relay and
-- its native suite with the Titan compiler next to LuaRocks, then runs it.
test = {
   type = "command",
   script = "scripts/rock-test.lua",
   flags = { "$(SCRIPTS_DIR)", "$(LUA_DIR)" },
}
