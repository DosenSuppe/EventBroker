--[[
	Loads the modules in src/ under Lune.

	The modules are written for Roblox: they require each other with
	`require(script.Parent.Types)` and call `game:GetService(...)`. Lune has
	neither, so every module is loaded with a fake `script` that maps the
	instance tree onto the file system, and a fake `game` with stand-ins for
	the services the modules use.

	Each call to Loader.new() starts with a fresh module cache and fresh
	stand-ins, so tests don't share state.
]]

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local task = require("@lune/task")

-- Roblox data types (Vector3, CFrame, Enum, ...) as globals, like in Roblox.
-- The packet-size dependency uses some of them when it's loaded.
local DATATYPES: { [string]: any } = {}
for name, value in roblox do
	if string.match(name, "^%u") then
		DATATYPES[name] = value
	end
end

-- Instances outside the repo, as Wally installs them next to the package
local ALIASES: { [string]: string } = {
	remotepacketsizecounter = "Packages/_Index/pysephwasntavailable_remotepacketsizecounter@2.4.1/remotepacketsizecounter/src",
}

export type Signal = {
	Connect: (self: Signal, handler: (...any) -> ()) -> { Disconnect: (self: any) -> () },
	Fire: (self: Signal, ...any) -> (),
}

local function newSignal(): Signal
	local handlers = {}
	local signal = {}

	function signal.Connect(_, handler)
		table.insert(handlers, handler)
		return {
			Disconnect = function()
				local index = table.find(handlers, handler)
				if index then
					table.remove(handlers, index)
				end
			end,
		}
	end

	function signal.Fire(_, ...)
		for _, handler in table.clone(handlers) do
			handler(...)
		end
	end

	return signal :: any
end

local Loader = {}

function Loader.new()
	local cache: { [string]: any } = {}
	local guidCount = 0

	-- Stand-ins for the Roblox services the modules use
	local services = {
		Players = { PlayerRemoving = newSignal() },
		HttpService = {
			GenerateGUID = function()
				guidCount += 1
				return `guid-{guidCount}`
			end,
		},
		RunService = {
			IsStudio = function()
				return false
			end,
		},
		TestService = { Message = function() end },
	}

	local game = {
		GetService = function(_, name: string)
			return services[name] or error(`tests/lib/loader: no stand-in for service '{name}'`, 2)
		end,
	}

	-- os.time() can be moved forward by tests (see Loader.advanceTime)
	local timeOffset = 0
	local fakeOs = setmetatable({
		time = function(...)
			return os.time(...) + timeOffset
		end,
	}, { __index = os })

	-- A fake instance: `path` is the file path without extension, e.g. "src/Validator"
	local function node(path: string)
		return setmetatable({ __path = path }, {
			__index = function(_, key: string)
				if key == "Parent" then
					return node(string.match(path, "^(.*)/[^/]+$") or "")
				end
				if ALIASES[key] then
					return node(ALIASES[key])
				end
				return node(if path == "" then key else `{path}/{key}`)
			end,
		})
	end

	local requireModule

	local function load(path: string)
		if cache[path] ~= nil then
			return cache[path]
		end

		local file = if fs.isFile(`{path}.luau`) then `{path}.luau` else `{path}/init.luau`
		if not fs.isFile(file) then
			error(`tests/lib/loader: no module at '{path}'`, 3)
		end

		local environment = table.clone(DATATYPES)
		environment.script = node(path)
		environment.require = requireModule
		environment.game = game
		environment.task = task
		environment.os = fakeOs

		local chunk = luau.load(fs.readFile(file), {
			debugName = file,
			environment = environment,
		})

		local result = chunk()
		cache[path] = result
		return result
	end

	function requireModule(target: any)
		if type(target) == "table" and rawget(target, "__path") then
			return load(rawget(target, "__path"))
		end
		error("tests/lib/loader: modules can only be required through `script`", 2)
	end

	return {
		-- Loads a module from src/, e.g. loader.require("Validator")
		require = function(name: string)
			return load(`src/{name}`)
		end,
		services = services,
		-- Moves os.time() forward, as seen by the loaded modules
		advanceTime = function(seconds: number)
			timeOffset += seconds
		end,
		newSignal = newSignal,
	}
end

return Loader
