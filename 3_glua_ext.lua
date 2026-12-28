if glua_ext_loaded then return end

local R = debug.getregistry()
local ENTITY = R.Entity
local WEAPON = R.Weapon
local NPC = R.NPC
local PLAYER = R.Player
local PHYS = R.PhysObj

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
	local strSub, strFind, strMatch, strLen = string.sub, string.find, string.match, string.len

	-- Like string.Explode, but without an empty string at the end. With a first search before the loop, LuaJIT would
	-- not compile that one, and this would be slower than string.Explode on the 64-bit version.
	string.SplitString = function(separator, str)
		if separator == "" then return { str } end

		local results, lastPos = {}, 1
		for i = 1, strLen(str) do
			local first, last = strFind(str, separator, lastPos, true)
			if not first then break end
			results[i] = strSub(str, lastPos, first - 1)
			lastPos = last + 1
		end

		local lastArg = strSub(str, lastPos)
		if lastArg ~= "" then results[#results + 1] = lastArg end

		return results
	end

	-- The original looks for the end of the string again after each character.
	-- Lemni SRCDS and Rusty SRCDS have their own.
	if not lemni then
		local Trim = string.Trim

		function string.Trim(str, char)
			if char then return Trim(str, char) end

			local first = strFind(str, "%S")
			return first and strMatch(str, ".*%S", first) or ""
		end
	end

	-- The original always cuts the string into a table, even if there is nothing to replace
	local Replace = string.Replace

	function string.Replace(str, tofind, toreplace)
		if tofind and tofind ~= "" and not strFind(str, tofind, 1, true) then return tostring(str) end
		return Replace(str, tofind, toreplace)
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

	local GetPos, DistToSqr = ENTITY.GetPos, R.Vector.DistToSqr

	function util.BlastDamageSqr(inflictor, attacker, damageOrigin, damageRadius, damage)
		if damage == 0 then return end

		local _, players = player.Iterator()
		local ply = NULL
		local dmg = 0

		-- Only made if a player is near. Not shared by the calls: the damage of an explosion can start another one
		local trace, traceData

		local sqr = damageRadius * damageRadius
		local dist = 0

		for i = 1, #players do
			ply = players[i]

			if ply then
				dist = DistToSqr(GetPos(ply), damageOrigin)

				if dist == 0 or dist <= sqr then
					dmg = dist == 0 and damage or 0

					if dmg == 0 then
						if not trace then
							trace = {}
							traceData = {start = damageOrigin, output = trace, filter = {inflictor}}
						end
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

-- The game calls weapons.Get for each new weapon. The original also makes its BaseClass, with everything the weapon
-- inherits, then the BaseClass of that one, and so on, but few weapons use them. Here, BaseClass is only filled when
-- something is read or written in it: until then, pairs finds nothing there.
do
	local istable, pairs, setmetatable, copy = istable, pairs, setmetatable, table.Copy
	local originalGet, originalRegister = weapons.Get, weapons.Register

	local function fill(self, name)
		setmetatable(self, nil)
		weapons.Get(name, self)
	end

	local metatables = {}
	local function newBaseClass(name)
		local meta = metatables[name]
		if not meta then
			meta = {
				__index = function(self, key) fill(self, name) return self[key] end,
				__newindex = function(self, key, value) fill(self, name) self[key] = value end
			}
			metatables[name] = meta
		end
		return setmetatable({}, meta)
	end

	-- Adds what is missing in tab. From the closest base class to the furthest: a value that is not a table stops
	-- the ones of the next classes from going into the table that hides it.
	local inheritTable
	local function inherit(tab, base, stopped)
		for k, v in pairs(base) do
			if k ~= "BaseClass" then
				local own = tab[k]
				if own == nil then
					tab[k] = istable(v) and copy(v) or v
				elseif istable(own) and not stopped[own] then
					if istable(v) then inheritTable(own, v, stopped) else stopped[own] = true end
				end
			end
		end
	end

	-- As in the original, the tables inside have a BaseClass too
	function inheritTable(tab, base, stopped)
		inherit(tab, base, stopped)
		if tab.BaseClass then inheritTable(tab.BaseClass, base, stopped) else tab.BaseClass = copy(base) end
	end

	function weapons.Get(name, retval)
		local stored = weapons.GetStored(name)
		if not stored then return nil end

		retval = retval or {}
		for k, v in pairs(stored) do retval[k] = istable(v) and copy(v) or v end
		retval.Base = retval.Base or "weapon_base"

		local class, base, stopped = name, retval.Base, {}
		for _ = 1, 100 do
			if base == class then return retval end

			stored = weapons.GetStored(base)
			if not stored then
				Msg("ERROR: Trying to derive weapon " .. tostring(class) .. " from non existant SWEP " .. tostring(base) .. "!\n")
				return retval
			end

			if class == name then retval.BaseClass = newBaseClass(base) end
			inherit(retval, stored, stopped)
			class, base = base, stored.Base or "weapon_base"
		end
		error("weapons.Get: the base classes of " .. tostring(name) .. " never end")
	end

	-- When the file of a weapon changes, the original merges the new class into the weapons that exist, with
	-- pairs: it needs a BaseClass that is already filled
	function weapons.Register(...)
		local get = weapons.Get
		weapons.Get = originalGet
		originalRegister(...)
		weapons.Get = get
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