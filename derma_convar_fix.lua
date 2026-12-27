if SERVER then return end

-- A slider changes its convar every frame while it is dragged: only send the last value, every 0.5 seconds
local pending = {}

timer.Create("derma_convar_fix", 0.5, 0, function()
	if next(pending) == nil then return end

	-- Emptied first: if a command raises an error, it must not be sent again forever
	local changes = pending
	pending = {}
	for name, value in pairs(changes) do
		RunConsoleCommand(name, value)
	end
end)

function Derma_SetCvar_Safe(name, value)
	-- Still being changed: wait for the final value
	if pending[name] then timer.Adjust("derma_convar_fix", 0.5) end
	pending[name] = tostring(value)
end

function Derma_Install_Convar_Functions(PANEL)
	function PANEL:SetConVar(strConVar)
		self.m_strConVar = strConVar
	end

	function PANEL:ConVarChanged(strNewValue)
		local cvar = self.m_strConVar
		if not cvar or #cvar < 2 then return end
		Derma_SetCvar_Safe(cvar, strNewValue)
	end

	-- Todo: Think only every 0.1 seconds?
	function PANEL:ConVarStringThink()
		local cvar = self.m_strConVar
		if not cvar or #cvar < 2 then return end

		local strValue = GetConVarString(cvar)
		if self.m_strConVarValue == strValue then return end

		self.m_strConVarValue = strValue
		self:SetValue(strValue)
	end

	function PANEL:ConVarNumberThink()
		local cvar = self.m_strConVar
		if not cvar or #cvar < 2 then return end

		local numValue = GetConVarNumber(cvar)
		-- In case the convar is a "nan"
		if numValue ~= numValue then return end
		if self.m_strConVarValue == numValue then return end

		self.m_strConVarValue = numValue
		self:SetValue(numValue)
	end
end
