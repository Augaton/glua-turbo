-- Lemni SRCDS and Rusty SRCDS already do all of this natively. A second cache of the
-- entity tables would only be one more thing that can get out of date.
if lemni then return end

-- The game has isstring, isnumber... but nothing for coroutines
function iscoroutine(val) return type(val) == "thread" end

do
	local ENT, PLY = FindMetaTable("Entity"), FindMetaTable("Player")
	local WEP, VEH = FindMetaTable("Weapon"), FindMetaTable("Vehicle")

	for _, meta in ipairs({ WEP, VEH, FindMetaTable("NPC") }) do
		setmetatable(meta, { __index = ENT })
	end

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

	EntityTable = setmetatable({}, {
		__mode = "k",
		__index = function(self, ent)
			local tab = CGetTable(ent)
			rawset(self, ent, tab)
			return tab
		end
	})

	local EntityTable, simple = EntityTable, timer.Simple
	local classes = setmetatable({}, { __mode = "k" })

	-- Weak keys are not enough, as most entity tables refer to their own entity
	hook.Add("EntityRemoved", "CleanupEntityTableCache", function(ent)
		simple(0, function() EntityTable[ent], classes[ent] = nil, nil end)
	end)

	-- The same for Entity.GetClass. Only on the server: the client is not known to have the final class at once.
	if SERVER then
		CEntityGetClass = CEntityGetClass or ENT.GetClass
		CEntitySetKeyValue = CEntitySetKeyValue or ENT.SetKeyValue
		local CGetClass, CSetKeyValue = CEntityGetClass, CEntitySetKeyValue

		function ENT:GetClass()
			local class = classes[self]
			if class then return class end

			class = CGetClass(self)
			classes[self] = class
			return class
		end

		-- Some entities change their class when they spawn, after this hook: dynamic_prop becomes prop_dynamic
		hook.Add("OnEntityCreated", "CleanupEntityClassCache", function(ent)
			simple(0, function() classes[ent] = nil end)
		end)

		-- ent:SetKeyValue("classname", "something else")
		function ENT:SetKeyValue(key, value)
			CSetKeyValue(self, key, value)
			classes[self] = nil
		end
	end

	function ENT:GetTable() return EntityTable[self] end

	function ENT:SetTable(tab)
		CSetTable(self, tab)
		EntityTable[self] = nil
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

	-- ent.Owner is the engine's owner, unless the entity has a field with that name
	local function indexer(meta)
		return function(self, key)
			local val = meta[key]
			if val ~= nil then return val end
			val = (EntityTable[self] or empty)[key]
			if val == nil and key == "Owner" then return GetOwner(self) end
			return val
		end
	end

	ENT.__index = indexer(ENT)
	-- These two find the functions of Entity through their own metatable, see above
	WEP.__index = indexer(WEP)
	VEH.__index = indexer(VEH)
end
