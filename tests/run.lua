-- Checks the scripts against a small imitation of Garry's Mod.
-- From the root of the repository: luajit tests/run.lua

local original = {}
for k, v in pairs(_G) do original[k] = v end
local replaced = { math = { "Clamp" }, table = { "Random", "Shuffle", "Remove", "Copy", "Merge" }, string = { "SplitString", "Trim", "Replace" } }

local tick, engine_calls, timers

local function flushTimers()
	local queue = timers
	timers = {}
	for _, func in ipairs(queue) do func() end
end

-- A new game: nothing is left of the previous one
local function newGame(realm, hookFile, isLemni)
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
	function ENT:GetParent() return NULL end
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
	scripted_ents, ents, player, weapons, draw, surface = { Register = function() end }, {}, {}, {}, {}, {}
	TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER, TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP, TEXT_ALIGN_BOTTOM = 0, 1, 2, 3, 4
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
	function net.Message()
		local items = {}
		for i, item in ipairs(message) do items[i] = item[1] .. " " .. tostring(item[2]) end
		return table.concat(items, ", ")
	end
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
	local names, game = { "type", "TypeID", "isstring", "isnumber", "isfunction", "isbool", "istable", "isvector", "ispanel", "isentity" }, {}
	for _, name in ipairs(names) do game[name] = _G[name] end
	for _, script in ipairs({ "1_meta.lua", "2_random_patches.lua", "3_glua_ext.lua", "4_net.lua" }) do dofile(script) end
	-- The game has its own in Lua, which are faster than another layer
	for _, name in ipairs(names) do equal(_G[name], game[name], name .. " of the game") end
	for _, value in ipairs({ 0, true, print, coroutine.create(print) }) do equal(debug.getmetatable(value), nil, "metatable of a " .. type(value)) end

	equal(iscoroutine(coroutine.create(print)), true) equal(iscoroutine(print), false) equal(iscoroutine(nil), false)
	equal(newEntity("NextBot"):IsNextBot(), true) equal(newEntity("Entity"):IsNextBot(), false) equal(newEntity("Player"):IsPlayer(), true)
	equal(engine_calls.IsNextBot, nil, "calls to the engine")
end

function tests.entity_tables()
	newGame("server")
	dofile("1_meta.lua")
	local owner = newEntity("Player")
	local weapon, ent = newEntity("Weapon", owner), newEntity("Entity", owner)
	engine_calls.GetTable = 0
	weapon.field = 1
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

	-- The engine only deletes an entity at the end of the tick: an addon can still read it after the timers
	local dying = newEntity("Weapon")
	dying.field = 3
	hook.Run("EntityRemoved", dying) flushTimers()
	equal(dying.field, 3, "removed but still valid")
	equal(rawget(EntityTable, dying), nil, "a removed entity comes back in the cache")
	equal(FindMetaTable("Entity").GetTable(nil), nil, "no entity, as in the game")

	newGame("client")
	dofile("1_meta.lua")
	ent = newEntity("Entity")
	ent.field = 4
	hook.Run("EntityRemoved", ent, true) flushTimers()
	equal(ent.field, 4) equal(rawget(EntityTable, ent) ~= nil, true, "cache after a full update")
end

