-- Lemni SRCDS and Rusty SRCDS already do all of this natively. A second cache of the
-- entity tables would only be one more thing that can get out of date.
if lemni then return end

do
	local getmetatable = getmetatable

	-- Basic types have no metatable by default. Giving them one lets getmetatable tell them
	-- apart, and unlike the original functions it does not leave the code compiled by LuaJIT.
	local function basicMeta(value, name)
		local meta = debug.getmetatable(value)
		if not meta then
			meta = { MetaName = name, MetaID = TypeID(value) }
			debug.setmetatable(value, meta)
		end
		return meta
	end

	local STRING = basicMeta("", "string")
	local NUMBER = basicMeta(0, "number")
	local FUNCTION = basicMeta(function() end, "function")
	local BOOLEAN = basicMeta(true, "boolean")
	local THREAD = basicMeta(coroutine.create(function() end), "thread")

	function isstring(val) return getmetatable(val) == STRING end
	function isnumber(val) return getmetatable(val) == NUMBER end
	function isfunction(val) return getmetatable(val) == FUNCTION end
	function isbool(val) return getmetatable(val) == BOOLEAN end
	function iscoroutine(val) return getmetatable(val) == THREAD end

	for name, global in pairs({
		Vector = "isvector", Angle = "isangle", VMatrix = "ismatrix", Panel = "ispanel"
	}) do
		local meta = FindMetaTable(name)
		-- There are no panels on the server: nil would match every table without a metatable
		if meta then
			_G[global] = function(val) return getmetatable(val) == meta end
		end
	end
end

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

	-- Weak keys are not enough, as most entity tables refer to their own entity
	hook.Add("EntityRemoved", "CleanupEntityTableCache", function(ent)
		simple(0, function() EntityTable[ent] = nil end)
	end)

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
