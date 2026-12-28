local addonName = 'Random Patches'
local NULL = NULL

local math_random = math.random
local next, istable = next, istable

do
	local mmin, mmax = math.min, math.max
	function math.Clamp( _in, low, high )
		return mmin( mmax( _in, low ), high )
	end
end

function table.Shuffle(tbl)
	for i = #tbl, 2, -1 do
		-- Picking among all the elements each time would make some orders more likely
		local j = math_random(1, i)
		tbl[i], tbl[j] = tbl[j], tbl[i]
	end
	return tbl
end

function table.Random( tbl, issequential )
	if issequential then
		local length = #tbl
		if length == 0 then return end

		local index = math_random(1, length)
		return tbl[index], index
	end

	local count = 0
	for _ in next, tbl do count = count + 1 end
	if count == 0 then return end

	local left = math_random(1, count)
	for key, value in next, tbl do
		left = left - 1
		if left == 0 then return value, key end
	end
end

if SERVER then
	local R = debug.getregistry()
	local ENTITY = R.Entity

	-- Normal Deploy Speed
	RunConsoleCommand( 'sv_defaultdeployspeed', '1' )

	-- Missing Stuff
	-- From metastruct code
	CreateConVar( 'room_type', '0' )
	scripted_ents.Register( {
		['Base'] = 'base_point',
		['Type'] = 'point'
	}, 'info_ladder' )

	-- Little optimization idea by Billy (used in voicebox)
	-- "for something that really shouldn't be O(n)"
	-- https://i.imgur.com/yPtoNvO.png
	-- https://i.imgur.com/a0lmB9m.png
	do
		local meta = FindMetaTable( 'Player' )
		CUserID = CUserID or meta.UserID
		CSteamID64 = CSteamID64 or meta.SteamID64
		CSteamID = CSteamID or meta.SteamID
		local UserID, SteamID64, SteamID = CUserID, CSteamID64, CSteamID

		function meta:UserID() return self.__UserID or UserID( self ) end
		function meta:SteamID64() return self.__SteamID64 or SteamID64( self ) end
		function meta:SteamID() return self.__SteamID or SteamID( self ) end

		local function Cache( ply )
			ply.__UserID = UserID( ply )
			ply.__SteamID64 = SteamID64( ply )
			ply.__SteamID = SteamID( ply )
		end
		hook.Add( 'PlayerInitialSpawn', addonName .. ' - CacheUserID', Cache, HOOK_MONITOR_HIGH )
		hook.Add( 'PlayerAuthed', addonName .. ' - CacheUserID', Cache, HOOK_MONITOR_HIGH )
	end

	local CEntityGetInternalVariable = ENTITY.GetInternalVariable
	local CEntityGetClass = ENTITY.GetClass

	-- Area portals fix
	do

		local mapIsCleaning = false
		hook.Add( 'PreCleanupMap', addonName .. ' - Area Portal Fix', function() mapIsCleaning = true end )
		hook.Add( 'PostCleanupMap', addonName .. ' - Area Portal Fix', function() mapIsCleaning = false end )

		local doorClasses = {
			['func_door_rotating'] = true,
			['prop_door_rotating'] = true,
			['func_movelinear'] = true,
			['func_door'] = true
		}

		local ents_FindByClass = ents.FindByClass
		hook.Add( 'EntityRemoved', addonName .. ' - Area Portal Fix', function( ent )
			if (mapIsCleaning) then return end
			if ent and ent:IsValid() and doorClasses[ CEntityGetClass(ent) ] then
				local name = ent:GetName()
				if (name ~= '') then
					local portals = ents_FindByClass( 'func_areaportal' )
					local portal = NULL

					for i = 1, #portals do
						portal = portals[i]

						if portal and CEntityGetInternalVariable(portal, 'target' ) == name then
							portal:SetSaveValue( 'target', '' )
							portal:Fire( 'open' )
						end
					end
				end
			end
		end )

	end

	-- Pod network fix by Kefta (code_gs#4197)
	-- Literally garrysmod-issues #2452
	do

		local EFL_NO_THINK_FUNCTION = EFL_NO_THINK_FUNCTION
		local podName = "prop_vehicle_prisoner_pod"
		local CEntityAddEFlags = ENTITY.AddEFlags

		-- Fixes for prop_vehicle_prisoner_pod, worldspawn (and other not Valid but not NULL entities) damage taking (bullets only)
		-- Explosive damage only works if is located in front of prop_vehicle_prisoner_pod (wtf?)
		hook.Add( 'EntityTakeDamage', addonName .. ' - PrisonerFix', function( ent, dmg )
			if not ent or not ent:IsValid() or ent:IsNPC() then return end
			if CEntityGetClass(ent) ~= podName or ent.AcceptDamageForce then return end

			ent:TakePhysicsDamage( dmg )
		end )

		hook.Add( 'OnEntityCreated', addonName .. ' - Pod Fix', function( veh )
			if (CEntityGetClass(veh) ~= podName) then return end
			-- Spawn() starts the thinking again: wait until it is done
			timer.Simple(0, function()
				if veh:IsValid() and not IsValid(veh:GetDriver()) then
					CEntityAddEFlags(veh, EFL_NO_THINK_FUNCTION )
				end
			end)
		end )

		hook.Add( 'PlayerEnteredVehicle', addonName .. ' - Pod Fix', function( _, veh )
			if (CEntityGetClass(veh) == podName) then
				veh:RemoveEFlags( EFL_NO_THINK_FUNCTION )
			end
		end )

		hook.Add( 'PlayerLeaveVehicle', addonName .. ' - Pod Fix', function( _, veh )
			if CEntityGetClass(veh) ~= podName then return end
			hook.Add('Think', veh, function( self )
				-- The pod has to think until the end of the exit animation
				if CEntityGetInternalVariable(self, "m_bExitAnimOn" ) then return end
				hook.Remove( "Think", self )

				if CEntityGetInternalVariable(self, "m_bEnterAnimOn" ) then return end
				CEntityAddEFlags(self, EFL_NO_THINK_FUNCTION )
			end)
		end )
	end

	-- Fix for https://github.com/Facepunch/garrysmod-issues/issues/2447
	-- https://github.com/SuperiorServers/dash/blob/master/lua/dash/extensions/player.lua#L44-L57
	-- The engine moves the player on a copy of its position and writes it back afterwards: a SetPos
	-- made in between, by a hook of the movement, is lost. Do it again at the end of the movement.
	-- Lemni SRCDS and Rusty SRCDS already take care of it.
	if not lemni then
		local CEntitySetPos, GetPos, GetParent, TickCount = ENTITY.SetPos, ENTITY.GetPos, ENTITY.GetParent, engine.TickCount
		local positions, ticks, origins = {}, {}, {}

		FindMetaTable('Player').SetPos = function(ply, pos)
			CEntitySetPos(ply, pos)
			-- Not pos, which is relative to the parent of the player if there is one
			positions[ply], ticks[ply] = GetPos(ply), TickCount()
		end

		-- An older one was not made during this movement, and the player may have moved since
		local function takePosition(ply)
			local pos = positions[ply]
			if not pos then return end

			local isRecent = ticks[ply] == TickCount()
			positions[ply], ticks[ply] = nil, nil
			return isRecent and pos or nil
		end

		hook.Add('FinishMove', addonName .. ' - SetPos Fix', function(ply, mv)
			-- Where the player is now: something else may have moved them since the SetPos
			if takePosition(ply) then mv:SetOrigin(GetPos(ply)) end
			origins[ply] = mv:GetOrigin()
		end)

		-- For a SetPos made by another hook of FinishMove, after the one above
		hook.Add('PlayerPostThink', addonName .. ' - SetPos Fix', function(ply)
			local pos = takePosition(ply)
			-- Only if they are where the movement left them, or this SetPos was not lost: another hook of PlayerPostThink
			-- made it. A player in a vehicle, or with another parent, follows it.
			if pos and GetPos(ply) == origins[ply] and not GetParent(ply):IsValid() then CEntitySetPos(ply, pos) end
		end)

		hook.Add("PlayerDisconnected", addonName .. ' - SetPos Fix', function(ply)
			positions[ply], ticks[ply], origins[ply] = nil, nil, nil
		end)
	end
end

-- Trying to start a new lag compensation session while one is already active!
do
	local playerMeta = FindMetaTable("Player")
	local TickCount = engine.TickCount
	CPlayerLagC = CPlayerLagC or playerMeta.LagCompensation
	local CLagCompensation = CPlayerLagC
	local started = setmetatable({}, { __mode = "k" })
	function playerMeta:LagCompensation(bool)
		if (not bool) then
			started[self] = nil
			CLagCompensation(self, bool)
			return
		end

		-- A session never outlives its tick: if an error skipped the end of the last one, the player
		-- must not stay without lag compensation until they leave
		local tick = TickCount()
		if (started[self] == tick) then return end

		CLagCompensation(self, bool)
		started[self] = tick
	end
end

if (CLIENT) then
	-- https://github.com/Facepunch/garrysmod-issues/issues/3637
	do
		game.oldCleanUpMap = game.oldCleanUpMap or game.CleanUpMap
		local cleanUp = game.oldCleanUpMap
		local ents = {"env_fire", "entityflame", "_firesmoke"}

		function game.CleanUpMap(dontSendToClients, extraFilters, ...)
			local filters = {}
			if (istable(extraFilters)) then
				for i = 1, #extraFilters do filters[i] = extraFilters[i] end
			end
			for i = 1, #ents do filters[#filters + 1] = ents[i] end

			return cleanUp(dontSendToClients, filters, ...)
		end
	end

	-- https://github.com/Facepunch/garrysmod-issues/issues/1091
	do
		cam.oldStartOrthoView = cam.oldStartOrthoView or cam.StartOrthoView
		local startOrtho = cam.oldStartOrthoView
		local camStack = 0

		function cam.StartOrthoView(a, b, c, d)
			camStack = camStack + 1
			startOrtho(a, b, c, d)
		end

		cam.oldEndOrthoView = cam.oldEndOrthoView or cam.EndOrthoView
		local endOrtho = cam.oldEndOrthoView

		function cam.EndOrthoView()
			if (camStack == 0) then
				return
			end

			camStack = camStack - 1
			endOrtho()
		end
	end

	-- Speeding up LocalPlayer
	do
		local ply
		local localPlayer = LocalPlayer

		function LocalPlayer()
			if ply then return ply end

			local current = localPlayer()
			if current and current:IsValid() then ply = current end
			return current
		end
	end

	-- At each frame, the original looks for 5 parts of the face of each player and moves them, even if the player
	-- is silent. Once the mouth is closed, there is nothing to do until they speak.
	hook.Add('PostGamemodeLoaded', addonName .. ' - Silent Players', function()
		local move = GAMEMODE.MouthMoveAnimation
		-- A gamemode may have its own animation
		if not move or move ~= gamemode.Get('base').MouthMoveAnimation then return end

		local isClosed = setmetatable({}, { __mode = 'k' })

		function GAMEMODE:MouthMoveAnimation(ply)
			local isSpeaking = ply:IsSpeaking()
			if isClosed[ply] and not isSpeaking then return end

			isClosed[ply] = not isSpeaking
			return move(self, ply)
		end
	end)

	-- The engine measures a text one character after the other, and most texts are the same at each frame:
	-- keep their sizes
	do
		local ceil, tostring = math.ceil, tostring
		local MAX_TEXTS = 2000
		local widths, heights, count = {}, {}, 0

		local function forgetSizes()
			widths, heights, count = {}, {}, 0
		end

		-- A font can be made again with the same name, and the size of some fonts depends on the resolution
		hook.Add('OnScreenSizeChanged', addonName .. ' - Text Sizes', forgetSizes)

		local CreateFont = surface.CreateFont
		function surface.CreateFont(...)
			forgetSizes()
			return CreateFont(...)
		end

		-- The font must be the current one
		local function getTextSize(text, font)
			local known = widths[font]
			local w = known and known[text]
			if w then return w, heights[font][text] end

			local h
			w, h = surface.GetTextSize(text)

			-- Some texts are never the same, like a timer
			if count == MAX_TEXTS then forgetSizes() end
			if not widths[font] then widths[font], heights[font] = {}, {} end
			widths[font][text], heights[font][text] = w, h
			count = count + 1

			return w, h
		end

		local function setColor(color)
			if color ~= nil then
				surface.SetTextColor(color.r, color.g, color.b, color.a)
			else
				surface.SetTextColor(255, 255, 255, 255)
			end
		end

		function draw.SimpleText(text, font, x, y, color, xalign, yalign)
			text, font, x, y = tostring(text), font or 'DermaDefault', x or 0, y or 0
			surface.SetFont(font)
			local w, h = getTextSize(text, font)

			if xalign == TEXT_ALIGN_CENTER then x = x - w / 2 elseif xalign == TEXT_ALIGN_RIGHT then x = x - w end
			if yalign == TEXT_ALIGN_CENTER then y = y - h / 2 elseif yalign == TEXT_ALIGN_BOTTOM then y = y - h end

			surface.SetTextPos(ceil(x), ceil(y))
			setColor(color)
			surface.DrawText(text)

			return w, h
		end

		-- The original calls draw.SimpleText for each copy of the text, 10 times for an outline of 1 pixel: each one
		-- sets the font and the color again
		local SimpleText, SimpleTextOutlined = draw.SimpleText, draw.SimpleTextOutlined

		function draw.SimpleTextOutlined(text, font, x, y, color, xalign, yalign, outlinewidth, outlinecolor)
			-- An addon draws the text in its own way
			if draw.SimpleText ~= SimpleText then
				return SimpleTextOutlined(text, font, x, y, color, xalign, yalign, outlinewidth, outlinecolor)
			end

			local steps = (outlinewidth * 2) / 3
			if steps < 1 then steps = 1 end

			text, font = tostring(text), font or 'DermaDefault'
			surface.SetFont(font)
			local w, h = getTextSize(text, font)
			local left = xalign == TEXT_ALIGN_CENTER and w / 2 or xalign == TEXT_ALIGN_RIGHT and w or 0
			local top = yalign == TEXT_ALIGN_CENTER and h / 2 or yalign == TEXT_ALIGN_BOTTOM and h or 0

			local SetTextPos, DrawText = surface.SetTextPos, surface.DrawText
			setColor(outlinecolor)
			for _x = -outlinewidth, outlinewidth, steps do
				for _y = -outlinewidth, outlinewidth, steps do
					SetTextPos(ceil(x + _x - left), ceil(y + _y - top))
					DrawText(text)
				end
			end

			setColor(color)
			SetTextPos(ceil(x - left), ceil(y - top))
			DrawText(text)

			return w, h
		end
	end

	-- The original creates a table for each call
	do
		local camStart = cam.Start
		local tab = { type = '3D' }

		function cam.Start3D( pos, ang, fov, x, y, w, h, znear, zfar )
			local hasView = x ~= nil and y ~= nil and w ~= nil and h ~= nil
			local hasDepth = znear ~= nil and zfar ~= nil

			-- Every field is set, or the values of an earlier call would be used again
			tab.origin, tab.angles, tab.fov = pos, ang, fov
			tab.x = hasView and x or nil
			tab.y = hasView and y or nil
			tab.w = hasView and w or nil
			tab.h = hasView and h or nil
			tab.aspect = hasView and w / h or nil
			tab.znear = hasDepth and znear or nil
			tab.zfar = hasDepth and zfar or nil

			return camStart(tab)
		end
	end
end

do
	local isSingle = game.SinglePlayer()
	local isDedicated = game.IsDedicated()
	function game.SinglePlayer() return isSingle end
	function game.IsDedicated() return isDedicated end
end

-- The original sorts with a Lua function, which is called for each comparison
do
	local sort = table.sort

	function SortedPairs(tbl, desc)
		local keys, count = {}, 0
		for key in next, tbl do
			count = count + 1
			keys[count] = key
		end
		sort(keys)

		local i, step = 0, 1
		if desc then i, step = count + 1, -1 end

		return function()
			i = i + step
			local key = keys[i]
			if key ~= nil then return key, tbl[key] end
		end
	end
end
