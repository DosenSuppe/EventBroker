local Loader = require("../lib/loader")
local expect = require("../lib/expect")

local function setup()
	local loader = Loader.new()
	local hook = loader.require("Hook").New()
	return loader, hook
end

local function fakeRemote(name: string)
	return {
		GetFullName = function()
			return name
		end,
	}
end

local function fakePlayer(userId: number)
	return { UserId = userId }
end

local function dataLog(sender: number, origin: string)
	return { Response = nil, RemoteLog = { Sender = sender, EventOrigin = origin }, PackageInfo = { EstimatedSize = 0 } }
end

return function(test)
	-- Regression test for #14: hooks must match the remote itself, not its name
	test("Fire only reaches hooks for the same remote and player", function()
		local _, hook = setup()
		local remote, otherRemote = fakeRemote("A"), fakeRemote("A") -- same name, different instances
		local player, otherPlayer = fakePlayer(1), fakePlayer(2)
		local fired = 0

		hook:Register(remote, player, function()
			fired += 1
		end)

		hook:Fire(otherRemote, player, dataLog(1, "A"))
		hook:Fire(remote, otherPlayer, dataLog(2, "A"))
		expect.equal(fired, 0, "wrong remote or player")

		hook:Fire(remote, player, dataLog(1, "A"))
		expect.equal(fired, 1, "matching remote and player")
	end)

	test("the hook callback receives the data log", function()
		local _, hook = setup()
		local remote, player = fakeRemote("A"), fakePlayer(1)
		local received

		hook:Register(remote, player, function(log)
			received = log
		end)

		local log = dataLog(1, "A")
		hook:Fire(remote, player, log)

		expect.equal(received, log, "data log")
	end)

	test("several hooks for the same remote and player all fire", function()
		local _, hook = setup()
		local remote, player = fakeRemote("A"), fakePlayer(1)
		local fired = 0

		for _ = 1, 3 do
			hook:Register(remote, player, function()
				fired += 1
			end)
		end

		hook:Fire(remote, player, dataLog(1, "A"))

		expect.equal(fired, 3, "fired hooks")
	end)

	test("the returned function disconnects only that hook", function()
		local _, hook = setup()
		local remote, player = fakeRemote("A"), fakePlayer(1)
		local kept, removed = 0, 0

		hook:Register(remote, player, function()
			kept += 1
		end)
		local disconnect = hook:Register(remote, player, function()
			removed += 1
		end)

		disconnect()
		hook:Fire(remote, player, dataLog(1, "A"))

		expect.equal(kept, 1, "kept hook")
		expect.equal(removed, 0, "disconnected hook")
		expect.equal(hook:GetHookCount(), 1, "hook count")
	end)

	test("disconnecting twice is harmless", function()
		local _, hook = setup()
		local disconnect = hook:Register(fakeRemote("A"), fakePlayer(1), function() end)

		disconnect()
		disconnect()

		expect.equal(hook:GetHookCount(), 0, "hook count")
	end)

	test("RemovePlayerHooks removes only that player's hooks and returns how many", function()
		local _, hook = setup()
		local remote = fakeRemote("A")
		local player, otherPlayer = fakePlayer(1), fakePlayer(2)

		hook:Register(remote, player, function() end)
		hook:Register(fakeRemote("B"), player, function() end)
		hook:Register(remote, otherPlayer, function() end)

		expect.equal(hook:RemovePlayerHooks(player), 2, "removed")
		expect.equal(hook:GetHookCount(), 1, "remaining")
	end)

	-- Regression test for #13: hooks used to keep Player objects after they left
	test("a player's hooks are removed when they leave", function()
		local loader, hook = setup()
		local player = fakePlayer(1)

		hook:Register(fakeRemote("A"), player, function() end)
		hook:Register(fakeRemote("B"), fakePlayer(2), function() end)

		loader.services.Players.PlayerRemoving:Fire(player)

		expect.equal(hook:GetHookCount(), 1, "remaining hooks")
	end)

	test("FireAll matches by sender and remote name", function()
		local _, hook = setup()
		local remote, player = fakeRemote("A"), fakePlayer(1)
		local fired = 0

		hook:Register(remote, player, function()
			fired += 1
		end)

		hook:FireAll(dataLog(2, "A"))
		hook:FireAll(dataLog(1, "B"))
		expect.equal(fired, 0, "wrong sender or remote")

		hook:FireAll(dataLog(1, "A"))
		expect.equal(fired, 1, "matching")
	end)
end
