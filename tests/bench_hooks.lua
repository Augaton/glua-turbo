-- Measures hook.Run on a dedicated server, for the table of the README.
-- Copy it to garrysmod/lua/, then type in the console of the server: lua_openscript bench_hooks.lua
-- The server freezes for a few seconds: do not run it with players.
-- Start the server again before each run: LuaJIT remembers what it has compiled.
local SAMPLES, EVENTS = 15, 8
local MIXED = { 1, 40, 2, 9, 1, 20, 3, 5 }

local function build(source) return CompileString(source, "bench_hooks") end

-- Nanoseconds of one hook.Run, for 8 events in turn
local function measure(label, counts)
	local names, total, hits = {}, 0, { 0 }
	for e = 1, EVENTS do
		names[e] = "bench_" .. label .. "_" .. e
		total = total + counts[e]
		for i = 1, counts[e] do
			-- Each hook has code of its own, as on a real server: LuaJIT treats copies of one function differently
			hook.Add(names[e], "bench" .. i, build("local hits = ... return function(a) hits[1] = hits[1] + a end")(hits))
		end
	end

	-- The loop too, or a size would be measured with what LuaJIT has compiled for the one before
	local rounds = math.max(1000, math.floor(40000 * EVENTS / total))
	local loop = build("local Run, names, rounds, events = ... return function() for _ = 1, rounds do for e = 1, events do Run(names[e], 1) end end end")(hook.Run, names, rounds, EVENTS)

	local times = {}
	for s = 1, SAMPLES do
		local start = SysTime()
		loop()
		times[s] = (SysTime() - start) / (rounds * EVENTS) * 1e9
	end

	for e = 1, EVENTS do
		for i = 1, counts[e] do hook.Remove(names[e], "bench" .. i) end
	end

	if hits[1] ~= SAMPLES * rounds * total then
		error("bench_hooks: " .. hits[1] .. " hooks called instead of " .. SAMPLES * rounds * total)
	end
	table.sort(times)
	return times[math.ceil(SAMPLES / 2)]
end

-- The file tells the libraries of this repository apart, the path shows if ULib has replaced them
local source = file.Read("includes/modules/hook.lua", "LUA") or ""
local library = source:find("GetULibTable", 1, true) and "hook_v2.lua" or source:find("hook_callbacks", 1, true) and "hook.lua" or "Original"
if library ~= "Original" then
	local limit = source:find("MANY_HOOKS", 1, true)
	if library == "hook.lua" and limit then
		library = library .. " (1.0.1 to 1.0.3)" -- they called the hooks through a loop at first
	else
		library = library .. ((limit or source:find("hook_compiled", 1, true)) and " (new)" or " (before the generated functions)")
	end
end

local row = { library .. ", " .. (jit.arch == "x64" and "64-bit" or "32-bit") }
for _, count in ipairs({ 1, 4, 16, 40 }) do
	local counts = {}
	for e = 1, EVENTS do counts[e] = count end
	row[#row + 1] = string.format("%.0f", measure(count, counts))
end
row[#row + 1] = string.format("%.0f", measure("mixed", MIXED))

print("LuaJIT:    " .. tostring(jit.version) .. " (" .. tostring(jit.version_num) .. "), " .. tostring(jit.arch))
print("hook.Call: " .. debug.getinfo(hook.Call, "S").short_src)
print("Server:    " .. tostring(VERSION) .. " " .. tostring(BRANCH) .. (lemni and ", Rusty or Lemni SRCDS" or ""))
print("| Hooks on the event | 1 | 4 | 16 | 40 | 1 to 40 |")
print("| " .. table.concat(row, " | ") .. " |")
