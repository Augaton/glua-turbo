if glua_ext_loaded then return end

local R = debug.getregistry()
local ENTITY = R.Entity
local WEAPON = R.Weapon
local NPC = R.NPC
local PLAYER = R.Player
local PHYS = R.PhysObj

-- type and TypeID are calls to the engine, except on Lemni SRCDS and Rusty SRCDS where they are compiled Lua
if not lemni then
	local getmetatable = getmetatable
	local typeNames, typeIDs = {}, {}

	local function register(meta, name, id)
		-- Some of them only exist on the client, or if 1_meta.lua is there
		if meta then typeNames[meta], typeIDs[meta] = name, id end
	end

	register(debug.getmetatable(""), 'string', TYPE_STRING)
	register(debug.getmetatable(0), 'number', TYPE_NUMBER)
	register(debug.getmetatable(false), 'boolean', TYPE_BOOL)
	register(debug.getmetatable(function() end), 'function', TYPE_FUNCTION)
	register(debug.getmetatable(coroutine.create(function() end)), 'thread', TYPE_THREAD)
	register(R.Vector, 'Vector', TYPE_VECTOR)
	register(R.Angle, 'Angle', TYPE_ANGLE)
	register(R.VMatrix, 'VMatrix', TYPE_MATRIX)
	register(PLAYER, 'Player', TYPE_ENTITY)
	register(ENTITY, 'Entity', TYPE_ENTITY)
	register(WEAPON, 'Weapon', TYPE_ENTITY)
	register(NPC, 'NPC', TYPE_ENTITY)
	register(R.Vehicle, 'Vehicle', TYPE_ENTITY)
	register(R.CSEnt, 'CSEnt', TYPE_ENTITY)
	register(R.Color, 'table', TYPE_TABLE) -- like the original: TYPE_COLOR is only for net.WriteType
	register(PHYS, 'PhysObj', TYPE_PHYSOBJ)
	register(R.IMaterial, 'IMaterial', TYPE_MATERIAL)
	register(R.IMesh, 'IMesh', TYPE_IMESH)
	register(R.Panel, 'Panel', TYPE_PANEL)
	register(R.CTakeDamageInfo, 'CTakeDamageInfo', TYPE_DAMAGEINFO)
	register(R.CEffectData, 'CEffectData', TYPE_EFFECTDATA)
	register(R.CMoveData, 'CMoveData', TYPE_MOVEDATA)
	register(R.CUserCmd, 'CUserCmd', TYPE_USERCMD)
	register(R.ConVar, 'ConVar', TYPE_CONVAR)

	oldType = oldType or type
	oldTypeID = oldTypeID or TypeID
	local CType, CTypeID, TYPE_NIL = oldType, oldTypeID, TYPE_NIL

	function type(object)
		if object == nil then return 'nil' end
		return typeNames[getmetatable(object)] or CType(object)
	end

	function TypeID(object)
		if object == nil then return TYPE_NIL end
		return typeIDs[getmetatable(object)] or CTypeID(object)
	end
end

---- 1 000 000
-- table.remove:
        -- sum = 12.332
        -- avg = 0.12332
        -- median = 0.010999999999999
-- table.Remove:
        -- sum = 1.041
        -- avg = 0.01041
        -- median = 0.009999999999998
function table.Remove(tbl, index)
    local c = #tbl

	-- if index > c then
		-- index = c
	-- end

	local lastValue = tbl[index]

	if index >= c or c == 1 then
		tbl[index] = nil
    else
        tbl[index] = tbl[c]
        tbl[c] = nil
    end

	return lastValue
end

do
	local strSub = string.sub
	-- string.GetPathFromFilename = function(path)
		-- local i = #path
		-- ::iter::
		-- local c = strSub( path, i, i )
		-- if ( c == "/" or c == "\\" ) then return strSub( path, 1, i ) end
		-- i = i - 1
		-- if i > 0 then goto iter end
		-- return path
	-- end

-- string.Explode:
        -- sum = 2.867
        -- avg = 0.02867
        -- median = 0.027500000000003
