-- Lemni SRCDS and Rusty SRCDS already raise these limits
if lemni then return end

-- By default LuaJIT keeps 1000 traces and 512 KB of machine code. Once one of them is reached it
-- throws everything away and starts again, forever if the addons need more than that.
-- These are only limits: 28000 traces take some 5 MB of machine code and 13 MB of Lua memory.
-- To see if a server reaches the default limits: tests/bench_jit.lua
if jit and jit.opt and jit.opt.start then
	jit.opt.start("maxtrace=32000", "maxmcode=32768")
end
