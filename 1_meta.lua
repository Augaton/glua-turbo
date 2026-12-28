-- Lemni SRCDS and Rusty SRCDS already do all of this natively. A second cache of the
-- entity tables would only be one more thing that can get out of date.
if lemni then return end

-- The game has isstring, isnumber... but nothing for coroutines
function iscoroutine(val) return type(val) == "thread" end

do
	local ENT, PLY = FindMetaTable("Entity"), FindMetaTable("Player")
	local WEP, VEH = FindMetaTable("Weapon"), FindMetaTable("Vehicle")
	local NPC, BOT = FindMetaTable("NPC"), FindMetaTable("NextBot")

	-- Entity.GetPos(ent) and Player.Nick(ply), while Entity(1) and Player(1) still work
	-- Credits: https://github.com/swampservers/contrib/blob/master/lua/swamp/sh_meta.lua
	if isfunction(Entity) then
		local EntityFunction = Entity
		Entity = setmetatable(ENT, { __call = function(_, x) return EntityFunction(x) end })
	end

	if isfunction(Player) then
		local PlayerFunction = Player
		Player = setmetatable(PLY, { __call = function(_, x) return PlayerFunction(x) end })
	end

	-- Entity.GetTable is a call to the engine: only make it once per entity
	CEntityGetTable = CEntityGetTable or ENT.GetTable
	CEntitySetTable = CEntitySetTable or ENT.SetTable
	local CGetTable, CSetTable, rawset = CEntityGetTable, CEntitySetTable, rawset

	local removed = setmetatable({}, { __mode = "k" })
	EntityTable = setmetatable({}, {
		__mode = "k",
		__index = function(self, ent)
			local tab = CGetTable(ent)
			if tab and not removed[ent] then rawset(self, ent, tab) end
			return tab
		end
	})

	local EntityTable, simple = EntityTable, timer.Simple
	local classes = setmetatable({}, { __mode = "k" })

	-- Weak keys are not enough, as most entity tables refer to their own entity
	hook.Add("EntityRemoved", "CleanupEntityTableCache", function(ent, fullUpdate)
		-- A removed entity is valid until the end of the tick, and other addons may still read it: do not keep it again.
		-- After a full update of the client, the entity comes back.
		removed[ent] = not fullUpdate or nil
		EntityTable[ent], classes[ent] = nil, nil
		if fullUpdate then simple(0, function() EntityTable[ent], classes[ent] = nil, nil end) end
	end)

	-- The same for Entity.GetClass. Only on the server: the client is not known to have the final class at once.
	if SERVER then
		CEntityGetClass, CEntitySpawn = CEntityGetClass or ENT.GetClass, CEntitySpawn or ENT.Spawn
		local CGetClass, CSpawn, lower = CEntityGetClass, CEntitySpawn, string.lower
		local changing, renamed = setmetatable({}, { __mode = "k" }), setmetatable({}, { __mode = "k" })

		function ENT:GetClass()
			local class = classes[self]
			if class then return class end

			class = CGetClass(self)
			if not changing[self] and not removed[self] then classes[self] = class end
			return class
		end

		-- Always ask the engine until the next tick, or for good if the entity was renamed
		local function forgetClass(ent)
			classes[ent], changing[ent] = nil, true
			simple(0, function() changing[ent] = renamed[ent] end)
		end

		-- Some entities change their class when they spawn: dynamic_prop becomes prop_dynamic
		hook.Add("OnEntityCreated", "CleanupEntityClassCache", forgetClass)

		function ENT:Spawn()
			forgetClass(self)
			return CSpawn(self)
		end

		-- A map can rename an entity: AddOutput "classname something". A scripted weapon then takes its own class
		-- back when it is picked up or when its owner dies, and nothing tells it.
		hook.Add("AcceptInput", "CleanupEntityClassCache", function(ent, input)
			if lower(input) ~= "addoutput" then return end
			renamed[ent] = true
			forgetClass(ent)
		end)
	end

	function ENT:GetTable() return EntityTable[self] end

	function ENT:SetTable(tab)
		CSetTable(self, tab)
		EntityTable[self] = nil
	end

	-- The engine compares the name with the ones of all the animations of the model, and a player has 465 of them.
	-- Keep the number, then only ask the engine if it still has this name. It may not: GetModel does not always give
	-- the model that is really used, and for an activity like ACT_IDLE the engine picks an animation at random.
	-- Names that are not found are not kept: the model may not be loaded yet.
	-- The checks take as long as a search among 15 animations: only do this for the names that were found further once.
	CEntityLookupSequence = CEntityLookupSequence or ENT.LookupSequence
	local CLookupSequence, GetModel = CEntityLookupSequence, ENT.GetModel
	local GetSequenceName, SequenceDuration = ENT.GetSequenceName, ENT.SequenceDuration
	local lower, sequences, far = string.lower, {}, {}

	function ENT:LookupSequence(name)
		if far[name] then
			local known = sequences[GetModel(self)]
			local id = known and known[name]
			if id then
				local label = GetSequenceName(self, id)
				if label == name or lower(label) == lower(name) then return id, SequenceDuration(self, id) end
			end
		end

		local id, duration = CLookupSequence(self, name)
		if id and id > 15 then
			far[name] = true
			local model = GetModel(self)
			if model then
				sequences[model] = sequences[model] or {}
				sequences[model][name] = id
			end
		end
		return id, duration
	end

	local GetOwner = ENT.GetOwner
	local empty = {}

	function PLY:__index(key)
		local val = PLY[key]
		if val ~= nil then return val end
		val = ENT[key]
		if val ~= nil then return val end
		return (EntityTable[self] or empty)[key]
	end

	-- ent.Owner is the engine's owner, unless the entity has a field with that name.
	-- Not one function for both: LuaJIT would only compile it well for the first one that is used a lot.
	function ENT:__index(key)
		local val = ENT[key]
		if val ~= nil then return val end
		val = (EntityTable[self] or empty)[key]
		if val == nil and key == "Owner" then return GetOwner(self) end
		return val
	end

	function WEP:__index(key)
		local val = WEP[key]
		if val ~= nil then return val end
		val = ENT[key]
		if val ~= nil then return val end
		val = (EntityTable[self] or empty)[key]
		if val == nil and key == "Owner" then return GetOwner(self) end
		return val
	end

	-- The functions of the engine, by metatable: they are not lost if this file is loaded again
	CEntityIndex, CEntityNewIndex = CEntityIndex or {}, CEntityNewIndex or {}

	-- In the game these are entirely in the engine, which has its own answer for two keys without a field
	for _, meta in ipairs({ VEH, NPC, BOT }) do
		CEntityIndex[meta] = CEntityIndex[meta] or meta.__index
		local CIndex = CEntityIndex[meta]

		function meta:__index(key)
			local val = meta[key]
			if val ~= nil then return val end
			val = ENT[key]
			if val ~= nil then return val end
			val = (EntityTable[self] or empty)[key]
			if val == nil and (key == "Owner" or key == "Entity") then return CIndex(self, key) end
			return val
		end
	end

	-- ent.field = value. The engine only has to know about CalcAbsolutePosition, and ignores the entities
	-- without a table. Only on the server: the client has more of these keys, like RenderOverride.
	if SERVER then
		for _, meta in ipairs({ ENT, PLY, WEP, VEH, NPC, BOT }) do
			CEntityNewIndex[meta] = CEntityNewIndex[meta] or meta.__newindex
			local CNewIndex = CEntityNewIndex[meta]

			function meta:__newindex(key, value)
				local tab = EntityTable[self]
				if tab and key ~= "CalcAbsolutePosition" then
					tab[key] = value
				else
					CNewIndex(self, key, value)
				end
			end
		end
	end
end
