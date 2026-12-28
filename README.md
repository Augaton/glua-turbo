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

Time of `hook.Run` on a real server with one bot, for 8 events in turn, in nanoseconds (medians of 3 starts, 8 for `hook.lua`, Linux, x86-64 branch 2026.04.29). In the last column the events have 1, 40, 2, 9, 1, 20, 3 and 5 hooks:

| Hooks on the event | 1 | 4 | 16 | 40 | 1 to 40 |
|:---|---:|---:|---:|---:|---:|
| Original, 32-bit | 99 | 239 | 862 | 2446 | 617 |
| `hook.lua`, 32-bit | 14 | 21 | 60 | 155 | 47 |
| `hook_v2.lua`, 32-bit | 14 | 38 | 75 | 169 | 52 |
| Original, 64-bit | 97 | 241 | 900 | 2475 | 581 |
| `hook.lua`, 64-bit | 15 | 26 | 62 | 133 | 45 |
| `hook_v2.lua`, 64-bit | 14 | 41 | 73 | 137 | 49 |

Up to version 1.0.3, `hook.lua` was 5 to 10 times slower than usual for some of these events in 11 starts out of 24. To measure your own server, see the top of `tests/bench_hooks.lua`.

# Times of the functions

Time of one call on a real server with 4 bots, in nanoseconds (medians of 9 starts, Linux, sandbox on gm_construct, version 2026.04.29, `public` and `x86-64` branches). When a name has two functions, the first one is from the game and the second one is the function that glua-turbo adds.

