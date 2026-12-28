# glua-turbo
Garrysmod: SpeedUp Your server!

# Installation

| File | Where to put it |
|:---|:---|
| `0_jit.lua`, `1_meta.lua`, `2_random_patches.lua`, `3_glua_ext.lua`, `4_net.lua` | `garrysmod/lua/autorun/` (server and clients) |
| `derma_convar_fix.lua` | `garrysmod/lua/autorun/client/` |
| `hook_v2.lua` or `hook.lua` | `garrysmod/lua/includes/modules/hook.lua`, in place of the original |

Keep the numbers in the names: the scripts are loaded in this order.

Only install one hook library:
- `hook_v2.lua` has priorities (`HOOK_HIGH`, `POST_HOOK`...) and takes the place of the one of ULib, whose priorities still work.
- `hook.lua` is smaller and ignores priorities. ULib replaces it with its own, so it is of no use with ULib.

Time of `hook.Run` on a real server with one bot, for 8 events in turn, in nanoseconds (medians of 3 runs, Linux):

| Hooks on the event | 1 | 4 | 16 | 40 |
|:---|---:|---:|---:|---:|
| Original, 32-bit | 113 | 224 | 641 | 1574 |
| `hook.lua`, 32-bit | 7 | 29 | 44 | 559 |
| `hook_v2.lua`, 32-bit | 8 | 29 | 183 | 102 |
| Original, 64-bit | 116 | 254 | 737 | 1838 |
| `hook.lua`, 64-bit | 8 | 27 | 45 | 573 |
| `hook_v2.lua`, 64-bit | 7 | 138 | 553 | 106 |

# The limits of LuaJIT

By default, LuaJIT keeps 1000 traces (pieces of compiled code). When it needs more, it throws all of them away and starts again. `0_jit.lua` raises the limit to 32000.

Time of a call when many functions with a loop of their own are used in turn, in nanoseconds, measured outside the game:

| Functions | 300 | 1000 | 3000 |
|:---|---:|---:|---:|
| Default, 32-bit | 9483 | 8408 | 8264 |
| `0_jit.lua`, 32-bit | 507 | 812 | 1222 |
| Default, 64-bit | 11500 | 10392 | 8352 |
| `0_jit.lua`, 64-bit | 1040 | 1704 | 1378 |

These functions only do Lua. Expect less on a real server, where the calls to the engine interrupt the traces. To see if yours reaches the default limit, run `tests/bench_jit.lua` with players, without `0_jit.lua` and then with it: it counts how often the compiled code is thrown away during a minute.

# With Rusty SRCDS or Lemni SRCDS

The scripts work there. The parts that the server already does natively turn themselves off (limits of LuaJIT, entity tables, `Entity:IsPlayer` and the like, `net.WriteType`, `net.WriteTable`, `string.Trim`, `Player:SetPos`).

The server compiles the hook libraries it recognizes. It knows the `hook.lua` of the main branch of Garry's Mod, but up to version 1.3.1 neither the one of the x86-64 branch nor the current one of ULib:

| Hooks on the event | 1 | 4 | 16 | 40 |
|:---|---:|---:|---:|---:|
| Original, recognized | 24 | 40 | 74 | 144 |
| Original of the x86-64 branch, up to 1.3.1 | 105 | 237 | 740 | 1842 |
| ULib, recognized | 38 | 71 | 170 | 369 |
| ULib, up to 1.3.1 | 167 | 258 | 617 | 1376 |
| `hook_v2.lua` | 83 | 130 | 159 | 238 |

So do not install a hook library there, except `hook_v2.lua` up to version 1.3.1, with the x86-64 branch or with ULib.

`player.All()` and `player.Count()` need a version later than 1.2.4: before, `player.Iterator()` does not see players join or leave.

# With gmsv_async_stdout

Both can be installed on an original server. [gmsv_async_stdout](https://github.com/Augaton/gmsv_async_stdout) is of no use on Rusty SRCDS or Lemni SRCDS, which already write the console from another thread.

# Tests

`luajit tests/run.lua`

# Credits
- https://github.com/swampservers/contrib/blob/master/lua/swamp/sh_meta.lua
- https://github.com/Pika-Software/random-patches/blob/main/lua/autorun/!!!random_patches.lua
- https://github.com/SuperiorServers/dash/blob/master/lua/dash/libraries/hook.lua
