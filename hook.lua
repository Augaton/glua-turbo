local debug_getinfo = debug.getinfo
local isstring = isstring
local isfunction = isfunction
local IsValid = IsValid
local next = next
local CompileString = CompileString
local concat = table.concat

local hook_callbacks = {} -- event -> list of functions to call
local hook_index = {} -- event -> id -> position in the list
local hook_free = {} -- event -> positions left by removed hooks
local hook_table = {} -- event -> id -> function, as given to hook.Add
local hook_compiled = {} -- event -> function made for the length of its list

local function EMPTY() end

-- Do not change it: the hooks are called from the lists
local function GetTable()
	return hook_table
end

-- hook.Exists("HUDPaint", "test")
local function Exists(name, id)
	local index = hook_index[name]
	return index ~= nil and index[id] ~= nil
end

-- hook.HasHook("HUDPaint")
local function HasHook(event_name)
	local index = hook_index[event_name]
	return index ~= nil and next(index) ~= nil
end

-- hook.GetHook("HUDPaint", "test")
local function GetHook(name, uniq) -- @return function
	local hooks = hook_table[name]
	return hooks and hooks[uniq]
end

-- LuaJIT does not compile well one loop that calls many different hooks, so an event with several
-- positions in its list gets a function of its own, without a loop. It is made at the first call:
-- calling the hooks through a loop before that could leave events 5 to 10 times slower until the
-- server restarted. The hooks are read from the list, so they can still be replaced or removed.
local function Compile(name, callbacks)
	local source = { "local callbacks, name = ... return function(gm, ...)" }
	for i = #callbacks, 1, -1 do
		source[#source + 1] = "do local a, b, c, d, e, f = callbacks[" .. i .. "](...) if a ~= nil then return a, b, c, d, e, f end end"
	end
	source[#source + 1] = "local callback = gm and gm[name] if callback then return callback(gm, ...) end end"

	return CompileString(concat(source, "\n"), "hook." .. tostring(name))(callbacks, name)
end

local function Call(name, gm, ...)
	local callbacks = hook_callbacks[name]

	if callbacks ~= nil then
		if #callbacks > 1 then
			local compiled = hook_compiled[name]
			if not compiled then
				compiled = Compile(name, callbacks)
				hook_compiled[name] = compiled
			end
			return compiled(gm, ...)
		end

		local a, b, c, d, e, f = callbacks[1](...)
		if a ~= nil then return a, b, c, d, e, f end
	end

	if not gm then return end

	local callback = gm[name]
	if not callback then return end

	return callback(gm, ...)
end

local function Run(name, ...)
	-- Not the local function: addons may replace hook.Call
	return hook.Call(name, GAMEMODE, ...)
end

local function Remove(name, id)
	local indexes = hook_index[name]
	local index = indexes and indexes[id]
	if not index then return end

	-- The others keep their position, or a call in progress would skip or repeat one of them
	hook_callbacks[name][index] = EMPTY
	indexes[id] = nil
	hook_table[name][id] = nil

	local free = hook_free[name]
	free[#free + 1] = index
end

local function Add(name, id, callback)
	if isfunction(id) then
		callback = id
		id = debug_getinfo(callback, "S").short_src
	end

	if not callback then return end
	if hook_callbacks[name] == nil then
		hook_callbacks[name] = {}
		hook_index[name] = {}
		hook_free[name] = {}
		hook_table[name] = {}
	end

	local callbacks = hook_callbacks[name]
	local indexes = hook_index[name]
	hook_table[name][id] = callback

	if not isstring(id) then
		local orig = callback
		callback = function(...)
			if IsValid(id) then return orig(id, ...) end
			Remove(name, id)
		end
	end

	local index = indexes[id]
	if not index then
		local free = hook_free[name]
		index = free[#free]
		if index then
			free[#free] = nil
		else
			index = #callbacks + 1
			hook_compiled[name] = nil
		end
	end

	callbacks[index] = callback
	indexes[id] = index
end

hook = setmetatable({
	Remove = Remove, GetTable = GetTable, Exists = Exists, HasHook = HasHook,
	Add = Add, Call = Call, GetHook = GetHook, Run = Run
}, { __call = function(self, ...) return self.Add(...) end })