-- string.SplitString:
        -- sum = 0.69100000000003
        -- avg = 0.0069100000000003
        -- median = 0.0059999999999718
	local strLen, strFind = string.len, string.find
	string.SplitString = function(separator, str)
		local results = {}
		local index, lastPos = 1, 1
		local i, iMax = 1, strLen(str)
		local lastArg

		if strLen(separator) > 1 then
			-- The loop below only compares one character
			local first, last = strFind(str, separator, 1, true)
			while first do
				results[index] = strSub(str, lastPos, first - 1)
				index, lastPos = index + 1, last + 1
				first, last = strFind(str, separator, lastPos, true)
			end
		else
			::iter::
			if strSub(str, i, i) == separator then
				lastArg = strSub(str, lastPos, i - 1)
				-- #lastArg > 0 then
					results[index] = lastArg
					index = index + 1
				-- end
				lastPos = i + 1
			end
			i = i + 1
			if i <= iMax then goto iter end
		end

		lastArg = strSub(str, lastPos)
		if lastArg ~= "" then results[index] = lastArg end

		return results
	end
end

do
	---- 1 000 000
	-- BlastDamageSqr:
			-- sum = 0.13600000000002
			-- avg = 0.13600000000002
			-- median = 0.13600000000002
	-- BlastDamage:
			-- sum = 0.858
			-- avg = 0.858
			-- median = 0.858

	function util.BlastDamageSqr(inflictor, attacker, damageOrigin, damageRadius, damage)
		if damage == 0 then return end

		local _, players = player.Iterator()
		local ply = NULL
		local dmg = 0

		-- Not shared by the calls: the damage of an explosion can start another one
		local trace = {}
		local traceData = {start = damageOrigin, output = trace, filter = {inflictor}}

		local sqr = damageRadius * damageRadius
		local dist = 0

		for i = 1, #players do
			ply = players[i]

			if ply then
				dist = ply:GetPos():DistToSqr(damageOrigin)

				if dist == 0 or dist <= sqr then
					dmg = dist == 0 and damage or 0

					if dmg == 0 then
						traceData.filter[2] = ply
						traceData.endpos = ply:NearestPoint(damageOrigin)
						util.TraceLine(traceData)

						if not trace.Hit or trace.Entity == ply then
							dmg = ((damageRadius - traceData.endpos:Distance(damageOrigin)) / damageRadius) * damage
						end
					end

					if dmg > 0 then
						-- For each player: the game only has one DamageInfo, which the hooks of the
						-- previous player may have changed
						local info = DamageInfo()
						info:SetAttacker(attacker)
						info:SetInflictor(inflictor)
						info:SetDamageType(DMG_BLAST)
						info:SetDamageForce(vector_up)
						info:SetDamagePosition(damageOrigin)
						info:SetDamage(dmg)
						ply:TakeDamageInfo(info)
					end
				end
			end
		end
	end
end

