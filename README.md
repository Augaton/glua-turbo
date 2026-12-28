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

Time of one call on a real server with 4 bots, in nanoseconds (medians of 18 starts, Linux, sandbox on gm_construct, version 2026.04.29, `public` and `x86-64` branches). When a name has two functions, the first one is from the game and the second one is the function that glua-turbo adds.

| Call | Original, 32-bit | glua-turbo, 32-bit | Original, 64-bit | glua-turbo, 64-bit |
|:---|---:|---:|---:|---:|
| `entity.field` | 104 | 50 | 108 | 63 |
| `entity.missing` | 102 | 47 | 108 | 47 |
| `entity.GetPos` | 25 | 25 | 25 | 25 |
| `entity.field = value` | 123 | 30 | 136 | 28 |
| `player.field` | 110 | 57 | 112 | 60 |
| `player.missing` | 107 | 56 | 108 | 63 |
| `player.GetPos` | 27 | 29 | 29 | 30 |
| `player.field = value` | 127 | 28 | 140 | 27 |
| `weapon.field` | 107 | 79 | 109 | 64 |
| `weapon.missing` | 105 | 70 | 106 | 68 |
| `weapon.GetPos` | 31 | 36 | 27 | 31 |
| `weapon.field = value` | 123 | 28 | 135 | 27 |
| `npc.field` | 177 | 32 | 190 | 29 |
| `npc.missing` | 186 | 39 | 205 | 39 |
| `npc.GetPos` | 91 | 35 | 94 | 31 |
| `npc.field = value` | 122 | 27 | 135 | 26 |
| `nextbot.field` | 179 | 34 | 192 | 29 |
| `nextbot.missing` | 186 | 41 | 206 | 40 |
| `nextbot.GetPos` | 92 | 35 | 94 | 32 |
| `nextbot.field = value` | 124 | 28 | 135 | 27 |
| `vehicle.field` | 179 | 33 | 191 | 30 |
| `vehicle.missing` | 188 | 39 | 206 | 39 |
| `vehicle.GetPos` | 91 | 36 | 96 | 32 |
| `vehicle.field = value` | 123 | 27 | 134 | 26 |
| `Entity(1)` | 51 | 68 | 40 | 59 |
| `Entity:GetTable` | 88 | 34 | 96 | 39 |
| `Entity:GetClass` | 88 | 36 | 86 | 56 |
| `Entity:IsPlayer` | 37 | 31 | 39 | 36 |
| `Player:IsPlayer` | 38 | 34 | 40 | 37 |
| `Entity:IsNPC` | 39 | 32 | 39 | 36 |
| `Entity:IsWeapon` | 39 | 33 | 39 | 36 |
| `Entity:IsNextBot` | 37 | 31 | 41 | 36 |
| `Entity:LookupSequence`, number 8 | 292 | 310 | 266 | 292 |
| `Entity:LookupSequence`, number 100 | 1320 | 372 | 1280 | 402 |
| `Entity:LookupSequence`, number 387 | 4480 | 402 | 4720 | 428 |
| `Entity:LookupSequence`, unknown name | 9820 | 9710 | 10400 | 10300 |
| `Player:UserID` | 76 | 44 | 76 | 42 |
| `Player:SteamID` | 93 | 43 | 104 | 44 |
| `Player:SteamID64` | 483 | 42 | 214 | 42 |
| `Player:SetPos` | 23200 | 21600 | 12500 | 14300 |
| `Player:LagCompensation`, on and off | 140 | 215 | 154 | 208 |
| `Player:GetEyeTrace` | 7620 | 7700 | 8210 | 6940 |
| `Player:GetEyeTraceNoCursor` | 8380 | 7580 | 7490 | 8060 |
| An entity spawned, then removed | 18800 | 19200 | 15300 | 15400 |
| A weapon given, then removed | 330000 | 303000 | 283000 | 266000 |
| `weapons.Get` | 23100 | 16200 | 20400 | 16500 |
| `util.BlastDamage` / `util.BlastDamageSqr`, nobody near | 803 | 712 | 460 | 900 |
| `util.BlastDamage` / `util.BlastDamageSqr`, a player near | 23000 | 8400 | 16300 | 7530 |
| `player.GetAll` / `player.All` | 445 | 56 | 434 | 52 |
| `player.GetCount` / `player.Count` | 131 | 29 | 109 | 28 |
| `ents.GetAll` / `ents.All` | 16600 | 24 | 13000 | 24 |
| `ents.GetCount` / `ents.Count` | 4030 | 27 | 2490 | 26 |
| `game.SinglePlayer` | 22 | 17 | 20 | 21 |
| `game.IsDedicated` | 25 | 19 | 24 | 21 |
| `math.Clamp` | 45 | 34 | 40 | 30 |
| `table.Random`, 20 keys | 284 | 259 | 251 | 224 |
| `table.Shuffle`, 20 values | 343 | 341 | 137 | 141 |
| `SortedPairs`, 20 keys | 4770 | 3520 | 5390 | 4540 |
| `table.remove` / `table.Remove`, first of 200 | 332 | 57 | 183 | 60 |
| `string.Trim` | 953 | 237 | 873 | 229 |
| `string.Replace`, nothing to replace | 270 | 61 | 257 | 50 |
| `string.Replace`, 7 spaces | 1070 | 1100 | 667 | 601 |
| `string.Explode` / `string.SplitString`, 8 words | 815 | 765 | 494 | 429 |
| `net.Start` alone (not changed) | 107 | 107 | 91 | 91 |
| `net.WriteType`, a string | 281 | 250 | 204 | 185 |
| `net.WriteType`, a color | 488 | 447 | 295 | 295 |
| `net.WriteTable`, 9 values in 4 tables | 6680 | 3830 | 4900 | 2890 |
| `net.WriteTable`, a list of 50 numbers | 10100 | 7550 | 6980 | 5510 |
| `net.WriteString` / `net.WriteSteamID64` | 219 | 439 | 210 | 353 |
| `Entity:GetPos` (not changed) | 152 | 152 | 164 | 191 |

- This is for code that LuaJIT does not compile, as when there is a call to the engine next to it. In a loop that it does compile, most of the times of glua-turbo that are under 100 here become 1 or less, but not the original ones that call the engine.
- `field` is a value of the table of the entity, `missing` a name that has no value, and `GetPos` only finds the function, without calling it.
- The times above 5000 change by 5 to 25 % from one start to another: small differences there mean nothing. `Player:SetPos` changes even more: compared in the same start, glua-turbo adds 250 to 300 nanoseconds to it. `Entity:GetPos` is the same function in both cases, so its difference is chance. `string.SplitString` takes as long as `string.Explode` when both are compared in the same start.
- On the 32-bit version, `weapon.field` and `weapon.missing` take either about 35 or about 80 with glua-turbo, depending on the start.
- Some calls are slower than the original: finding a function of an entity through a weapon, by a few nanoseconds, `Entity(1)`, `Entity:LookupSequence` for the first 15 animations of a model, by about 20 nanoseconds, and `Player:LagCompensation`. `net.WriteSteamID64` takes more time than `net.WriteString`, but sends 41 bits instead of 144.
- `util.BlastDamageSqr` takes about 150 nanoseconds more for each player on the server: with 28 players and nothing near, 4600 against 440 to 780 for `util.BlastDamage`. With objects near, the original takes much longer, as it also damages them: about 300000 with 80 objects.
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

These functions only do Lua. Expect less on a real server, where the calls to the engine interrupt the traces.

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
