-- Counts how often LuaJIT throws away all the code it has compiled, on a server with players.
-- Copy it to garrysmod/lua/, then type in the console of the server: lua_openscript bench_jit.lua
-- The server keeps running. The result comes after a minute. Compare it with and without 0_jit.lua,
-- once the server has been running for a few minutes.
local SECONDS, MARKS = 60, 10

local traceinfo = jit.util and jit.util.traceinfo
if not traceinfo then print("bench_jit: this server does not have jit.util.traceinfo") return end

-- The game disables jit.attach, which would tell. But the numbers of the traces start again from 1
-- after a flush: the first ones are then other traces, or do not exist yet.
local marks = {}
local function hasFlushed()
	local changed = 0
	for i = 1, MARKS do
		local info = traceinfo(i)
		local mark = info and info.nins .. " " .. info.nk .. " " .. info.nexit or nil
		if marks[i] and marks[i] ~= mark then changed = changed + 1 end
		marks[i] = mark
	end
	-- One or two may also leave with the function they belong to
	return changed > MARKS / 2
end

local ticks, flushes = 0, 0
hasFlushed()
hook.Add("Tick", "bench_jit", function()
	ticks = ticks + 1
	if hasFlushed() then flushes = flushes + 1 end
end)

timer.Create("bench_jit", SECONDS, 1, function()
	hook.Remove("Tick", "bench_jit")

	local traces = 0
	for i = 1, 65535 do
		if traceinfo(i) then traces = traces + 1 end
	end

	print("LuaJIT:  " .. tostring(jit.version) .. ", " .. tostring(jit.arch) .. (lemni and ", Rusty or Lemni SRCDS" or ""))
	print("Traces:  " .. traces .. (traces > 1000 and " (more than the default limit of 1000)" or ""))
	-- Two flushes during the same tick only count once
	print("Flushes: at least " .. flushes .. " in " .. ticks .. " ticks")
end)

print("bench_jit: result in " .. SECONDS .. " seconds")