| Call | Original, 32-bit | glua-turbo, 32-bit | Original, 64-bit | glua-turbo, 64-bit |
|:---|---:|---:|---:|---:|
| `entity.field` | 104 | 59 | 108 | 66 |
| `entity.missing` | 101 | 54 | 103 | 55 |
| `entity.GetPos` | 25 | 25 | 25 | 25 |
| `entity.field = value` | 125 | 30 | 139 | 28 |
| `player.field` | 110 | 54 | 108 | 56 |
| `player.missing` | 108 | 60 | 105 | 60 |
| `player.GetPos` | 28 | 29 | 30 | 27 |
| `player.field = value` | 128 | 29 | 143 | 26 |
| `weapon.field` | 111 | 81 | 109 | 66 |
| `weapon.missing` | 107 | 71 | 107 | 56 |
| `weapon.GetPos` | 27 | 34 | 27 | 31 |
| `weapon.field = value` | 123 | 27 | 139 | 27 |
| `npc.field` | 176 | 33 | 193 | 28 |
| `npc.missing` | 186 | 40 | 208 | 37 |
| `npc.GetPos` | 90 | 35 | 94 | 30 |
| `npc.field = value` | 122 | 28 | 142 | 24 |
| `nextbot.field` | 179 | 34 | 195 | 30 |
| `nextbot.missing` | 186 | 42 | 215 | 40 |
| `nextbot.GetPos` | 90 | 34 | 95 | 30 |
| `nextbot.field = value` | 125 | 28 | 138 | 28 |
| `vehicle.field` | 177 | 32 | 215 | 29 |
| `vehicle.missing` | 186 | 39 | 208 | 38 |
| `vehicle.GetPos` | 91 | 35 | 102 | 32 |
| `vehicle.field = value` | 123 | 27 | 138 | 26 |
| `Entity(1)` | 51 | 68 | 43 | 59 |
| `Entity:GetTable` | 84 | 34 | 99 | 38 |
| `Entity:GetClass` | 90 | 36 | 90 | 56 |
| `Entity:IsPlayer` | 37 | 31 | 40 | 35 |
| `Player:IsPlayer` | 38 | 34 | 39 | 35 |
| `Entity:IsNPC` | 39 | 32 | 40 | 35 |
| `Entity:IsWeapon` | 39 | 32 | 40 | 35 |
| `Entity:IsNextBot` | 37 | 31 | 44 | 34 |
| `Entity:LookupSequence`, number 8 | 298 | 370 | 275 | 400 |
| `Entity:LookupSequence`, number 100 | 1340 | 376 | 1320 | 402 |
| `Entity:LookupSequence`, number 387 | 4510 | 402 | 4630 | 436 |
| `Entity:LookupSequence`, unknown name | 9850 | 9990 | 10700 | 10500 |
| `Player:UserID` | 77 | 44 | 77 | 40 |
| `Player:SteamID` | 94 | 44 | 105 | 42 |
| `Player:SteamID64` | 485 | 44 | 218 | 40 |
| `Player:SetPos` | 22200 | 21500 | 12800 | 14000 |
| `Player:LagCompensation`, on and off | 141 | 338 | 157 | 232 |
| `Player:GetEyeTrace` | 8850 | 8240 | 9220 | 6760 |
| `Player:GetEyeTraceNoCursor` | 9120 | 8030 | 8570 | 6770 |
| An entity spawned, then removed | 18700 | 19600 | 14800 | 15100 |
| A weapon given, then removed | 360000 | 306000 | 293000 | 266000 |
| `weapons.Get` | 26100 | 15700 | 25200 | 15100 |
| `util.BlastDamage` / `util.BlastDamageSqr`, nobody near | 811 | 1290 | 460 | 1330 |
| `util.BlastDamage` / `util.BlastDamageSqr`, a player near | 20400 | 15600 | 21500 | 8220 |
| `player.GetAll` / `player.All` | 496 | 57 | 471 | 51 |
| `player.GetCount` / `player.Count` | 133 | 29 | 107 | 28 |
| `ents.GetAll` / `ents.All` | 17100 | 25 | 13200 | 24 |
| `ents.GetCount` / `ents.Count` | 4380 | 28 | 2510 | 26 |
| `game.SinglePlayer` | 22 | 18 | 20 | 20 |
| `game.IsDedicated` | 25 | 19 | 24 | 21 |
| `math.Clamp` | 45 | 34 | 40 | 30 |
| `table.Random`, 20 keys | 287 | 260 | 250 | 222 |
| `table.Shuffle`, 20 values | 346 | 344 | 137 | 139 |
| `SortedPairs`, 20 keys | 4710 | 3690 | 5960 | 3290 |
| `table.remove` / `table.Remove`, first of 200 | 334 | 58 | 185 | 60 |
| `string.Trim` | 963 | 239 | 870 | 236 |
| `string.Replace`, nothing to replace | 273 | 61 | 237 | 52 |
| `string.Replace`, 7 spaces | 1160 | 1080 | 787 | 676 |
| `string.Explode` / `string.SplitString`, 8 words | 882 | 837 | 518 | 476 |
| `net.Start` alone (not changed) | 109 | 108 | 94 | 92 |
| `net.WriteType`, a string | 289 | 251 | 208 | 188 |
| `net.WriteType`, a color | 489 | 450 | 305 | 292 |
| `net.WriteTable`, 9 values in 4 tables | 6490 | 3880 | 5230 | 2910 |
| `net.WriteTable`, a list of 50 numbers | 10100 | 7750 | 6940 | 5540 |
| `net.WriteString` / `net.WriteSteamID64` | 221 | 550 | 214 | 484 |
| `Entity:GetPos` (not changed) | 160 | 166 | 188 | 187 |

- This is for code that LuaJIT does not compile, as when there is a call to the engine next to it. In a loop that it does compile, most of the times of glua-turbo that are under 100 here become 1 or less, but not the original ones that call the engine.
- `field` is a value of the table of the entity, `missing` a name that has no value, and `GetPos` only finds the function, without calling it.
- The times above 5000 change by 5 to 25 % from one start to another: small differences there mean nothing. `Player:SetPos` changes even more: compared in the same start, glua-turbo adds 250 to 300 nanoseconds to it.
- Some calls are slower than the original: finding a function of an entity through a weapon, by a few nanoseconds, `Entity(1)`, `Entity:LookupSequence` for the first 15 to 20 animations of a model, `Player:LagCompensation`, and `util.BlastDamageSqr` when nobody is near. `net.WriteSteamID64` takes more time than `net.WriteString`, but sends 41 bits instead of 144.
- Not measured: the functions that read a net message, and everything on the client.

To measure your own server, see the top of `tests/bench_calls.lua`.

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

The scripts work there. The parts that the server already does natively turn themselves off (limits of LuaJIT, entity tables, `Entity:GetClass`, `Entity:IsPlayer` and the like, `net.WriteType`, `net.WriteTable`, `string.Trim`, `Player:SetPos`).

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
