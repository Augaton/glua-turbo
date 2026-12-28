# glua-turbo
Garrysmod: SpeedUp Your server!

# Installation

| File | Where to put it |
|:---|:---|
| `1_meta.lua`, `2_random_patches.lua`, `3_glua_ext.lua`, `4_net.lua` | `garrysmod/lua/autorun/` (server and clients) |
| `derma_convar_fix.lua` | `garrysmod/lua/autorun/client/` |
| `hook_v2.lua` or `hook.lua` | `garrysmod/lua/includes/modules/hook.lua`, in place of the original |

Keep the numbers in the names: the scripts are loaded in this order.

Only install one hook library:
- `hook_v2.lua` has priorities (`HOOK_HIGH`, `POST_HOOK`...) and takes the place of the one of ULib, whose priorities still work.
- `hook.lua` is smaller and ignores priorities. ULib replaces it with its own, so it is of no use with ULib.

Time of `hook.Run` on a real server with one bot, for 8 events in turn, in nanoseconds (medians of 3 starts, Linux, x86-64 branch 2026.04.29). In the last column the events have 1, 40, 2, 9, 1, 20, 3 and 5 hooks:

| Hooks on the event | 1 | 4 | 16 | 40 | 1 to 40 |
|:---|---:|---:|---:|---:|---:|
| Original, 32-bit | 99 | 239 | 862 | 2446 | 617 |
| `hook.lua`, 32-bit | 14 | 21 | 68 | 152 | 86 |
| `hook_v2.lua`, 32-bit | 14 | 38 | 75 | 169 | 52 |
| Original, 64-bit | 97 | 241 | 900 | 2475 | 581 |
| `hook.lua`, 64-bit | 15 | 22 | 66 | 130 | 80 |
| `hook_v2.lua`, 64-bit | 14 | 41 | 73 | 137 | 49 |

With 4 hooks, `hook.lua` took some 170 ns in one start out of three. To measure your own server, see the top of `tests/bench_hooks.lua`.

# With Rusty SRCDS or Lemni SRCDS

The scripts work there. The parts that the server already does natively turn themselves off (entity tables, types, `net.WriteType`, `Player:SetPos`).

The server compiles the hook libraries it recognizes. It knows the `hook.lua` of the main branch of Garry's Mod, but up to version 1.3.1 neither the one of the x86-64 branch nor the current one of ULib:

| Hooks on the event | 1 | 4 | 16 | 40 |
|:---|---:|---:|---:|---:|
| Original, recognized | 24 | 40 | 74 | 144 |
| Original of the x86-64 branch, up to 1.3.1 | 105 | 237 | 740 | 1842 |
| ULib, recognized | 38 | 71 | 170 | 369 |
| ULib, up to 1.3.1 | 167 | 258 | 617 | 1376 |
| `hook_v2.lua`, before 1.0.3 | 83 | 130 | 159 | 238 |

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