-- Reads and writes of ent.field, with what the game does for each class
function tests.entity_fields()
	local names = { "Entity", "Player", "Weapon", "Vehicle", "NPC", "NextBot" }
	local metas, GetTable, calls, moving
	local function newFields(realm, isLemni, noNextBot)
		newGame(realm, nil, isLemni)
		if noNextBot then debug.getregistry().NextBot = nil end
		metas, calls, moving = {}, { read = 0, write = 0 }, {}
		local ENT = FindMetaTable("Entity")
		GetTable = ENT.GetTable
		for _, name in ipairs(names) do
			local meta = FindMetaTable(name)
			if meta then
				metas[name] = meta
				-- Entity, Player and Weapon are read in Lua by the game, the others by the engine
				local inEngine = name == "Vehicle" or name == "NPC" or name == "NextBot"
				function meta:__index(key)
					if inEngine then calls.read = calls.read + 1 end
					local value = meta[key]
					if value == nil then value = ENT[key] end
					if value == nil and GetTable(self) then value = GetTable(self)[key] end
					if value == nil and key == "Owner" and (name == "Entity" or name == "Weapon") then return ENT.GetOwner(self) end
					if value == nil and key == "Entity" and inEngine then return self end
					return value
				end
				function meta:__newindex(key, value)
					calls.write = calls.write + 1
					local tab = GetTable(self)
					if not tab then return end
					tab[key] = value
					if key == "CalcAbsolutePosition" then moving[self] = isfunction(value) and value or nil end
				end
			end
		end
	end

	-- Everything that can be seen from the outside, for an entity of each class
	local function behaviour(realm, load)
		newFields(realm)
		load()
		local log, move = {}, function() end
		for _, name in ipairs(names) do
			local owner = newEntity("Player")
			local ent, known = newEntity(name, owner), nil
			known = { [ent] = "itself", [owner] = "its owner", [metas.Entity.GetPos] = "GetPos", [move] = "move" }
			local function see(step, target)
				target = target or ent
				local line = { realm, name, step }
				for _, key in ipairs({ "field", "off", "Owner", "owner", "Entity", "entity", "GetPos", "MetaName", "CalcAbsolutePosition", "RenderOverride", 1 }) do
					local value = target[key]
					line[#line + 1] = tostring(key) .. "=" .. (known[value] or tostring(value))
				end
				line[#line + 1] = "engine moves it with " .. (known[moving[target]] or "nothing")
				log[#log + 1] = table.concat(line, " ")
			end
			see("new")
			ent.field, ent.off, ent[1], ent.CalcAbsolutePosition, ent.RenderOverride = "text", false, 12, move, move
			see("written")
			ent.Owner, ent.owner, ent.Entity = "mine", "small", "other"
			see("special names")
			ent.Owner, ent.owner, ent.Entity, ent.field, ent.CalcAbsolutePosition = nil, nil, nil, nil, nil
			see("erased")
			ent:SetTable({ field = "second" })
			see("after SetTable")
			ent.off = "in the second"
			see("written after SetTable")
			equal(GetTable(ent).off, "in the second", name .. ", table of the engine")
			removeEntity(ent)
			ent.field, ent.CalcAbsolutePosition = "too late", move
			see("removed")
		end
		NULL.field = 1
		log[#log + 1] = "NULL " .. tostring(NULL.field)
		return log
	end
	for _, realm in ipairs({ "server", "client" }) do
		local game = behaviour(realm, function() end)
		equal(#game, 43)
		for title, load in pairs({ once = function() dofile("1_meta.lua") end, twice = function() dofile("1_meta.lua") dofile("1_meta.lua") end }) do
			for i, line in ipairs(behaviour(realm, load)) do equal(line, game[i], "loaded " .. title) end
		end
	end

	-- The engine is asked once for the table, then no more
	for _, realm in ipairs({ "server", "client" }) do
		newFields(realm)
		dofile("1_meta.lua")
		for _, name in ipairs(names) do
			local ent = newEntity(name)
			engine_calls.GetTable, calls.read, calls.write = 0, 0, 0
			for i = 1, 5 do
				ent.count = i
				equal(ent.count, i) equal(ent.missing, nil)
			end
			equal(calls.read, 0, name .. ", reads by the engine")
			equal(calls.write, realm == "server" and 0 or 5, name .. ", writes by the engine")
			if realm == "server" then equal(engine_calls.GetTable, 1, name .. ", calls of GetTable") end
		end
	end

	-- The functions of the class come first, then the ones of Entity, then the fields
	newFields("server")
	dofile("1_meta.lua")
	for _, name in ipairs(names) do
		local ent = newEntity(name)
		ent.late = "field"
		equal(ent.late, "field", name)
		metas.Entity.late = "Entity"
		equal(ent.late, "Entity", name .. ", a function that an addon adds to Entity")
		metas[name].late = "class"
		equal(ent.late, "class", name .. ", a function of the class")
		metas[name].late, metas.Entity.late = nil, nil
		-- A second search in Entity, through a metatable, made all the functions of a weapon slower to find
		if name ~= "Entity" then equal(metas[name].GetPos, nil, name .. ", only the functions of the class, as in the game") end
	end

	-- Loaded again: what the first one knew about the entities must not come back
	newFields("server")
	dofile("1_meta.lua")
	local vehicle, npc = newEntity("Vehicle"), newEntity("NPC")
	vehicle.Owner, npc.field = "old", "old"
	dofile("1_meta.lua")
	vehicle:SetTable({})
	equal(vehicle.Owner, nil, "Owner of the previous table")
	removeEntity(npc)
	calls.write = 0
	npc.field = "too late"
	equal(calls.write, 1, "removed entity, left to the engine")

	newFields("client", false, true)
	dofile("1_meta.lua") -- a realm without NextBot
	equal(newEntity("NPC").field, nil)

	newFields("server", true)
	local before = {}
	for name, meta in pairs(metas) do before[name] = { meta.__index, meta.__newindex } end
	dofile("1_meta.lua")
	for name, meta in pairs(metas) do
		equal(meta.__index, before[name][1], name .. " with Lemni SRCDS") equal(meta.__newindex, before[name][2], name .. " with Lemni SRCDS")
	end
end

function tests.entity_class()
	local class, calls
	-- Returns true if the function of the game is still there
	local function newClasses(realm, isLemni)
		newGame(realm, nil, isLemni)
		class, calls = {}, 0
		local ENT = FindMetaTable("Entity")
		function ENT:GetClass() calls = calls + 1 return class[self] or error("Tried to use a NULL entity!") end
		function ENT:Spawn() if class[self] == "dynamic_prop" then class[self] = "prop_dynamic" end return "spawned" end
		local GetClass = ENT.GetClass
		dofile("1_meta.lua")
		return ENT.GetClass == GetClass
	end

	equal(newClasses("server"), false)
	local ents = { prop_physics = newEntity("Entity"), weapon_crowbar = newEntity("Weapon"), player = newEntity("Player") }
	for name, ent in pairs(ents) do class[ent] = name end
	for _ = 1, 5 do for name, ent in pairs(ents) do equal(ent:GetClass(), name) end end
	equal(calls, 3, "calls to the engine")

	-- An addon that comes after: with hook.lua its hooks are called first
	local prop, later = newEntity("Entity")
	hook.Add("OnEntityCreated", "test", function(ent)
		ent:GetClass()
		timer.Simple(0, function() later = ent:GetClass() end)
	end)
	class[prop] = "dynamic_prop"
	hook.Run("OnEntityCreated", prop)
	equal(prop:GetClass(), "dynamic_prop", "as soon as it is created")
	class[prop] = "prop_dynamic" -- spawned by the engine
	equal(prop:GetClass(), "prop_dynamic", "after the spawn")
	flushTimers()
	equal(later, "prop_dynamic", "in the timer of an addon")
	calls = 0
	for _ = 1, 3 do prop:GetClass() end
	equal(calls <= 1, true, "calls to the engine once it is created")

	local late = newEntity("Entity")
	class[late] = "dynamic_prop"
	equal(late:GetClass(), "dynamic_prop") equal(late:Spawn(), "spawned")
	equal(late:GetClass(), "prop_dynamic", "spawned long after its creation")
	flushTimers()

	prop:GetClass()
	hook.Run("AcceptInput", prop, "Kill") calls = 0 prop:GetClass() equal(calls, 0, "another input")
	hook.Run("AcceptInput", prop, "AddOutput")
	equal(prop:GetClass(), "prop_dynamic", "before the input")
	class[prop] = "renamed"
	equal(prop:GetClass(), "renamed", "after the input")
	flushTimers()
	equal(prop:GetClass(), "renamed", "after the input")

	-- A scripted weapon that was renamed takes its own class back when it is picked up, and nothing tells it
	local weapon = newEntity("Weapon")
	hook.Run("AcceptInput", weapon, "AddOutput")
	class[weapon] = "renamed"
	flushTimers()
	equal(weapon:GetClass(), "renamed")
	class[weapon] = "weapon_medkit"
	equal(weapon:GetClass(), "weapon_medkit", "renamed, then picked up")
	weapon:Spawn() flushTimers()
	equal(weapon:GetClass(), "weapon_medkit")
	class[weapon] = "renamed"
	equal(weapon:GetClass(), "renamed", "renamed, then spawned again")

	local atRemoval
	hook.Add("EntityRemoved", "test", function(ent) atRemoval = ent:GetClass() end)
	removeEntity(prop)
	class[prop] = nil
	local GetClass = FindMetaTable("Entity").GetClass
	equal(atRemoval, "renamed", "in EntityRemoved") equal(pcall(GetClass, prop), false, "removed entity")
	equal(pcall(GetClass, NULL), false) equal(pcall(GetClass, nil), false)

	dofile("1_meta.lua") -- loaded again
	calls = 0
	for _ = 1, 2 do equal(ents.player:GetClass(), "player") end
	equal(calls, 1, "calls to the engine")

	equal(newClasses("client"), true, "client") equal(newClasses("server", true), true, "Lemni SRCDS keeps its own GetClass")
end

function tests.entity_animations()
	-- Each model has a list of { name, activity }, the first one has the number 0
	local lists = {
		man = { { "ref" }, { "idle_all", "ACT_IDLE" }, { "Walk_All", "ACT_WALK" }, { "sit", "ACT_SIT" }, { "sit" }, { "idle_angry", "ACT_IDLE" } },
		woman = { { "ref" }, { "sit", "ACT_SIT" }, { "idle_all", "ACT_IDLE" }, { "walk_all", "ACT_WALK" } },
		error = { { "idle_all" } },
	}
	-- model: what GetModel tells. real: what the engine uses, nothing for an entity without animations.
	local model, real, pose, searches, picks, game
	local function newAnimations(realm, isLemni)
		newGame(realm, nil, isLemni)
		model, real, pose, searches, picks = {}, {}, 0, 0, 0
		local ENT = FindMetaTable("Entity")
		local function check(ent) if ent == NULL then error("Tried to use a NULL entity!", 3) end end
		function ENT:GetModel() check(self) return model[self] end
		function ENT:SetModel(name) model[self], real[self] = name, name end
		function ENT:GetSequenceName(id) check(self) assert(id >= 0, "bad number") local list = lists[real[self]] return list and list[id + 1] and list[id + 1][1] or "Unknown" end
		function ENT:SequenceDuration(id) check(self) return id + pose end
		function ENT:LookupSequence(name)
			check(self)
			if original.type(name) ~= "string" and original.type(name) ~= "number" then error("bad argument #1 to 'LookupSequence'", 2) end
			if real[self] == nil then return end
			searches = searches + 1
			local list, found = lists[real[self]], {}
			if not list then return 0, 0 end -- not loaded
			name = tostring(name):lower()
			for i, animation in ipairs(list) do if animation[1]:lower() == name then return i - 1, i - 1 + pose end end
			for i, animation in ipairs(list) do if animation[2] and animation[2]:lower() == name then found[#found + 1] = i - 1 end end
			if #found == 0 then return -1, 0 end
			picks = picks + 1
			local id = found[picks % #found + 1]
			return id, id + pose
		end
		game = ENT.LookupSequence
	end

	local names = { "ref", "idle_all", "IDLE_ALL", "walk_all", "sit", "idle_angry", "missing", "ACT_IDLE", "ACT_WALK", "act_sit", 12 }
	local function behaviour(realm, load)
		newAnimations(realm)
		load()
		local log = {}
		local function see(ent)
			for _ = 1, 3 do
				for _, name in ipairs(names) do
					pose = pose + 0.25 -- the duration depends on the pose
					local id, duration = ent:LookupSequence(name)
					log[#log + 1] = name .. " " .. tostring(id) .. " " .. tostring(duration)
				end
			end
		end
		for _, class in ipairs({ "Entity", "Player", "Weapon", "NPC", "NextBot" }) do
			local ent = newEntity(class)
			see(ent) -- no model, no animation
			for _, name in ipairs({ "man", "woman", "not loaded", "man" }) do
				ent:SetModel(name)
				see(ent)
			end
			real[ent] = "woman" see(ent) -- the engine does not use what GetModel tells
			real[ent] = "error" see(ent)
			real[ent] = "man" see(ent)
			model[ent] = nil see(ent)
			model[ent], real[ent] = "man", nil see(ent) -- a model, but no animation
		end
		return log
	end
	for _, realm in ipairs({ "server", "client" }) do
		local expected = behaviour(realm, function() end)
		equal(#expected, 5 * 10 * 3 * #names)
		for title, load in pairs({ once = function() dofile("1_meta.lua") end, twice = function() dofile("1_meta.lua") dofile("1_meta.lua") end }) do
			for i, line in ipairs(behaviour(realm, load)) do equal(line, expected[i], realm .. ", loaded " .. title .. ", line " .. i) end
		end
	end

	-- One search for each name of a model
	newAnimations("server")
	dofile("1_meta.lua")
	local first, second = newEntity("Player"), newEntity("Entity")
	first:SetModel("man") second:SetModel("man")
	local function count(ent, name, expected)
		searches = 0
		for _ = 1, 5 do ent:LookupSequence(name) end
		equal(searches, expected, "searches of " .. name)
	end
	count(first, "sit", 1) count(second, "sit", 0) count(second, "walk_all", 1) count(first, "ref", 1)
	count(first, "missing", 5) count(first, "ACT_WALK", 5)
	second:SetModel("woman")
	count(second, "sit", 1) count(first, "sit", 0)

	-- A model that comes later, first replaced by the error one
	local late = newEntity("Entity")
	late:SetModel("late")
	real[late] = "error"
	equal(late:LookupSequence("sit"), -1) equal(late:LookupSequence("idle_all"), 0)
	real[late] = "woman"
	count(late, "idle_all", 1)
	equal(late:LookupSequence("sit"), 1, "after the load") equal(late:LookupSequence("idle_all"), 2, "after the load")

	equal(pcall(first.LookupSequence, NULL, "sit"), false) equal(pcall(first.LookupSequence, first, nil), false)

	newAnimations("server", true)
	dofile("1_meta.lua")
	equal(FindMetaTable("Entity").LookupSequence, game, "Lemni SRCDS keeps its own LookupSequence")
end

function tests.mouth()
	newGame("client")
	local speaking, moved = {}, ""
	FindMetaTable("Player").IsSpeaking = function(ply) return speaking[ply] or false end
	local base = {}
	function base:MouthMoveAnimation(ply)
		equal(self, GAMEMODE)
		moved = moved .. (speaking[ply] and "open " or "closed ")
	end
	gamemode = { Get = function(name) return name == "base" and base or nil end }
	local function frames(ply)
		moved = ""
		for _ = 1, 3 do GAMEMODE:MouthMoveAnimation(ply) end
		return moved
	end

	dofile("2_random_patches.lua")
	GAMEMODE.MouthMoveAnimation = base.MouthMoveAnimation
	hook.Run("PostGamemodeLoaded")
	local ply = newEntity("Player")
	equal(frames(ply), "closed ", "silent")
	speaking[ply] = true
	equal(frames(ply), "open open open ", "speaking")
	speaking[ply] = nil
	equal(frames(ply), "closed ", "silent again") equal(frames(newEntity("Player")), "closed ", "another player")

	local own = function() end
	GAMEMODE.MouthMoveAnimation = own
	hook.Run("PostGamemodeLoaded")
	equal(GAMEMODE.MouthMoveAnimation, own, "animation of the gamemode")
	GAMEMODE.MouthMoveAnimation = nil
	hook.Run("PostGamemodeLoaded")
end

-- A client with the text functions of the game. Returns a function that calls another one and tells what is then on the
-- screen, each text with its font, position and color, and how many calls to the engine it took.
local function newScreen()
	newGame("client")
	local font, position, color, screen, calls
	local fonts, resolution = {}, 1
	function setResolution(scale) resolution = scale hook.Run("OnScreenSizeChanged") end
	function surface.CreateFont(name, data) fonts[name] = data.size return name end
	local function engine(name, func) surface[name] = function(...) calls = calls + 1 return func(...) end end
	engine("SetFont", function(name) font = name end)
	engine("GetTextSize", function(text)
		local size = (fonts[font] or #font) * resolution
		return #text * size + 0.5, select(2, text:gsub("\n", "\n")) * size + size * 3
	end)
	-- The same pixel, but LuaJIT does not always keep the sign of -0
	local function pixel(n) return n == 0 and 0 or n end
	engine("SetTextPos", function(x, y) position = pixel(x) .. " " .. pixel(y) end)
	engine("SetTextColor", function(...) color = table.concat({ ... }, " ") end)
	engine("DrawText", function(text) screen[#screen + 1] = table.concat({ text, font, position, color }, ", ") end)

	-- The ones of the game
	function draw.SimpleText(text, font, x, y, colour, xalign, yalign)
		text, font, x, y, xalign, yalign = tostring(text), font or "DermaDefault", x or 0, y or 0, xalign or 0, yalign or 3
		surface.SetFont(font)
		local w, h = surface.GetTextSize(text)
		if xalign == 1 then x = x - w / 2 elseif xalign == 2 then x = x - w end
		if yalign == 1 then y = y - h / 2 elseif yalign == 4 then y = y - h end
		surface.SetTextPos(math.ceil(x), math.ceil(y))
		if colour ~= nil then surface.SetTextColor(colour.r, colour.g, colour.b, colour.a) else surface.SetTextColor(255, 255, 255, 255) end
		surface.DrawText(text)
		return w, h
	end
	function draw.SimpleTextOutlined(text, font, x, y, colour, xalign, yalign, outlinewidth, outlinecolour)
		local steps = (outlinewidth * 2) / 3
		if steps < 1 then steps = 1 end
		for _x = -outlinewidth, outlinewidth, steps do
			for _y = -outlinewidth, outlinewidth, steps do draw.SimpleText(text, font, x + _x, y + _y, outlinecolour, xalign, yalign) end
		end
		return draw.SimpleText(text, font, x, y, colour, xalign, yalign)
	end

	return function(func, ...)
		screen, calls = {}, 0
		local w, h = func(...)
		return table.concat(screen, "\n") .. "\nsize " .. w .. " " .. h .. ", then " .. font .. " " .. color, calls
	end
end

function tests.simple_text()
	local show = newScreen()
	local game = draw.SimpleText
	dofile("2_random_patches.lua")
	assert(draw.SimpleText ~= game)

	local function same(message, ...) equal((show(draw.SimpleText, ...)), (show(game, ...)), message) end
	local function calls(expected, message, ...) equal(select(2, show(draw.SimpleText, ...)), expected, message) end
	local white, clear = { r = 255, g = 255, b = 255, a = 255 }, { r = 1, g = 2, b = 3 }
	local count = 0
	for _ = 1, 2 do -- measured, then remembered
		for _, text in ipairs({ "Money: 1500", "", "two\nlines", 12.5, true }) do
			for _, name in ipairs({ "Trebuchet24", "Default", false }) do
				for xalign = -1, 5 do
					for yalign = -1, 5 do
						for _, color in ipairs({ white, clear, false }) do
							same("same as the game", text, name or nil, 20.3, -7, color or nil, xalign >= 0 and xalign or nil, yalign >= 0 and yalign or nil)
							count = count + 1
						end
					end
				end
			end
		end
	end
	equal(count, 4410)
	same("nothing but a text", "a") same("no text")

	equal(select(2, show(game, "new", "Font")), 5)
	calls(5, "first time", "new", "Font") calls(4, "second time", "new", "Font") calls(5, "another font", "new", "Font2")

	-- The same name becomes another font
	same("before", "new", "Font", 0, 0, white, 1, 1)
	equal(surface.CreateFont("Font", { size = 50 }), "Font")
	same("font made again", "new", "Font", 0, 0, white, 1, 1)
	calls(4, "remembered again", "new", "Font")
	setResolution(2)
	same("another resolution", "new", "Font", 0, 0, white, 1, 1)
	calls(4, "remembered again", "new", "Font")

	-- A text that always changes does not fill the memory
	collectgarbage() collectgarbage()
	local before = collectgarbage("count")
	for i = 1, 50000 do draw.SimpleText("timer " .. i, i % 2 == 0 and "Font" or "Font2") end
	calls(5, "forgotten", "new", "Font") calls(4, "second time", "new", "Font")
	same("after many texts", "new", "Font", 0, 0, white, 1, 1) -- and the screen is empty again
	collectgarbage() collectgarbage()
	assert(collectgarbage("count") - before < 1000, "too many texts are kept")
end

function tests.outlined_text()
	local show = newScreen()
	local game = draw.SimpleTextOutlined
	dofile("2_random_patches.lua")
	assert(draw.SimpleTextOutlined ~= game)

	local white, red, clear = { r = 255, g = 255, b = 255, a = 255 }, { r = 200, g = 0, b = 0, a = 90 }, { r = 1, g = 2, b = 3 }
	local count = 0
	for _, text in ipairs({ "Money: 1500", "", 12.5 }) do
		for _, name in ipairs({ "Trebuchet24", false }) do
			for xalign = -1, 4 do
				for yalign = -1, 4 do
					for _, width in ipairs({ 0, 1, 1.25, 2, 4 }) do
						for _, colors in ipairs({ { white, red }, { red }, { [2] = clear } }) do
							local args = { text, name or nil, 20.3, -7, colors[1], xalign >= 0 and xalign or nil, yalign >= 0 and yalign or nil, width, colors[2] }
							equal((show(draw.SimpleTextOutlined, unpack(args, 1, 9))), (show(game, unpack(args, 1, 9))))
							count = count + 1
						end
					end
				end
			end
		end
	end
	equal(count, 3240)
	surface.CreateFont("b", { size = 1 })
	equal(select(2, show(draw.SimpleTextOutlined, "a", "b", 1, 2, white, 1, 1, 1, red)), 24, "calls to the engine")
	equal(select(2, show(draw.SimpleTextOutlined, "a", "b", 1, 2, white, 1, 1, 1, red)), 23, "calls to the engine, second time")
	equal(select(2, show(draw.SimpleText, "a", "b")), 4, "the size is shared with draw.SimpleText")

	-- An addon has its own draw.SimpleText for a while
	local SimpleText, drawn = draw.SimpleText, 0
	function draw.SimpleText(...) drawn = drawn + 1 return SimpleText(...) end
	draw.SimpleTextOutlined("a", "b", 1, 2, white, 1, 1, 1, red)
	equal(drawn, 10, "draw.SimpleText of an addon")
	draw.SimpleText = SimpleText
	equal(select(2, show(draw.SimpleTextOutlined, "a", "b", 1, 2, white, 1, 1, 1, red)), 23, "calls to the engine")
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
	local move = { SetOrigin = function(_, pos) moved = pos end, GetOrigin = function() return moved or 0 end }
	ply:SetPos(10)
	equal(ply:GetPos(), 10, "at once")
	equal(hook.Run("FinishMove", ply, move), nil, "other hooks still run") equal(moved, 10, "again after the movement")
	moved = nil
	ply:SetPos(20)
	tick = tick + 1
	hook.Run("FinishMove", ply, move)
	equal(moved, nil, "not in a later movement")

	ply:SetPos(30)
	FindMetaTable("Entity").SetPos(ply, 35)
	hook.Run("PlayerPostThink", ply)
	equal(ply:GetPos(), 35, "two moves in another hook of PlayerPostThink")

	ply:SetPos(30)
	FindMetaTable("Entity").SetPos(ply, 0) -- what the engine does at the end of the movement
	hook.Run("PlayerPostThink", ply)
	equal(ply:GetPos(), 30, "made by another hook of FinishMove")
	FindMetaTable("Entity").SetPos(ply, 0)
	hook.Run("PlayerPostThink", ply)
	equal(ply:GetPos(), 0, "only once")

	ply:SetPos(40)
	FindMetaTable("Entity").SetPos(ply, 50)
	hook.Run("FinishMove", ply, move)
	equal(moved, 50, "moved by something else since the SetPos")

	ply:LagCompensation(true) ply:LagCompensation(true)
	equal(engine_calls["lag start"], 1)
	tick = tick + 1 -- an error skipped the end
	ply:LagCompensation(true)
	equal(engine_calls["lag start"], 2)

	-- With a parent, like a vehicle, SetPos is relative to it and GetPos is not
	newGame("server")
	local ENT, parent = FindMetaTable("Entity"), nil
	local SetPos, moves = ENT.SetPos, 0
	function ENT:GetParent() return parent or NULL end
	function ENT:SetPos(pos) moves = moves + 1 SetPos(self, parent and parent:GetPos() + pos or pos) end
	dofile("2_random_patches.lua")
	local vehicle = newEntity("Vehicle")
	ply, parent = newEntity("Player"), vehicle
	SetPos(vehicle, 1000)
	ply:SetPos(5)
	hook.Run("FinishMove", ply, move)
	equal(moved, 1005, "with a parent")
	ply:SetPos(5) moves, moved = 0, 1005
	hook.Run("PlayerPostThink", ply)
	equal(moves, 0, "a player with a parent follows it") equal(ply:GetPos(), 1005)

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

-- net.WriteType, net.WriteTable and net.ReadTable of the game, on the message of newGame
local function gameNetTables()
	local function hasCycle(t, visited)
		if visited[t] then return true end
		visited[t] = true
		for k, v in pairs(t) do
			if istable(k) and hasCycle(k, visited) or istable(v) and hasCycle(v, visited) then return true end
		end
		visited[t] = nil
		return false
	end
	function net.WriteTable(tab, seq)
		if hasCycle(tab, {}) then error("Cyclic table detected", 2) end
		if seq then
			net.WriteUInt(#tab, 32)
			for i = 1, #tab do net.WriteType(tab[i]) end
		else
			for k, v in pairs(tab) do net.WriteType(k) net.WriteType(v) end
			net.WriteType(nil)
		end
	end
	function net.ReadTable(seq)
		local tab = {}
		if seq then
			for i = 1, net.ReadUInt(32) do tab[i] = net.ReadType() end
			return tab
		end
		while true do
			local k = net.ReadType()
			if k == nil then return tab end
			tab[k] = net.ReadType()
		end
	end
	net.WriteVars = { [TYPE_NIL] = function(id) net.WriteUInt(id, 8) end, [77] = function(id, v) net.WriteUInt(id, 8) net.WriteString(v.custom) end }
	for id, name in pairs({ [TYPE_STRING] = "String", [TYPE_NUMBER] = "Double", [TYPE_BOOL] = "Bool", [TYPE_TABLE] = "Table", [TYPE_COLOR] = "Color" }) do
		net.WriteVars[id] = function(_, v) net.WriteUInt(id, 8) net["Write" .. name](v) end
	end
	net.ReadVars = { [77] = function() return "read " .. net.ReadString() end }
	function net.WriteType(v)
		local id = IsColor(v) and TYPE_COLOR or TypeID(v)
		return net.WriteVars[id](id, v)
	end
end

function tests.net_tables()
	newGame("server")
	gameNetTables()
	local custom = newproxy(true)
	getmetatable(custom).__index = { custom = "value" }
	local getID = { string = TYPE_STRING, number = TYPE_NUMBER, boolean = TYPE_BOOL, table = TYPE_TABLE, userdata = 77 }
	TypeID = function(v) return v == nil and TYPE_NIL or getID[original.type(v)] or -1 end
	local tableChecks, isTable = 0, istable
	istable = function(v) tableChecks = tableChecks + 1 return isTable(v) end

	local color, shared = setmetatable({ r = 1 }, FindMetaTable("Color")), { "shared" }
	local values = { 1, "two", false, { a = { b = { c = { 1, 2, 3 } } }, [{ "key" }] = true }, color, shared, { shared }, {}, custom }
	local empty, game = {}, {}
	for _, seq in ipairs({ false, true }) do
		net.Clear() net.WriteTable(values, seq)
		game[seq] = net.Message()
		net.Clear() net.WriteTable(empty, seq)
		game[seq] = game[seq] .. net.Message()
	end
	net.Clear() net.WriteType(values)
	game.type = net.Message()

	dofile("4_net.lua")
	for _, seq in ipairs({ false, true }) do
		net.Clear() net.WriteTable(values, seq)
		local message = net.Message()
		net.Rewind()
		local read = net.ReadTable(seq)
		equal(#read, #values) equal(read[3], false) equal(read[4].a.b.c[3], 3) equal(read[5], color) equal(read[7][1][1], "shared") equal(read[9], "read value")
		net.Clear() net.WriteTable(empty, seq)
		equal(message .. net.Message(), game[seq], "same message as the game")
	end
	net.Clear() net.WriteType(values)
	equal(net.Message(), game.type, "same message as the game")

	-- 20 tables one inside the other: 20 keys and 20 values to check, not 20 times more
	local deep = {}
	for _ = 1, 20 do deep = { deep } end
	tableChecks = 0
	net.WriteTable(deep)
	equal(tableChecks, 40, "cycles looked for once")

	local cyclic = { a = { b = {} } }
	cyclic.a.b.c = cyclic.a
	for _, write in ipairs({ net.WriteTable, net.WriteType }) do
		local ok, err = pcall(write, cyclic)
		equal(ok, false) assert(err:find("Cyclic table detected", 1, true), err)
	end
	cyclic = {}
	cyclic[cyclic] = true
	equal(pcall(net.WriteTable, cyclic), false, "cycle in a key")

	local before = net.WriteType
	function net.WriteType(v) if v == "short" then net.WriteUInt(99, 8) else before(v) end end
	net.Clear() net.WriteTable({ { "short" } })
	assert(net.Message():find("UInt 99", 1, true), "format of an addon ignored")
end

function tests.trim_replace()
	newGame("server")
	-- The ones of the game
	local function Trim(s, char)
		char = char and char:gsub("%p", "%%%0") or "%s"
		return string.match(s, "^" .. char .. "*(.-)" .. char .. "*$") or s
	end
	local function Replace(str, tofind, toreplace)
		local parts, position = {}, 1
		if tofind == "" then
			for i = 1, #tostring(str) do parts[i] = string.sub(str, i, i) end
		else
			for _ = 1, string.len(str) do
				local first, last = string.find(str, tofind, position, true)
				if not first then break end
				parts[#parts + 1], position = string.sub(str, position, first - 1), last + 1
			end
			parts[#parts + 1] = string.sub(str, position)
		end
		return parts[1] and table.concat(parts, toreplace) or str
	end
	local replaced = 0
	string.Trim = Trim
	function string.Replace(...) replaced = replaced + 1 return Replace(...) end
	dofile("3_glua_ext.lua")

	local characters = { " ", " ", "\t", "\n", "\0", "a", "b", "%", ".", "\195\169" }
	for _ = 1, 20000 do
		local parts = {}
		for i = 1, math.random(0, 9) do parts[i] = characters[math.random(#characters)] end
		local str = table.concat(parts)
		equal(string.Trim(str), Trim(str), ("Trim %q"):format(str))
		equal(string.Trim(str, "."), Trim(str, "."), ("Trim %q, ."):format(str))
		for _, find in ipairs({ "a", "ab", "%", " ", "", "%s" }) do
			equal(string.Replace(str, find, "<a>"), Replace(str, find, "<a>"), ("Replace %q in %q"):format(find, str))
		end
	end
	equal(string.Trim(12), "12") equal(string.Replace(12, 3, 4), "12") equal(string.Replace(12, 2, 4), "14") equal(string.Replace("", nil, "a"), "")
	equal(select("#", string.Trim(" a ")), 1) equal(select("#", string.Replace("a", "b", "c")), 1)
	replaced = 0
	string.Replace("abc", "d", "e")
	equal(replaced, 0, "table made for nothing")

	newGame("server", nil, true)
	string.Trim = Trim
	dofile("3_glua_ext.lua")
	equal(string.Trim, Trim, "Rusty SRCDS keeps its own Trim")
end

-- The module weapons of the game, with its table.Copy and table.Merge
local function gameWeapons()
	local list, log = {}, {}
	function Msg(message) log[#log + 1] = message end
	function table.Copy(t, done)
		local copy = setmetatable({}, debug.getmetatable(t))
		for k, v in pairs(t) do
			if istable(v) then
				done = done or {}
				done[t] = copy
				copy[k] = done[v] or table.Copy(v, done)
			else
				copy[k] = v
			end
		end
		return copy
	end
	function table.Merge(dest, source)
		for k, v in pairs(source) do
			if istable(v) and istable(dest[k]) then table.Merge(dest[k], v) else dest[k] = v end
		end
	end
	local function inherit(t, base)
		for k, v in pairs(base) do
			if t[k] == nil then t[k] = v elseif k ~= "BaseClass" and istable(t[k]) and istable(v) then inherit(t[k], v) end
		end
		t.BaseClass = base
		return t
	end
	function weapons.GetStored(name) return list[name] end
	function weapons.Get(name, retval)
		local stored = weapons.GetStored(name)
		if not stored then return nil end
		retval = retval or {}
		for k, v in pairs(stored) do if istable(v) then retval[k] = table.Copy(v) else retval[k] = v end end
		retval.Base = retval.Base or "weapon_base"
		if retval.Base ~= name then
			local base = weapons.Get(retval.Base)
			if base then retval = inherit(retval, base) else Msg("ERROR: Trying to derive weapon " .. name .. " from non existant SWEP " .. retval.Base .. "!\n") end
		end
		return retval
	end
	-- existing: the weapons in the game, by class
	function weapons.Register(t, name, existing)
		list[name] = t
		for class, weapon in pairs(existing or {}) do table.Merge(weapon, weapons.Get(class)) end
	end
	return list, log
end

local function sameContent(a, b, path)
	if not istable(a) or not istable(b) then return equal(a, b, path) end
	local _ = a.any, b.any -- fills BaseClass
	equal(getmetatable(a), getmetatable(b), path .. " metatable")
	for k, v in pairs(a) do sameContent(v, b[k], path .. "." .. tostring(k)) end
	for k in pairs(b) do assert(a[k] ~= nil, path .. "." .. tostring(k) .. " is missing") end
end

function tests.weapons_same_as_game()
	newGame("server")
	local list, log = gameWeapons()
	local gameGet = weapons.Get
	dofile("3_glua_ext.lua")
	local newGet = weapons.Get
	assert(newGet ~= gameGet)
	local color = FindMetaTable("Color")
	local function value(depth)
		local kind = math.random(depth > 0 and 7 or 4)
		if kind == 1 then return false elseif kind <= 4 then return math.random(1000) end
		local tab = kind == 5 and setmetatable({}, color) or {}
		for _ = 1, math.random(0, 4) do tab[math.random(2) == 1 and math.random(3) or ("abc"):sub(math.random(3)):sub(1, 1)] = value(depth - 1) end
		return tab
	end
	local names = { "weapon_base", "gun_base", "rifle_base", "rifle" }
	for _ = 1, 3000 do
		for i, name in ipairs(names) do
			list[name] = { Base = names[i - 1], ClassName = name }
			for _ = 1, math.random(0, 6) do list[name][("abcd"):sub(math.random(4)):sub(1, 1)] = value(3) end
		end
		if math.random(10) == 1 then list[names[math.random(2)]] = nil end -- a base class is missing
		local before = table.Copy(list)
		for _, name in ipairs(names) do
			local given = math.random(3) == 1 and { a = value(2), c = 1 } or nil -- a table to fill
			local function run(get)
				for i = #log, 1, -1 do log[i] = nil end
				weapons.Get = get -- the one of the game calls it for the base classes
				return get(name, given and table.Copy(given)), table.concat(log)
			end
			local expected, expectedLog = run(gameGet)
			local actual, actualLog = run(newGet)
			equal(actualLog, expectedLog)
			sameContent(actual, expected, name)
		end
		sameContent(list, before, "classes")
	end
end

function tests.weapons()
	newGame("server")
	local list = gameWeapons()
	dofile("3_glua_ext.lua")
	local get = weapons.Get
	list.weapon_base = { Slots = { 1 }, Damage = 5, Ammo = { type = "none" } }
	list.gun_base = { Base = "weapon_base", Think = "think of gun_base", Sounds = { fire = "bang" } }
	list.gun = { Base = "gun_base", Think = "think of gun", Ammo = { size = 30 } }
	equal(weapons.Get("unknown"), nil)

	local a, b = weapons.Get("gun"), weapons.Get("gun")
	equal(next(a.BaseClass), nil, "BaseClass filled for nothing")
	equal(a.BaseClass.Think, "think of gun_base") equal(a.BaseClass.BaseClass.Damage, 5) equal(a.BaseClass.missing, nil)

	-- Nothing is shared by two weapons, nor with their class
	a.Slots[1], a.Ammo.size, a.Sounds.fire, a.BaseClass.Sounds.fire, a.BaseClass.BaseClass.Slots[1] = 0, 0, 0, 0, 0
	a.BaseClass.Think = "changed"
	for _, weapon in ipairs({ b, weapons.Get("gun") }) do
		equal(weapon.Slots[1], 1) equal(weapon.Ammo.size, 30) equal(weapon.Sounds.fire, "bang")
		equal(weapon.BaseClass.Sounds.fire, "bang") equal(weapon.BaseClass.BaseClass.Slots[1], 1) equal(weapon.BaseClass.Think, "think of gun_base")
	end

	local written = weapons.Get("gun")
	written.BaseClass.Think = "mine"
	equal(written.BaseClass.Damage, 5) equal(written.BaseClass.Think, "mine", "written before anything is read")
	local copied = table.Copy(weapons.Get("gun"))
	equal(copied.BaseClass.Think, "think of gun_base", "BaseClass of a copy") equal(copied.BaseClass.Damage, 5)

	list.weapon_base.Damage, list.gun_base.Sounds.fire = 9, "boom"
	local changed = weapons.Get("gun")
	equal(changed.Damage, 9, "class changed while the game runs") equal(changed.Sounds.fire, "boom") equal(changed.BaseClass.Damage, 9)

	-- The file of gun_base is saved again
	local untouched = weapons.Get("gun")
	weapons.Register({ Base = "weapon_base", Think = "new think" }, "gun_base", { gun = b })
	weapons.Register(list.gun_base, "gun_base", { gun = untouched })
	equal(b.BaseClass.Think, "new think", "BaseClass after a reload") equal(untouched.BaseClass.Think, "new think", "BaseClass after a reload")
	equal(weapons.Get, get, "after Register") equal(next(weapons.Get("gun").BaseClass), nil)

	list.gun_base.Base = "gun"
	local ok, err = pcall(weapons.Get, "gun")
	equal(ok, false) assert(err:find("never end", 1, true), err)
end

function tests.jit()
	newGame("server")
	local real, options = jit, nil
	jit = { opt = { start = function(...) options = table.concat({ ... }, " ") end } }
	dofile("0_jit.lua")
	equal(options, "maxtrace=32000 maxmcode=32768")
	options, lemni = nil, {}
	dofile("0_jit.lua")
	equal(options, nil, "Rusty SRCDS keeps its own limits")
	lemni, jit = nil, {}
	dofile("0_jit.lua")
	jit = real
end

function tests.bench_jit()
	newGame("server")
	local real, util, result, lines = jit, jit.util or require("jit.util"), nil, {}
	jit = setmetatable({ util = util }, { __index = real })
	timer.Create = function(_, _, _, func) result = func end
	print = function(line) lines[#lines + 1] = line end

	local made = 0
	local function compile(count)
		for _ = 1, count do
			made = made + 1
			-- Loops of different sizes, as the traces are told apart by their size
			loadstring("local n = 0 for i = 1, 300 do n = n + i" .. (" * 3 + i"):rep(made % 23) .. " end")()
		end
	end
	real.flush()
	compile(30)
	dofile("tests/bench_jit.lua")
	for _ = 1, 3 do
		hook.Run("Tick") compile(5) hook.Run("Tick")
		real.flush()
		hook.Run("Tick") compile(4) hook.Run("Tick") compile(30) hook.Run("Tick") -- first traces made in several ticks
	end
	real.flush()
	compile(41) -- a flush and new traces in the same tick
	hook.Run("Tick")
	result()
	jit = real
	assert(lines[3]:match("^Traces:  %d+$"), lines[3])
	equal(lines[4], "Flushes: at least 4 in 16 ticks") equal(hook.HasHook("Tick"), false)
end

function tests.split_string()
	newGame("server")
	dofile("3_glua_ext.lua")
	local function split(separator, str) return table.concat(string.SplitString(separator, str), "|") end
	equal(split(",", "a,b,,c"), "a|b||c") equal(split(",", ",a,"), "|a") equal(split(",", "abc"), "abc") equal(split(",", ""), "")
	equal(split(", ", "a, b, , c"), "a|b||c", "separator of 2 characters") equal(split(", ", ", a, "), "|a") equal(split(", ", "a,b"), "a,b")
	equal(split("%d", "1%d2"), "1|2", "not a pattern") equal(split("", "abc"), "abc", "no separator") equal(split("", ""), "")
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

	-- Same results with a long list that is called often, for which a function is made
	tests[hookFile .. " many hooks"] = function()
		newGame("server", hookFile)
		local calls, compiled = {}, engine_calls.CompileString or 0
		local function log(name, result) return function(...) calls[#calls + 1] = name .. select("#", ...) return result end end
		local function run(...) calls = {} local result = hook.Run(...) table.sort(calls) return table.concat(calls, " "), result end
		local function runOften(...) for _ = 1, 300 do hook.Run(...) end return run(...) end

		for i = 1, 9 do hook.Add("E", "h" .. i, log("h" .. i .. ":")) end
		equal(runOften("E", nil, nil), "h1:2 h2:2 h3:2 h4:2 h5:2 h6:2 h7:2 h8:2 h9:2", "trailing nil")
		equal(engine_calls.CompileString, compiled + 1, "functions made")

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
	end
end

-- Calls through a loop before that could leave the event slow, so none is made with several hooks
function tests.hook_function_at_first_call()
	newGame("server", "hook.lua")
	local made, calls = engine_calls.CompileString or 0, 0
	local function run(name, functions, hooks)
		calls = 0
		hook.Run(name)
		equal(calls, hooks, "hooks called") equal((engine_calls.CompileString or 0) - made, functions, "functions made")
	end
	local function add(name, id) hook.Add(name, id, function() calls = calls + 1 end) end

	add("E", "a") run("E", 0, 1)
	add("E", "b") run("E", 1, 2) run("E", 1, 2)
	add("E", "b") run("E", 1, 2) -- replaced
	hook.Remove("E", "a") run("E", 1, 1)
	add("E", "c") run("E", 1, 2) -- in the place of the removed one
	add("E", "d") run("E", 2, 3)
	add("Other", "a") add("Other", "b") run("Other", 3, 2) run("E", 3, 3)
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
	newGame("server", "hook_v2.lua")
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