-- Constant answers instead of calls to the engine, which Lemni SRCDS and Rusty SRCDS do not make
if not lemni then
	local function returnFalse() return false end
	local function returnTrue() return true end

	local kinds = { IsPlayer = PLAYER, IsWeapon = WEAPON, IsNPC = NPC }
	local metas = { ENTITY, WEAPON, NPC, PLAYER, PHYS }

	-- Only on the server: the client is not known to give its own metatable to a NextBot
	if (SERVER and R.NextBot) then
		kinds.IsNextBot = R.NextBot
		metas[#metas + 1] = R.NextBot
	end

	for name, kind in pairs(kinds) do
		for _, meta in ipairs(metas) do
			meta[name] = meta == kind and returnTrue or returnFalse
		end
	end
end

-- The game already keeps the lists of its iterators up to date

-- example ::
-- local playerLen, players = player.All()
-- for i = 1, playerLen do print(i, players[i]) end
function player.All()
	local _, players = player.Iterator()
	return #players, players
end

function ents.All()
	local _, entities = ents.Iterator()
	return #entities, entities
end

-- alias player.GetCount but faster
function player.Count()
	return (player.All())
end

-- alias ents.GetCount but faster
function ents.Count()
	return (ents.All())
end

-- Adds a distance: ply:GetEyeTrace(distance), ply:GetEyeTraceNoCursor(distance)
-- The base gamemode defines both functions, so they can only be replaced once it is loaded
hook.Add("PostGamemodeLoaded", "glua_ext.GetEyeTrace", function()
	local TraceLine = util.TraceLine

	local VECTOR = R.Vector
	local V_Add, V_Mul, V_Set = VECTOR.Add, VECTOR.Mul, VECTOR.Set
	local GetAimVector, EyePos = PLAYER.GetAimVector, ENTITY.EyePos
	local EyeAngles, Forward = ENTITY.EyeAngles, R.Angle.Forward

	-- Thanks @GoodOldBrick
	-- Only the input is shared by the calls: a result must stay valid after the next trace
	local START_VECTOR, END_VECTOR = Vector(), Vector()
	local trace = { start = START_VECTOR, endpos = END_VECTOR }

	local function eyeTrace(ply, direction, distance)
		V_Set(START_VECTOR, EyePos(ply))
		V_Set(END_VECTOR, direction)
		V_Mul(END_VECTOR, distance or 32768)
		V_Add(END_VECTOR, START_VECTOR)

		trace.filter = ply
		return TraceLine(trace)
	end

	-- On the client, the originals keep their result for the whole frame
	local GetEyeTrace, GetEyeTraceNoCursor = PLAYER.GetEyeTrace, PLAYER.GetEyeTraceNoCursor

	function PLAYER:GetEyeTrace(distance)
		if (CLIENT and not distance) then return GetEyeTrace(self) end
		return eyeTrace(self, GetAimVector(self), distance)
	end

	function PLAYER:GetEyeTraceNoCursor(distance)
		if (CLIENT and not distance) then return GetEyeTraceNoCursor(self) end
		return eyeTrace(self, Forward(EyeAngles(self)), distance)
	end
end)

MAX_PLAYER_BITS = MAX_PLAYER_BITS or math.ceil( math.log( 1 + game.MaxPlayers() ) / math.log( 2 ) )

do
	local cachergb = {}
	local cachehex = {}

	for i = 0, 255 do
		local c = string.format("%02x", i)
		cachergb[c] = i
		cachehex[i] = c
	end

	util.RGBToHex2 = function(r, g, b)
		return ( cachehex[r] or "ff" ) .. (cachehex[g] or "ff" ) .. ( cachehex[b] or "ff" ) .. "ff"
	end

	util.RGBToHex = function(color)
		return ( cachehex[color.r] or "ff" ) .. (cachehex[color.g] or "ff" ) .. ( cachehex[color.b] or "ff" ) .. "ff"
	end

	util.RGBAToHex = function(color)
		return ( cachehex[color.r] or "ff" ) .. (cachehex[color.g] or "ff" ) .. ( cachehex[color.b] or "ff" ) .. ( cachehex[color.a] or "ff" )
	end

	local sub, lower = string.sub, string.lower
	util.HexToRGB = function(hex)
		hex = lower(hex)
		return cachergb[sub(hex,1,2)], cachergb[sub(hex,3,4)], cachergb[sub(hex,5,6)]
	end

	util.HexToRGBA = function(hex)
		hex = lower(hex)
		return cachergb[sub(hex,1,2)], cachergb[sub(hex,3,4)], cachergb[sub(hex,5,6)], cachergb[sub(hex,7,8)]
	end

	-- :: Example ::
	-- TOOL.ClientConVar[ "hex" ] = "ffffffff"
	-- ply:ConCommand( "remover_hex " .. util.RGBAToHex( color_white ) )
	-- local hex = LocalPlayer():GetInfo("remover_hex")
	-- if not hex then hex = "ffffffff" end
	-- local r,g,b,a = util.HexToRGBA(hex)
end

glua_ext_loaded = true