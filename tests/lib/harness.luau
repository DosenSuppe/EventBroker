--[[
	Wires the real Logger, Validator, RateLimit, Hook and RemoteHandler together
	the way src/init.luau does, with fake remotes and players, so tests can run
	whole requests through the pipeline without Roblox.

	local h = Harness.new({ RateLimitMaxRequests = 2 })
	local remote = h.event("ReplicatedStorage.Buy")
	h.handler:RegisterRemoteEvent(remote, callback, { Parameters = ... })
	remote.OnServerEvent:Fire(h.player(1), "arg")
]]

local Loader = require("./loader")

local Harness = {}

function Harness.new(configOverrides: { [string]: any }?)
	local loader = Loader.new()

	local config: { [string]: any } = {
		_maxLogCount = 100,
		DebuggingMode = false,
		RateLimitWindow = 60,
		RateLimitMaxRequests = 100,
	}
	for key, value in configOverrides or {} do
		config[key] = value
	end

	local logger = loader.require("Logger").New(config)
	local validator = loader.require("Validator").New(logger)
	local rateLimit = loader.require("RateLimit").New(config)
	local hook = loader.require("Hook").New()
	local handler = loader.require("RemoteHandler").New(logger, validator, rateLimit, hook)

	local harness = {
		loader = loader,
		config = config,
		logger = logger,
		validator = validator,
		rateLimit = rateLimit,
		hook = hook,
		handler = handler,
	}

	function harness.player(userId: number)
		return { UserId = userId, Name = `Player{userId}` }
	end

	-- A RemoteEvent (or UnreliableRemoteEvent): fire it with remote.OnServerEvent:Fire(player, ...)
	function harness.event(fullName: string, className: string?)
		return {
			ClassName = className or "RemoteEvent",
			OnServerEvent = loader.newSignal(),
			GetFullName = function()
				return fullName
			end,
		}
	end

	-- A RemoteFunction: invoke it with remote.OnServerInvoke(player, ...)
	function harness.remoteFunction(fullName: string)
		return {
			ClassName = "RemoteFunction",
			OnServerInvoke = nil :: any,
			GetFullName = function()
				return fullName
			end,
		}
	end

	-- The stored log entries, oldest slot first
	function harness.entries(): { any }
		local found = {}
		for index = 1, config._maxLogCount do
			local entry = logger.LogHistory[index]
			if entry then
				table.insert(found, entry)
			end
		end
		return found
	end

	-- The message texts of one log entry
	function harness.messages(entry: any): { string }
		local texts = {}
		for _, message in entry.EventLogs do
			table.insert(texts, message.Message)
		end
		return texts
	end

	-- True if any stored entry has a message containing `text`
	function harness.hasMessage(text: string): boolean
		for _, entry in harness.entries() do
			for _, message in harness.messages(entry) do
				if string.find(message, text, 1, true) then
					return true
				end
			end
		end
		return false
	end

	return harness
end

return Harness
