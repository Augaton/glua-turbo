-- Lemni SRCDS and Rusty SRCDS are as fast with the original functions
if not lemni then
	local IsColor, TypeID, type, error = IsColor, TypeID, type, error
	local istable, pairs = istable, pairs
	local TYPE_COLOR, TYPE_TABLE, TYPE_NIL = TYPE_COLOR or 255, TYPE_TABLE, TYPE_NIL
	local WriteUInt, ReadUInt = net.WriteUInt, net.ReadUInt

	-- Same format as the original functions, without their wrappers.
	-- net.WriteVars and net.ReadVars are left alone, as addons may add their own types to them.
	local writers = {
		[TYPE_STRING] = net.WriteString, [TYPE_NUMBER] = net.WriteDouble,
		[TYPE_BOOL] = net.WriteBool, [TYPE_ENTITY] = net.WriteEntity, [TYPE_VECTOR] = net.WriteVector,
		[TYPE_ANGLE] = net.WriteAngle, [TYPE_MATRIX] = net.WriteMatrix, [TYPE_COLOR] = net.WriteColor,
		[TYPE_NIL] = function() end
	}

	local readers = {
		[TYPE_STRING] = net.ReadString, [TYPE_NUMBER] = net.ReadDouble, [TYPE_TABLE] = net.ReadTable,
		[TYPE_BOOL] = net.ReadBool, [TYPE_ENTITY] = net.ReadEntity, [TYPE_VECTOR] = net.ReadVector,
		[TYPE_ANGLE] = net.ReadAngle, [TYPE_MATRIX] = net.ReadMatrix, [TYPE_COLOR] = net.ReadColor,
		[TYPE_NIL] = function() end
	}

	local function writeTyped(value, writeTable)
		local typeid = IsColor(value) and TYPE_COLOR or TypeID(value)

		local write = typeid == TYPE_TABLE and writeTable or writers[typeid]
		if write then
			WriteUInt(typeid, 8)
			return write(value)
		end

		local custom = net.WriteVars[typeid]
		if custom then return custom(typeid, value) end

		error("net.WriteType: Couldn't write " .. type(value) .. " (type " .. typeid .. ")")
	end

	local function WriteType(value) return writeTyped(value) end
	net.WriteType = WriteType

	local function isCyclic(tab, parents)
		if parents[tab] then return true end
		parents[tab] = true

		for k, v in pairs(tab) do
			if istable(k) and isCyclic(k, parents) or istable(v) and isCyclic(v, parents) then return true end
		end

		parents[tab] = nil
		return false
	end

	local function writeTable(tab, seq)
		if seq then
			local length = #tab
			WriteUInt(length, 32)
			for i = 1, length do writeTyped(tab[i], writeTable) end
			return
		end

		for k, v in pairs(tab) do
			writeTyped(k, writeTable)
			writeTyped(v, writeTable)
		end
		WriteUInt(TYPE_NIL, 8) -- end of the table
	end

	-- The original looks for cycles in the whole table, then again in each of the tables inside
	local originalWriteTable = net.WriteTable

	function net.WriteTable(tab, seq)
		-- An addon has its own format, which its net.ReadType expects inside tables too
		if net.WriteType ~= WriteType then return originalWriteTable(tab, seq) end

		if isCyclic(tab, {}) then
			error("net.WriteTable: Cyclic table detected. Cannot write tables with cyclic references.", 2)
		end
		writeTable(tab, seq)
	end
	writers[TYPE_TABLE] = net.WriteTable

	function net.ReadType(typeid)
		typeid = typeid or ReadUInt(8)

		local read = readers[typeid] or net.ReadVars[typeid]
		if read then return read() end

		error("net.ReadType: Couldn't read type " .. typeid)
	end
end

-- SteamID64
do
	-- Benchmark results (100,000 iterations in Garry's Mod LuaJIT 2.0.4):
	-- | Method         | Time (ms) | Data Size |
	-- |----------------|-----------|-----------|
	-- | `WriteString`  | 520       | 18 bytes  |
	-- | `WriteUInt x2` | 120       | 41 bits   |

	-- Numbers are only exact up to 2^53, so the 17 digits are sent as 5 + 12
	local mask = 0x100000000

	function net.WriteSteamID64(steamid64)
		local prefix, part = string.match(steamid64 or "", "^(%d%d%d%d%d)(%d%d%d%d%d%d%d%d%d%d%d%d)$")
		if not prefix then
			error("net.WriteSteamID64: not a SteamID64: " .. tostring(steamid64), 2)
		end

		prefix, part = tonumber(prefix), tonumber(part)
		local is_special = prefix ~= 76561

		net.WriteUInt(part % mask, 32)
		net.WriteBool(is_special)
		net.WriteUInt(math.floor(part / mask), is_special and 10 or 8)
		if is_special then net.WriteUInt(prefix, 17) end
	end

	function net.ReadSteamID64()
		local low = net.ReadUInt(32)
		local is_special = net.ReadBool()
		local high = net.ReadUInt(is_special and 10 or 8)
		local prefix = is_special and net.ReadUInt(17) or 76561

		return string.format("%05d%012.0f", prefix, high * mask + low)
	end
end

-- The original looks up the name of the message and lowers it for every message received.
-- An identifier keeps its name until the map changes, so this only has to be done once.
do
	local ReadHeader, NetworkIDToString, lower = net.ReadHeader, util.NetworkIDToString, string.lower
	local names = {}

	function net.Incoming(length, client)
		local id = ReadHeader()
		local name = names[id]

		if not name then
			name = NetworkIDToString(id)
			if not name then return end
			name = lower(name)
			names[id] = name
		end

		local receiver = net.Receivers[name]
		-- The length includes the 16 bits of the identifier
		if receiver then receiver(length - 16, client) end
	end
end
