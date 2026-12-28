-- Time of the functions that glua-turbo changes on a dedicated server, for the table of the README.
-- Copy it to garrysmod/lua/, then type in the console of the server: lua_openscript bench_calls.lua
-- It adds 4 bots, measures for some seconds and writes garrysmod/data/bench_calls.txt. The server is slow meanwhile and
-- the bots and entities stay there: do not run it with players, and start the server again before each run.
-- Run it without glua-turbo, then with it.
local TURBO = CEntityGetTable ~= nil

RunConsoleCommand("sv_hibernate_think", "1")
util.AddNetworkString("bench_calls")

local tests = {}
-- With a second code, the first one is for the original game, which does not have the function of the second one
local function add(name, init, code, turboCode)
	tests[#tests + 1] = { name = name, init = init, code = TURBO and turboCode or code, times = {} }
end

for _, kind in ipairs({ "entity", "player", "weapon", "npc", "nextbot", "vehicle" }) do
	add(kind .. ".field", "local e = B." .. kind, "x = x + e.field")
	add(kind .. ".missing", "local e = B." .. kind, "if e.missing then x = x + 1 end")
	add(kind .. ".GetPos", "local e = B." .. kind, "if e.GetPos then x = x + 1 end")
	add(kind .. ".field = value", "local e = B." .. kind, "e.field = i")
end
add("Entity(1)", "", "if Entity(1) then x = x + 1 end")
add("Entity:GetTable", "local e = B.entity", "if e:GetTable() then x = x + 1 end")
add("Entity:GetClass", "local e = B.entity", "if e:GetClass() == 'prop_physics' then x = x + 1 end")
add("Entity:IsPlayer", "local e = B.entity", "if e:IsPlayer() then x = x + 1 end")
add("Player:IsPlayer", "local e = B.player", "if e:IsPlayer() then x = x + 1 end")
add("Entity:IsNPC", "local e = B.entity", "if e:IsNPC() then x = x + 1 end")
add("Entity:IsWeapon", "local e = B.entity", "if e:IsWeapon() then x = x + 1 end")
add("Entity:IsNextBot", "local e = B.entity", "if e:IsNextBot() then x = x + 1 end")
add("Entity:LookupSequence, number 8", "local e = B.player local name = e:GetSequenceName(8)", "x = x + e:LookupSequence(name)")
add("Entity:LookupSequence, number 100", "local e = B.player local name = e:GetSequenceName(100)", "x = x + e:LookupSequence(name)")
add("Entity:LookupSequence, number 387", "local e = B.player local name = e:GetSequenceName(387)", "x = x + e:LookupSequence(name)")
add("Entity:LookupSequence, unknown name", "local e = B.player", "x = x + e:LookupSequence('unknown')")
add("Player:UserID", "local e = B.player", "x = x + e:UserID()")
add("Player:SteamID", "local e = B.player", "if e:SteamID() then x = x + 1 end")
add("Player:SteamID64", "local e = B.player", "if e:SteamID64() then x = x + 1 end")
add("Player:SetPos", "local e = B.player local pos = e:GetPos()", "e:SetPos(pos)")
add("Player:LagCompensation, on and off", "local e = B.player", "e:LagCompensation(true) e:LagCompensation(false)")
add("Player:GetEyeTrace", "local e = B.player", "e:GetEyeTrace()")
add("Player:GetEyeTraceNoCursor", "local e = B.player", "e:GetEyeTraceNoCursor()")
add("Entity spawned and removed", "", "local e = ents.Create('info_target') e:Spawn() e:Remove()")
add("Weapon given and removed", "local e = B.player", "e:Give('weapon_medkit') e:StripWeapon('weapon_medkit')")
add("weapons.Get", "", "weapons.Get('weapon_medkit')")
add("util.BlastDamage / util.BlastDamageSqr, nobody near", "local pos, w = Vector(0, 0, 15000), game.GetWorld()", "util.BlastDamage(w, w, pos, 100, 10)", "util.BlastDamageSqr(w, w, pos, 100, 10)")
add("util.BlastDamage / util.BlastDamageSqr, a player near", "B.player:SetPos(B.start) local pos, w = B.start + Vector(0, 0, 40), game.GetWorld()", "util.BlastDamage(w, w, pos, 100, 10)", "util.BlastDamageSqr(w, w, pos, 100, 10)")
add("player.GetAll / player.All", "", "local t = player.GetAll() for j = 1, #t do if t[j] then x = x + 1 end end", "local n, t = player.All() for j = 1, n do if t[j] then x = x + 1 end end")
add("player.GetCount / player.Count", "", "x = x + player.GetCount()", "x = x + player.Count()")
add("ents.GetAll / ents.All", "", "local t = ents.GetAll() x = x + #t", "local n, t = ents.All() x = x + n")
add("ents.GetCount / ents.Count", "", "x = x + ents.GetCount()", "x = x + ents.Count()")
add("game.SinglePlayer", "", "if game.SinglePlayer() then x = x + 1 end")
add("game.IsDedicated", "", "if game.IsDedicated() then x = x + 1 end")
add("math.Clamp", "", "x = x + math.Clamp(i, 10, 50)")
add("table.Random, 20 keys", "local t = B.keys", "table.Random(t)")
add("table.Shuffle, 20 values", "local t = B.list", "table.Shuffle(t)")
add("SortedPairs, 20 keys", "local t = B.keys", "for k, v in SortedPairs(t) do x = x + v end")
add("table.remove / table.Remove, first of 200", "local t = {} for j = 1, 200 do t[j] = j end", "t[#t + 1] = i table.remove(t, 1)", "t[#t + 1] = i table.Remove(t, 1)")
add("string.Trim", "local s = '  some text with a few words in it  '", "x = x + #string.Trim(s)")
add("string.Replace, nothing to replace", "local s = 'some text with a few words in it'", "x = x + #string.Replace(s, '@', '#')")
add("string.Replace, 7 spaces", "local s = 'some text with a few words in it'", "x = x + #string.Replace(s, ' ', '_')")
add("string.Explode / string.SplitString, 8 words", "local s = 'some text with a few words in it'", "x = x + #string.Explode(' ', s)", "x = x + #string.SplitString(' ', s)")
add("net.Start alone", "", "net.Start('bench_calls') net.Abort()")
add("net.WriteType, a string", "", "net.Start('bench_calls') net.WriteType('hello') net.Abort()")
add("net.WriteType, a color", "local c = Color(1, 2, 3)", "net.Start('bench_calls') net.WriteType(c) net.Abort()")
add("net.WriteTable, 9 values in 4 tables", "local t = B.nested", "net.Start('bench_calls') net.WriteTable(t) net.Abort()")
add("net.WriteTable, a list of 50 numbers", "local t = B.numbers", "net.Start('bench_calls') net.WriteTable(t, true) net.Abort()")
add("net.WriteString / net.WriteSteamID64", "local id = '76561198012345678'", "net.Start('bench_calls') net.WriteString(id) net.Abort()", "net.Start('bench_calls') net.WriteSteamID64(id) net.Abort()")
add("Entity:GetPos (not changed)", "local e = B.entity", "if e:GetPos() then x = x + 1 end")

local ROUNDS, SECONDS = 5, 0.006

local function prepare()
	scripted_ents.Register({ Type = "nextbot", Base = "base_nextbot", Initialize = function(self) self:SetModel("models/kleiner.mdl") end,
		RunBehaviour = function() while true do coroutine.yield() end end }, "bench_nextbot")

	local ply = player.GetAll()[1]
	local function make(class, model, script)
		local ent = ents.Create(class)
		if model then ent:SetModel(model) end
		if script then ent:SetKeyValue("vehiclescript", script) end
		ent:SetPos(ply:GetPos() + Vector(300, 0, 40))
		ent:Spawn()
		return ent
	end

	B = { entity = make("prop_physics", "models/props_c17/oildrum001.mdl"), player = ply, npc = make("npc_kleiner"), nextbot = make("bench_nextbot"),
		vehicle = make("prop_vehicle_jeep", "models/buggy.mdl", "scripts/vehicles/jeep_test.txt"), start = ply:GetPos(),
		weapon = IsValid(ply:GetWeapon("weapon_fists")) and ply:GetWeapon("weapon_fists") or ply:Give("weapon_fists"),
		keys = {}, list = {}, numbers = {}, nested = { a = 1, b = "two", c = { 1, 2, 3 }, d = { x = 1, y = { z = true } }, e = vector_up } }
	for _, ent in pairs(B) do if isentity(ent) then ent.field = 1 end end
	for i = 1, 20 do B.keys["key" .. (i * 7919 % 101)] = i B.list[i] = i end
	for i = 1, 50 do B.numbers[i] = i * 1.5 end

	hook.Add("EntityTakeDamage", "bench_calls", function() return true end) -- nobody dies

	-- Each test is a function of its own, twice: in the second one LuaJIT does not compile the loop, as when a call to
	-- the engine is next to it
	for i, test in ipairs(tests) do
		local source = "return function(n) " .. test.init .. " local x = 0 for i = 1, n do " .. test.code .. " end return x end"
		test.run = { CompileString(source, "bench " .. i)(), CompileString(source, "bench interpreted " .. i)() }
		jit.off(test.run[2])
	end
end

local function measure(test, mode)
	local run = test.run[mode]
	local start = SysTime()
	run(50)
	-- As many calls as needed for SECONDS
	local count = math.Clamp(math.floor(SECONDS / ((SysTime() - start) / 50)), 50, 1000000)
	start = SysTime()
	run(count)
	return (SysTime() - start) / count * 1e9
end

timer.Simple(2, function() for _ = 1, 4 do RunConsoleCommand("bot") end end)
timer.Simple(5, function()
	prepare()
	local round, i = 1, 0
	timer.Create("bench_calls", 0, 0, function()
		i = i + 1
		if i > #tests then i, round = 1, round + 1 end
		local test = tests[i]
		if round <= ROUNDS then
			for mode = 1, 2 do
				test.times[mode] = test.times[mode] or {}
				table.insert(test.times[mode], measure(test, mode))
			end
			return
		end

		timer.Remove("bench_calls")
		local lines = { "nanoseconds for one call: when LuaJIT compiles the caller, when it does not" }
		for _, t in ipairs(tests) do
			for mode = 1, 2 do table.sort(t.times[mode]) end
			local middle = math.ceil(ROUNDS / 2)
			lines[#lines + 1] = string.format("%s\t%.1f\t%.1f", t.name, t.times[1][middle], t.times[2][middle])
		end
		file.Write("bench_calls.txt", table.concat(lines, "\n") .. "\n")
		print("The times are in garrysmod/data/bench_calls.txt")
	end)
end)
