local Harness = require("../lib/harness")
local expect = require("../lib/expect")

return function(test)
	local function parameter(h)
		return h.loader.require("Parameter")
	end

	-- Registers a RemoteEvent whose callback records every call
	local function registerEvent(h, name: string, info: any?, callbackOverride: any?)
		local remote = h.event(name)
		local calls = {}

		h.handler:RegisterRemoteEvent(remote, callbackOverride or function(player, logId, ...)
			table.insert(calls, { player = player, logId = logId, args = { ... } })
		end, info or {})

		return remote, calls
	end

	test("a valid call runs the callback with player, log index and arguments", function()
		local h = Harness.new()
		local remote, calls = registerEvent(h, "Buy", { Parameters = { parameter(h).String("item") } })
		local player = h.player(1)

		remote.OnServerEvent:Fire(player, "Apple")

		expect.equal(#calls, 1, "callback calls")
		expect.equal(calls[1].player, player, "player")
		expect.equal(type(calls[1].logId), "number", "log index")
		expect.equal(calls[1].args[1], "Apple", "argument")
	end)

	test("a call without problems leaves no log entry", function()
		local h = Harness.new()
		local remote = registerEvent(h, "Buy", { Parameters = { parameter(h).String("item") } })

		remote.OnServerEvent:Fire(h.player(1), "Apple")

		expect.equal(#h.entries(), 0, "stored entries")
	end)

	test("ForceLogging keeps a call without problems, with its details", function()
		local h = Harness.new()
		local remote = registerEvent(h, "ReplicatedStorage.Ban", { ForceLogging = true })

		remote.OnServerEvent:Fire(h.player(42), 7)

		local entries = h.entries()
		expect.equal(#entries, 1, "stored entries")
		expect.equal(entries[1].Sender, 42, "sender")
		expect.equal(entries[1].EventOrigin, "ReplicatedStorage.Ban", "origin")
		expect.equal(entries[1].Type, "RemoteEvent", "type")
		expect.equal(entries[1].GivenParams[1], 7, "given parameters")
	end)

	test("a wrong type is logged as a warning but the callback still runs", function()
		local h = Harness.new()
		local remote, calls = registerEvent(h, "Buy", { Parameters = { parameter(h).String("item") } })

		remote.OnServerEvent:Fire(h.player(1), 123)

		expect.equal(#calls, 1, "callback calls")
		expect.truthy(h.hasMessage("Type mismatch"), "warning")
	end)

	test("too few arguments are logged", function()
		local h = Harness.new()
		local remote = registerEvent(h, "Buy", {
			Parameters = { parameter(h).String("item"), parameter(h).Number("amount") },
		})

		remote.OnServerEvent:Fire(h.player(1), "Apple")

		expect.truthy(h.hasMessage("Paramlist shorter than expected"), "warning")
	end)

	test("too many arguments are logged", function()
		local h = Harness.new()
		local remote = registerEvent(h, "Buy", { Parameters = { parameter(h).String("item") } })

		remote.OnServerEvent:Fire(h.player(1), "Apple", "extra")

		expect.truthy(h.hasMessage("Paramlist larger than expected"), "warning")
	end)

	test("an optional argument can be left out", function()
		local h = Harness.new()
		local P = parameter(h)
		local remote = registerEvent(h, "Buy", { Parameters = { P.String("item"), P.Optional(P.Number("amount")) } })

		remote.OnServerEvent:Fire(h.player(1), "Apple")

		expect.equal(#h.entries(), 0, "stored entries")
	end)

	test("without Parameters nothing is checked", function()
		local h = Harness.new()
		local remote, calls = registerEvent(h, "Anything", {})

		remote.OnServerEvent:Fire(h.player(1), 1, "two", {}, nil)

		expect.equal(#calls, 1, "callback calls")
		expect.equal(#h.entries(), 0, "stored entries")
	end)

	test("strict mode rejects wrong types: no callback, the rejection is logged", function()
		local h = Harness.new()
		local remote, calls = registerEvent(h, "Buy", { Parameters = { parameter(h).String("item") }, Strict = true })

		remote.OnServerEvent:Fire(h.player(1), 123)

		expect.equal(#calls, 0, "callback calls")
		expect.truthy(h.hasMessage("Request rejected by strict mode"), "rejection message")
		expect.equal(#h.entries(), 1, "the entry stays in the log")
	end)

	test("strict mode rejects a wrong number of arguments", function()
		local h = Harness.new()
		local remote, calls = registerEvent(h, "Buy", { Parameters = { parameter(h).String("item") }, Strict = true })

		remote.OnServerEvent:Fire(h.player(1))
		remote.OnServerEvent:Fire(h.player(1), "Apple", "extra")

		expect.equal(#calls, 0, "callback calls")
	end)

	test("strict mode lets valid calls through", function()
		local h = Harness.new()
		local remote, calls = registerEvent(h, "Buy", { Parameters = { parameter(h).String("item") }, Strict = true })

		remote.OnServerEvent:Fire(h.player(1), "Apple")

		expect.equal(#calls, 1, "callback calls")
		expect.equal(#h.entries(), 0, "stored entries")
	end)

	test("strict mode rejects a RemoteFunction call with nil", function()
		local h = Harness.new()
		local remote = h.remoteFunction("Ask")
		local ran = false
		h.handler:RegisterRemoteFunction(remote, function()
			ran = true
			return "answer"
		end, { Parameters = { parameter(h).String("question") }, Strict = true })

		expect.equal(remote.OnServerInvoke(h.player(1), 5), nil, "result")
		expect.equal(ran, false, "callback ran")
		expect.equal(remote.OnServerInvoke(h.player(1), "why"), "answer", "valid call")
	end)

	test("a RemoteFunction returns the callback's value", function()
		local h = Harness.new()
		local remote = h.remoteFunction("Echo")
		h.handler:RegisterRemoteFunction(remote, function(_player, _logId, value)
			return value * 2
		end, {})

		expect.equal(remote.OnServerInvoke(h.player(1), 21), 42, "result")
	end)

	test("middleware runs in order and receives player, log index and arguments", function()
		local h = Harness.new()
		local remote = registerEvent(h, "Buy", {})
		local order, seen = {}, nil

		h.handler:AddMiddleware(remote, function(player, logId, ...)
			table.insert(order, "first")
			seen = { player = player, logId = logId, args = { ... } }
			return true
		end)
		h.handler:AddMiddleware(remote, function()
			table.insert(order, "second")
			return true
		end)

		local player = h.player(1)
		remote.OnServerEvent:Fire(player, "Apple")

		expect.equal(table.concat(order, ","), "first,second", "order")
		expect.equal(seen.player, player, "player")
		expect.equal(type(seen.logId), "number", "log index")
		expect.equal(seen.args[1], "Apple", "argument")
	end)

	test("middleware returning false blocks the call and stops the chain", function()
		local h = Harness.new()
		local remote, calls = registerEvent(h, "Ban", {})
		local secondRan = false

		h.handler:AddMiddleware(remote, function()
			return false
		end)
		h.handler:AddMiddleware(remote, function()
			secondRan = true
			return true
		end)

		remote.OnServerEvent:Fire(h.player(1), 7)

		expect.equal(#calls, 0, "callback calls")
		expect.equal(secondRan, false, "second middleware")
		expect.truthy(h.hasMessage("Request blocked by middleware"), "log message")
	end)

	test("middleware that raises an error blocks the call and logs the error", function()
		local h = Harness.new()
		local remote, calls = registerEvent(h, "Ban", {})

		h.handler:AddMiddleware(remote, function()
			error("policy exploded")
		end)

		remote.OnServerEvent:Fire(h.player(1), 7)

		expect.equal(#calls, 0, "callback calls")
		expect.truthy(h.hasMessage("policy exploded"), "log message")
	end)

	test("middleware messages are kept when the parameters are checked", function()
		local h = Harness.new()
		local remote = registerEvent(h, "Buy", { Parameters = { parameter(h).String("item") } })

		h.handler:AddMiddleware(remote, function(_player, logId)
			h.logger:AddMessage(logId, { Type = "Info", Message = "from middleware" })
			return true
		end)

		remote.OnServerEvent:Fire(h.player(1), 123)

		expect.truthy(h.hasMessage("from middleware"), "middleware message")
		expect.truthy(h.hasMessage("Type mismatch"), "parameter warning")
	end)

	test("removed middleware no longer runs", function()
		local h = Harness.new()
		local remote, calls = registerEvent(h, "Ban", {})
		local function block()
			return false
		end

		h.handler:AddMiddleware(remote, block)
		h.handler:RemoveMiddleware(remote, block)
		remote.OnServerEvent:Fire(h.player(1), 7)

		expect.equal(#calls, 1, "callback calls")
	end)

	test("a callback that raises an error is logged with its message", function()
		local h = Harness.new()
		local remote = registerEvent(h, "Buy", {}, function()
			error("boom")
		end)

		remote.OnServerEvent:Fire(h.player(1))

		expect.truthy(h.hasMessage("Callback execution failed"), "log message")
		expect.truthy(h.hasMessage("boom"), "error text")
	end)

	test("a RemoteFunction callback that raises an error returns nil", function()
		local h = Harness.new()
		local remote = h.remoteFunction("Ask")
		h.handler:RegisterRemoteFunction(remote, function()
			error("boom")
		end, {})

		expect.equal(remote.OnServerInvoke(h.player(1)), nil, "result")
	end)

	-- Regression test for #12: blocked requests used to flood the log
	test("rate limit: callbacks stop after the limit and only the first block is logged", function()
		local h = Harness.new({ RateLimitMaxRequests = 2 })
		local remote, calls = registerEvent(h, "Spam", {})

		for _ = 1, 10 do
			remote.OnServerEvent:Fire(h.player(1))
		end

		expect.equal(#calls, 2, "callback calls")
		expect.equal(#h.entries(), 1, "stored entries")
		expect.truthy(h.hasMessage("Rate limit exceeded"), "log message")
	end)

	test("rate limit: the budget is shared between remotes", function()
		local h = Harness.new({ RateLimitMaxRequests = 2 })
		local first, firstCalls = registerEvent(h, "First", {})
		local second, secondCalls = registerEvent(h, "Second", {})
		local player = h.player(1)

		first.OnServerEvent:Fire(player)
		second.OnServerEvent:Fire(player)
		first.OnServerEvent:Fire(player)

		expect.equal(#firstCalls, 1, "first remote")
		expect.equal(#secondCalls, 1, "second remote")
	end)

	test("rate limit: other players aren't affected", function()
		local h = Harness.new({ RateLimitMaxRequests = 1 })
		local remote, calls = registerEvent(h, "Spam", {})

		remote.OnServerEvent:Fire(h.player(1))
		remote.OnServerEvent:Fire(h.player(1))
		remote.OnServerEvent:Fire(h.player(2))

		expect.equal(#calls, 2, "callback calls")
	end)

	test("rate limit: a new window logs the next block again", function()
		local h = Harness.new({ RateLimitMaxRequests = 1 })
		local remote = registerEvent(h, "Spam", {})
		local player = h.player(1)

		for _ = 1, 5 do
			remote.OnServerEvent:Fire(player)
		end
		h.loader.advanceTime(61)
		for _ = 1, 5 do
			remote.OnServerEvent:Fire(player)
		end

		expect.equal(#h.entries(), 2, "one entry per window")
	end)

	-- Regression test for #15
	test("registering a remote twice raises an error", function()
		local h = Harness.new()
		local event = h.event("Twice")
		local remoteFunction = h.remoteFunction("TwiceFn")

		h.handler:RegisterRemoteEvent(event, function() end, {})
		h.handler:RegisterRemoteFunction(remoteFunction, function() end, {})

		expect.errors(function()
			h.handler:RegisterRemoteEvent(event, function() end, {})
		end, "has already been registered")
		expect.errors(function()
			h.handler:RegisterRemoteFunction(remoteFunction, function() end, {})
		end, "has already been registered")
	end)

	test("after disconnecting, a remote can be registered again", function()
		local h = Harness.new()
		local event = h.event("Again")
		local remoteFunction = h.remoteFunction("AgainFn")

		local disconnectEvent = h.handler:RegisterRemoteEvent(event, function() end, {})
		local disconnectFunction = h.handler:RegisterRemoteFunction(remoteFunction, function() end, {})
		disconnectEvent()
		disconnectFunction()

		h.handler:RegisterRemoteEvent(event, function() end, {})
		h.handler:RegisterRemoteFunction(remoteFunction, function() end, {})
	end)

	test("a disconnected remote no longer runs its callback", function()
		local h = Harness.new()
		local event = h.event("Gone")
		local calls = 0
		local disconnect = h.handler:RegisterRemoteEvent(event, function()
			calls += 1
		end, {})

		event.OnServerEvent:Fire(h.player(1))
		disconnect()
		event.OnServerEvent:Fire(h.player(1))

		expect.equal(calls, 1, "callback calls")
	end)

	test("an UnreliableRemoteEvent works like a RemoteEvent", function()
		local h = Harness.new()
		local remote = h.event("Move", "UnreliableRemoteEvent")
		local calls, middlewareCalls = 0, 0

		h.handler:RegisterRemoteEvent(remote, function()
			calls += 1
		end, { ForceLogging = true })
		h.handler:AddMiddleware(remote, function()
			middlewareCalls += 1
			return true
		end)

		remote.OnServerEvent:Fire(h.player(1), "x")

		expect.equal(calls, 1, "callback calls")
		expect.equal(middlewareCalls, 1, "middleware calls")
		expect.equal(h.entries()[1].Type, "UnreliableRemoteEvent", "log type")
	end)

	-- Regression test for #14
	test("hooks receive the response and log of their player's calls", function()
		local h = Harness.new()
		local remote = h.remoteFunction("Ask")
		h.handler:RegisterRemoteFunction(remote, function()
			return "answer"
		end, { ForceLogging = true })

		local player, other = h.player(1), h.player(2)
		local received = {}
		h.handler:HookToPlayerEvent(remote, player, function(log)
			table.insert(received, log)
		end)

		remote.OnServerInvoke(other)
		remote.OnServerInvoke(player)

		expect.equal(#received, 1, "hook calls")
		expect.equal(received[1].Response, "answer", "response")
		expect.equal(received[1].RemoteLog.Sender, 1, "sender")
		expect.equal(type(received[1].PackageInfo.EstimatedSize), "number", "estimated size")
	end)

	test("hooks stop after being disconnected", function()
		local h = Harness.new()
		local remote = registerEvent(h, "Buy", {})
		local player = h.player(1)
		local fired = 0

		local disconnect = h.handler:HookToPlayerEvent(remote, player, function()
			fired += 1
		end)
		remote.OnServerEvent:Fire(player)
		disconnect()
		remote.OnServerEvent:Fire(player)

		expect.equal(fired, 1, "hook calls")
	end)

	test("a trailing nil counts as an extra argument", function()
		local h = Harness.new()
		local remote = registerEvent(h, "Buy", { Parameters = { parameter(h).String("item") } })

		remote.OnServerEvent:Fire(h.player(1), "Apple", nil)

		expect.truthy(h.hasMessage("Paramlist larger than expected"), "warning")
	end)

	test("an old Disconnect keeps a newer event registration", function()
		local h = Harness.new()
		local remote = h.event("Buy")

		local disconnectOld = h.handler:RegisterRemoteEvent(remote, function() end, {})
		disconnectOld()

		h.handler:RegisterRemoteEvent(remote, function() end, {})
		disconnectOld()

		expect.errors(function()
			h.handler:RegisterRemoteEvent(remote, function() end, {})
		end, "already been registered")
	end)

	test("an old Disconnect keeps a newer function callback", function()
		local h = Harness.new()
		local remote = h.remoteFunction("GetPrice")

		local disconnectOld = h.handler:RegisterRemoteFunction(remote, function()
			return 1
		end, {})
		disconnectOld()

		h.handler:RegisterRemoteFunction(remote, function()
			return 2
		end, {})
		disconnectOld()

		expect.equal(remote.OnServerInvoke(h.player(1)), 2, "response")
	end)
end
