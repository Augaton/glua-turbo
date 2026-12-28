-- Checks the scripts against a small imitation of Garry's Mod.
-- From the root of the repository: luajit tests/run.lua

local original = {}
for k, v in pairs(_G) do original[k] = v end
local replaced = { math = { "Clamp" }, table = { "Random", "Shuffle", "Remove" }, string = { "SplitString" } }

local tick, engine_calls, timers

local function flushTimers()
	local queue = timers
	timers = {}
	for _, func in ipairs(queue) do func() end
end

-- A new game: nothing is left of the previous one
local realVersion = jit.version_num
local function newGame(realm, hookFile, isLemni, luajitVersion)
	jit.version_num = luajitVersion or realVersion
	for k in pairs(_G) do if original[k] == nil then _G[k] = nil end end
	for k, v in pairs(original) do _G[k] = v end
	for library, names in pairs(replaced) do
		for _, name in ipairs(names) do _G[library][name] = nil end
	end
	package.loaded.hook = nil
	for _, value in ipairs({ 0, true, print, coroutine.create(print) }) do debug.setmetatable(value, nil) end

	tick, engine_calls, timers = 1, {}, {}
	SERVER, CLIENT = realm == "server", realm == "client"
	lemni = isLemni and {} or nil

	local function count(name) engine_calls[name] = (engine_calls[name] or 0) + 1 end
	local function is(kind) return function(v) return original.type(v) == kind end end
	isstring, isnumber, isfunction, isbool, istable = is("string"), is("number"), is("function"), is("boolean"), is("table")
	ispanel = function() return false end

	local registry = { Color = {} }
	for _, name in ipairs({ "Entity", "Player", "Weapon", "NPC", "Vehicle", "NextBot", "PhysObj", "Vector", "Angle", "VMatrix" }) do
		registry[name] = { MetaName = name }
	end
	if CLIENT then registry.Panel = {} end
	debug.getregistry = function() return registry end
	function FindMetaTable(name) return registry[name] end

	for i, name in ipairs({ "BOOL", "NUMBER", "STRING", "TABLE", "FUNCTION", "THREAD", "ENTITY", "VECTOR", "ANGLE", "MATRIX", "PHYSOBJ" }) do
		_G["TYPE_" .. name] = i
	end
	TYPE_NIL, TYPE_COLOR = 0, 255
	function TypeID(v) count("TypeID") return original.type(v) == "table" and TYPE_TABLE or -1 end
	function type(v) count("type") return original.type(v) end

	-- Entities: userdata, with a table and an owner on the side
	local tables, owners, positions = {}, {}, {}
	local ENT = registry.Entity
	function ENT:IsValid() return tables[self] ~= nil end
	function ENT:GetTable() count("GetTable") return tables[self] end
	function ENT:SetTable(t) tables[self] = t end
	function ENT:GetOwner() return owners[self] end
	function ENT:GetPos() return positions[self] end
	function ENT:SetPos(pos) positions[self] = pos end
	function registry.Player:LagCompensation(on) count(on and "lag start" or "lag end") end
	for _, name in ipairs({ "IsPlayer", "IsWeapon", "IsNPC", "IsNextBot" }) do ENT[name] = function() count(name) end end
	for _, name in ipairs({ "Entity", "Player", "Weapon", "NPC", "Vehicle", "NextBot" }) do
		local meta = registry[name]
		meta.__index = function(self, key)
			local value = meta[key]
			if value == nil then value = ENT[key] end
			if value == nil and tables[self] then value = tables[self][key] end
			return value
		end
		meta.__newindex = function(self, key, value) tables[self][key] = value end
	end
	function newEntity(meta, owner)
		local ent = newproxy()
		debug.setmetatable(ent, registry[meta])
		tables[ent], owners[ent] = {}, owner
		return ent
	end
	function removeEntity(ent)
		hook.Run("EntityRemoved", ent)
		tables[ent] = nil
		flushTimers()
	end
	NULL = newproxy()
	debug.setmetatable(NULL, ENT)
	isentity = function(v) local meta = debug.getmetatable(v) return meta ~= nil and meta.GetTable ~= nil or meta ~= nil and meta.MetaName == "Player" end
	function IsValid(v) return v ~= nil and v.IsValid ~= nil and v:IsValid() end
	function Entity(i) return NULL end
	function Player(i) return NULL end

	function Vector(v) return v end -- plain numbers are enough here
	function isvector(v) return isnumber(v) end
	engine = { TickCount = function() return tick end }
	timer = { Simple = function(_, func) timers[#timers + 1] = func end, Create = function(_, _, _, func) timers.convar = func end, Adjust = function() end }
	file = { Exists = function() return false end }
	function CompileString(source, name) count("CompileString") return assert(loadstring(source, name)) end
	local function fail(message) error(message, 2) end
	ErrorNoHalt, ErrorNoHaltWithStack = fail, fail

	util = { NetworkIDToString = function(id) count("NetworkIDToString") return id == 5 and "Some_Message" or nil end }
	game = { SinglePlayer = function() return false end, IsDedicated = function() return true end, MaxPlayers = function() return 64 end,
		CleanUpMap = function(...) engine_calls.cleanup = { ... } end }
	scripted_ents, ents, player = { Register = function() end }, {}, {}
	function RunConsoleCommand(name, value) engine_calls[name] = value end
	CreateConVar = function() end
	cam = { Start = function(t) engine_calls.view = { fov = t.fov, w = t.w, znear = t.znear, origin = t.origin } end, StartOrthoView = function() end, EndOrthoView = function() count("end ortho") end }
	function LocalPlayer() count("LocalPlayer") return engine_calls.localPlayer end
	function IsColor(v) return debug.getmetatable(v) == registry.Color end

	-- A single message, as a list of values with their size
	local message, position = {}, 0
	net = { Receivers = {}, ReadHeader = function() return engine_calls.header end }
	function net.Rewind() position = 0 end
	function net.Clear() message, position = {}, 0 end
	for _, name in ipairs({ "UInt", "Bool", "String", "Double", "Table", "Entity", "Vector", "Angle", "Matrix", "Color" }) do
		net["Write" .. name] = function(value, bits)
			if name == "UInt" then assert(value >= 0 and value < 2 ^ bits and value % 1 == 0, "does not fit") end
			message[#message + 1] = { name, value, bits }
		end
		net["Read" .. name] = function(bits)
			position = position + 1
			local item = message[position]
			assert(item[1] == name and item[3] == bits, "read differs from write")
			return item[2]
		end
	end

	GAMEMODE = {}
	gmod = { GetGamemode = function() return GAMEMODE end }
	dofile(hookFile or "hook_v2.lua")
	hook = hook or package.loaded.hook
end

local function equal(actual, expected, message)
	if actual ~= expected then error((message or "") .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual), 2) end
end

local tests = {}

function tests.types()
	newGame("server")
	dofile("1_meta.lua")
	equal(isbool(false), true) equal(isbool(nil), false) equal(isstring(nil), false) equal(isstring("a"), true)
	equal(isnumber(0), true) equal(isfunction(print), true) equal(iscoroutine(coroutine.create(print)), true)
	equal(ispanel({}), false, "no panel on the server")

	dofile("3_glua_ext.lua")
	local color = setmetatable({}, FindMetaTable("Color"))
	equal(TypeID(color), TYPE_TABLE) equal(type(color), "table") equal(type(nil), "nil") equal(TypeID(nil), TYPE_NIL)
	equal(type(newEntity("Player")), "Player") equal(TypeID(newEntity("Weapon")), TYPE_ENTITY) equal(TypeID(false), TYPE_BOOL)
	equal(newEntity("NextBot"):IsNextBot(), true) equal(newEntity("Entity"):IsNextBot(), false) equal(newEntity("Player"):IsPlayer(), true)
	equal(engine_calls.IsNextBot, nil, "calls to the engine")
end

function tests.entity_tables()
	newGame("server")
	dofile("1_meta.lua")
	local owner = newEntity("Player")
	local weapon, ent = newEntity("Weapon", owner), newEntity("Entity", owner)
	weapon.field = 1
	engine_calls.GetTable = 0
	for _ = 1, 5 do equal(weapon.field, 1) end
	equal(engine_calls.GetTable, 1, "calls to the engine")
	equal(weapon.Owner, owner) equal(ent.Owner, owner)
	ent.Owner = "mine"
	equal(ent.Owner, "mine", "a field named Owner")
	weapon:SetTable({ field = 2 })
	equal(weapon.field, 2, "after SetTable")
	removeEntity(weapon)
	equal(weapon.field, nil, "after the removal") equal(NULL.field, nil)
	equal(rawget(EntityTable, weapon), nil, "cache")
end

function tests.tables()
	newGame("server")
	dofile("2_random_patches.lua")
	local keys = {}
	for k, v in SortedPairs({ c = 3, a = 1, b = 2 }) do keys[#keys + 1] = k .. v end
	for k in SortedPairs({ c = 3, a = 1, b = 2 }, true) do keys[#keys + 1] = k end
	equal(table.concat(keys), "a1b2c3cba")

	equal(table.Random({}), nil) equal(table.Random({}, true), nil)
	local seen = {}
	for _ = 1, 200 do
		local value, key = table.Random({ x = "vx", y = "vy" })
		equal(value, "v" .. key)
		seen[key] = true
		value, key = table.Random({ "a", "b" }, true)
		equal(value, key == 1 and "a" or "b")
	end
	equal(seen.x and seen.y, true)

	local orders = {}
	for _ = 1, 30000 do
		local order = table.concat(table.Shuffle({ 1, 2, 3 }))
		orders[order] = (orders[order] or 0) + 1
	end
	for order, count in pairs(orders) do assert(math.abs(count - 5000) < 400, "biased shuffle: " .. order .. " " .. count .. " times") end
end

function tests.movement()
	newGame("server")
	dofile("2_random_patches.lua")
	local ply, moved = newEntity("Player"), nil
	local move = { SetOrigin = function(_, pos) moved = pos end }
	ply:SetPos(10)
	equal(ply:GetPos(), 10, "at once")
	equal(hook.Run("FinishMove", ply, move), nil, "other hooks still run") equal(moved, 10, "again after the movement")
	moved = nil
	ply:SetPos(20)
	tick = tick + 1
	hook.Run("FinishMove", ply, move)
	equal(moved, nil, "not in a later movement")

	ply:SetPos(30)
	FindMetaTable("Entity").SetPos(ply, 0) -- what the engine does at the end of the movement
	hook.Run("PlayerPostThink", ply)
	equal(ply:GetPos(), 30, "made by another hook of FinishMove")
	FindMetaTable("Entity").SetPos(ply, 0)
	hook.Run("PlayerPostThink", ply)
	equal(ply:GetPos(), 0, "only once")

	ply:LagCompensation(true) ply:LagCompensation(true)
	equal(engine_calls["lag start"], 1)
	tick = tick + 1 -- an error skipped the end
	ply:LagCompensation(true)
	equal(engine_calls["lag start"], 2)

	newGame("server", nil, true)
	dofile("2_random_patches.lua")
	equal(rawget(FindMetaTable("Player"), "SetPos"), nil, "Lemni SRCDS keeps its own SetPos")
end

function tests.client()
	newGame("client")
	dofile("2_random_patches.lua")
	cam.Start3D(1, 2, 90, 0, 0, 640, 480, 1, 1000)
	equal(engine_calls.view.w, 640)
	cam.Start3D(1, 2)
	equal(engine_calls.view.w or engine_calls.view.fov or engine_calls.view.znear, nil, "values of the previous call")

	equal(LocalPlayer(), nil)
	engine_calls.localPlayer = newEntity("Player")
	LocalPlayer() LocalPlayer()
	equal(LocalPlayer(), engine_calls.localPlayer) equal(engine_calls.LocalPlayer, 2)

	local filters, done = { "mine" }, function() end
	game.CleanUpMap(true, filters, done)
	equal(#filters, 1, "table of the caller") equal(engine_calls.cleanup[2][1], "mine") equal(#engine_calls.cleanup[2], 4) equal(engine_calls.cleanup[3], done)
	cam.EndOrthoView()
	equal(engine_calls["end ortho"], nil)

	dofile("derma_convar_fix.lua")
	Derma_SetCvar_Safe("slider", 1) Derma_SetCvar_Safe("slider", 2)
	equal(engine_calls.slider, nil)
	RunConsoleCommand = function() error("blocked") end
	equal(pcall(timers.convar), false) equal(pcall(timers.convar), true, "not sent again after an error")
end

function tests.net()
	newGame("server")
	dofile("4_net.lua")
	for _, id in ipairs({ "76561198000000001", "76561197960265728", "90071996842377216", "76561000000000007" }) do
		net.Clear() net.WriteSteamID64(id) equal(net.ReadSteamID64(), id)
	end
	for _, bad in ipairs({ "", "0", "BOT", "7656119800000000x" }) do equal(pcall(net.WriteSteamID64, bad), false) end

	net.WriteVars, net.ReadVars = { [77] = function(id, v) net.WriteUInt(id, 8) net.WriteString(v) end }, { [77] = function() return net.ReadString() end }
	TypeID = nil
	net.Clear() net.WriteUInt(77, 8) net.WriteString("custom")
	equal(net.ReadType(), "custom", "type added by an addon")

	local received
	engine_calls.header = 5
	net.Incoming(116, "ply")
	net.Receivers.some_message = function(length, ply) received = length .. ply end
	net.Incoming(116, "ply")
	equal(received, "100ply", "receiver added later") equal(engine_calls.NetworkIDToString, 1)
	engine_calls.header = 6
	net.Incoming(116, "ply")
end

function tests.split_string()
	newGame("server")
	dofile("3_glua_ext.lua")
	local function split(separator, str) return table.concat(string.SplitString(separator, str), "|") end
	equal(split(",", "a,b,,c"), "a|b||c") equal(split(",", ",a,"), "|a") equal(split(",", "abc"), "abc") equal(split(",", ""), "")
	equal(split(", ", "a, b, , c"), "a|b||c", "separator of 2 characters") equal(split(", ", ", a, "), "|a") equal(split(", ", "a,b"), "a,b")
	equal(split("%d", "1%d2"), "1|2", "not a pattern") equal(split("", "abc"), "abc", "no separator")
end

function tests.blast_damage()
	newGame("server")
	local vector = {}
	vector.__index = vector
	local function at(x) return setmetatable({ x = x }, vector) end
	function vector:DistToSqr(other) return (self.x - other.x) ^ 2 end
	function vector:Distance(other) return math.abs(self.x - other.x) end
	vector_up, DMG_BLAST = at(0), 64

	-- As in the game, there is only one CTakeDamageInfo
	local info = {}
	for _, name in ipairs({ "Attacker", "Inflictor", "Damage", "DamageType", "DamageForce", "DamagePosition" }) do
		info["Set" .. name] = function(self, value) self[name] = value end
	end
	function DamageInfo() return info end
	function util.TraceLine(data) data.output.Hit = false data.filter[2].trace = data.start.x .. data.filter[1] end

	local log, players = {}, {}
	local function add(name, x, onDamage)
		players[#players + 1] = {
			GetPos = function() return at(x) end, NearestPoint = function() return at(x) end,
			TakeDamageInfo = function(self, dmg)
				log[#log + 1] = table.concat({ name, dmg.Damage, dmg.Inflictor, dmg.Attacker, dmg.DamagePosition.x, self.trace }, " ")
				if onDamage then onDamage(dmg) end
			end
		}
	end
	player.Iterator = function() return ipairs(players), players end

	dofile("3_glua_ext.lua")
	add("a", 10, function(dmg)
		dmg:SetAttacker("changed by a hook")
		util.BlastDamageSqr("barrel", "world", at(500), 100, 50)
	end)
	add("b", 20)
	add("near the barrel", 450)
	util.BlastDamageSqr("rocket", "shooter", at(0), 100, 100)
	equal(table.concat(log, ", "), "a 90 rocket shooter 0 0rocket, near the barrel 25 barrel world 500 500barrel, b 80 rocket shooter 0 0rocket")
end

for _, hookFile in ipairs({ "hook.lua", "hook_v2.lua" }) do
	tests[hookFile] = function()
		newGame("server", hookFile)
		local calls = {}
		local function log(name, result) return function(...) calls[#calls + 1] = name .. select("#", ...) return result end end
		local function run(...) calls = {} local result = hook.Run(...) table.sort(calls) return table.concat(calls, " "), result end

		hook.Add("E", "a", log("a")) hook.Add("E", "b", log("b"))
		equal(run("E", nil, nil), "a2 b2", "trailing nil")
		hook.Add("E", "a", log("A"))
		equal(run("E"), "A0 b0", "replaced")
		GAMEMODE.E = function() return "gamemode" end
		equal(select(2, run("E")), "gamemode")
		hook.Add("E", "c", log("c", "stop"))
		equal(select(2, run("E")), "stop")
		hook.Remove("E", "c")

		local real = log("real")
		hook.Add("E", "a", real)
		equal(hook.GetTable().E.a, real) equal(hook.GetTable(), hook.GetTable(), "GetTable must not copy") equal(hook.GetHook("E", "a"), real)
		hook.Remove("E", "a") hook.Remove("E", "b") hook.Remove("E", "unknown") hook.Remove("unknown", "a")
		equal(hook.HasHook("E"), false) equal(hook.Exists("E", "a"), false) equal(hook.GetTable().E.a, nil)

		-- Each hook runs once, even if they remove themselves or each other
		for i = 1, 6 do
			hook.Add("Once", "h" .. i, function()
				calls[#calls + 1] = "h" .. i
				hook.Remove("Once", "h" .. i)
				if i == 3 then hook.Remove("Once", "h1") hook.Remove("Once", "h6") end
			end)
		end
		run("Once")
		local seen = {}
		for _, name in ipairs(calls) do assert(not seen[name], name .. " ran twice") seen[name] = true end
		for i = 2, 5 do assert(seen["h" .. i], "h" .. i .. " was skipped") end
		equal(run("Once"), "")

		-- Entities receive themselves first, and their hooks leave with them
		local ent, received = newEntity("Entity"), nil
		hook.Add("Ent", ent, function(self, x) received = self == ent and x end)
		hook.Run("Ent", 3)
		equal(received, 3)
		removeEntity(ent)
		received = nil
		hook.Run("Ent", 4)
		equal(received, nil) equal(hook.HasHook("Ent"), false)
	end

	-- Same results with a long list that is called often, for which a function is made: always by
	-- hook.lua, only with LuaJIT 2.1.0-beta3 by hook_v2.lua
	for version, name in pairs({ [20004] = "2.0.4", [20100] = "2.1.0-beta3" }) do tests[hookFile .. " many hooks, LuaJIT " .. name] = function()
		newGame("server", hookFile, nil, version)
		local calls, compiled = {}, engine_calls.CompileString or 0
		local function log(name, result) return function(...) calls[#calls + 1] = name .. select("#", ...) return result end end
		local function run(...) calls = {} local result = hook.Run(...) table.sort(calls) return table.concat(calls, " "), result end
		local function runOften(...) for _ = 1, 300 do hook.Run(...) end return run(...) end

		for i = 1, 9 do hook.Add("E", "h" .. i, log("h" .. i .. ":")) end
		equal(runOften("E", nil, nil), "h1:2 h2:2 h3:2 h4:2 h5:2 h6:2 h7:2 h8:2 h9:2", "trailing nil")
		local expected = (hookFile == "hook.lua" or version == 20100) and 1 or 0
		equal((engine_calls.CompileString or 0) - compiled, expected, "functions made")

		-- Changes made after that
		hook.Add("E", "h1", log("H1:")) hook.Remove("E", "h2") hook.Add("E", "h10", log("h10:"))
		equal(run("E"), "H1:0 h10:0 h3:0 h4:0 h5:0 h6:0 h7:0 h8:0 h9:0")
		hook.Add("E", "h11", log("h11:"))
		equal(run("E"), "H1:0 h10:0 h11:0 h3:0 h4:0 h5:0 h6:0 h7:0 h8:0 h9:0", "one more hook")
		equal(runOften("E", 1), "H1:1 h10:1 h11:1 h3:1 h4:1 h5:1 h6:1 h7:1 h8:1 h9:1")

		GAMEMODE.E = function(self, a, b) return self == GAMEMODE and a + b end
		equal(select(2, run("E", 1, 2)), 3, "gamemode")
		equal(hook.Call("E", nil, 1, 2), nil, "without a gamemode")
		hook.Add("E", "h5", function() return "x", nil, 3, nil, nil, 6 end)
		local a, b, c, d, e, f = hook.Run("E", 1, 2)
		equal(a, "x") equal(b, nil) equal(c, 3) equal(d, nil) equal(e, nil) equal(f, 6)
		hook.Remove("E", "h5")

		-- A call in progress: a removed hook no longer runs, the others run once
		hook.Add("E", "h6", function()
			for i = 1, 11 do if i ~= 6 then hook.Remove("E", "h" .. i) end end
			for i = 20, 30 do hook.Add("E", "h" .. i, log("h" .. i .. ":")) end
			calls = {}
		end)
		run("E", 1, 2)
		for _, name in ipairs(calls) do assert(name:match("^h[23]%d:2$"), name .. " was removed") end
		local seen = {}
		for _, name in ipairs(calls) do assert(not seen[name], name .. " ran twice") seen[name] = true end
		hook.Remove("E", "h6")
		equal(select(2, runOften("E", 1, 2)), 3) equal(#calls, 11)
	end end
end

function tests.hook_v2_priorities()
	newGame("server", "hook_v2.lua")
	local order, results = "", nil
	hook.Add("P", "low", function() order = order .. "3" end, HOOK_LOW)
	hook.Add("P", "return", function() order = order .. "1" return "value" end, PRE_HOOK_RETURN)
	hook.Add("P", "post", function(returned) results = returned end, POST_HOOK)
	equal(hook.Run("P"), "value") equal(order, "1") equal(results[1], "return") equal(results[2], "value")
	-- What a profiler does: replace each function, with the priority it finds
	for priority, hooks in pairs(hook.GetULibTable().P) do
		for name, func in pairs(hooks) do hook.Add("P", name, function(...) return func(...) end, priority) end
	end
	results = nil
	equal(hook.Run("P"), "value") equal(results[2], "value")
end

function tests.hook_v2_many_priorities()
	newGame("server", "hook_v2.lua", nil, 20100)
	local order, results = {}, nil
	local function add(name, priority, result) hook.Add("P", name, function() order[#order + 1] = name return result end, priority) end
	local function run() for _ = 1, 300 do order = {} hook.Run("P") end return table.concat(order, " ") end
	add("last", HOOK_MONITOR_LOW, "ignored") add("low", HOOK_LOW) add("normal", NORMAL_HOOK) add("high", HOOK_HIGH) add("first", PRE_HOOK, "ignored")
	equal(run(), "first high normal low last")

	-- The functions already made serve with post hooks, other priorities and returned values
	hook.Add("P", "post", function(returned) results = returned end, POST_HOOK)
	add("low", HOOK_HIGH)
	equal(run(), "first high low normal last") equal(results[1], nil) equal(results[2], nil)
	GAMEMODE.P = function() return "gamemode" end
	run() equal(results[1], GAMEMODE) equal(results[2], "gamemode")
	add("normal", NORMAL_HOOK, "value")
	equal(run(), "first high low normal") equal(results[1], "normal") equal(results[2], "value")
	hook.Add("P", "change", function() return "changed" end, POST_HOOK_RETURN)
	equal(hook.Run("P"), "changed") equal(results[1], "change")

	-- The same number of hooks again: nothing more to make
	local made = engine_calls.CompileString
	for _ = 1, 3 do hook.Remove("P", "high") run() add("high", HOOK_HIGH) run() end
	equal(engine_calls.CompileString, made + 1, "functions made")
end

local names, failed = {}, 0
for name in pairs(tests) do names[#names + 1] = name end
table.sort(names)
for _, name in ipairs(names) do
	local ok, err = xpcall(tests[name], debug.traceback)
	if not ok then failed = failed + 1 end
	io.write(ok and "ok      " or "FAILED  ", name, ok and "" or "\n" .. tostring(err), "\n")
end
os.exit(failed == 0 and 0 or 1)
