local Loader = require("../lib/loader")
local expect = require("../lib/expect")

local function setup(maxRequests: number, window: number?)
	local loader = Loader.new()
	local RateLimit = loader.require("RateLimit")
	local limit = RateLimit.New({ RateLimitWindow = window or 60, RateLimitMaxRequests = maxRequests })
	return loader, limit
end

return function(test)
	test("requests up to the limit pass, the next one is blocked", function()
		local _, limit = setup(2)

		expect.equal(limit:CheckRateLimit(1), false, "request 1")
		expect.equal(limit:CheckRateLimit(1), false, "request 2")
		expect.equal(limit:CheckRateLimit(1), true, "request 3")
		expect.equal(limit:CheckRateLimit(1), true, "request 4")
	end)

	test("players are limited independently", function()
		local _, limit = setup(1)

		limit:CheckRateLimit(1)
		expect.equal(limit:CheckRateLimit(1), true, "player 1 over the limit")
		expect.equal(limit:CheckRateLimit(2), false, "player 2 untouched")
	end)

	test("a new window starts after RateLimitWindow seconds", function()
		local loader, limit = setup(1, 60)

		limit:CheckRateLimit(1)
		expect.equal(limit:CheckRateLimit(1), true, "blocked inside the window")

		loader.advanceTime(59)
		expect.equal(limit:CheckRateLimit(1), true, "still blocked after 59s")

		loader.advanceTime(1)
		expect.equal(limit:CheckRateLimit(1), false, "allowed after 60s")
	end)

	test("GetPlayerRateLimitStats counts requests in the current window", function()
		local _, limit = setup(10)

		limit:CheckRateLimit(1)
		limit:CheckRateLimit(1)
		limit:CheckRateLimit(1)

		expect.equal(limit:GetPlayerRateLimitStats(1).count, 3, "count")
	end)

	test("GetPlayerRateLimitStats gives a fresh entry to unknown players", function()
		local _, limit = setup(10)

		expect.equal(limit:GetPlayerRateLimitStats(99).count, 1, "count")
		expect.equal(limit.playerRateLimits[99], nil, "nothing is stored for it")
	end)

	test("GetRateLimitStats counts players that are currently limited", function()
		local loader, limit = setup(1)

		limit:CheckRateLimit(1)
		limit:CheckRateLimit(1) -- limited
		limit:CheckRateLimit(2) -- within the limit

		expect.equal(limit:GetRateLimitStats().rateLimitedUsers, 1, "limited now")

		loader.advanceTime(61)
		expect.equal(limit:GetRateLimitStats().rateLimitedUsers, 0, "after the window")
	end)

	-- Regression test for #4: entries used to stay in memory after a player left
	test("a player's entry is removed when they leave", function()
		local loader, limit = setup(5)

		limit:CheckRateLimit(1)
		limit:CheckRateLimit(2)
		loader.services.Players.PlayerRemoving:Fire({ UserId = 1 })

		expect.equal(limit.playerRateLimits[1], nil, "player 1")
		expect.truthy(limit.playerRateLimits[2], "player 2 is kept")
	end)

	test("a player who rejoins starts with a fresh budget", function()
		local loader, limit = setup(1)

		limit:CheckRateLimit(1)
		expect.equal(limit:CheckRateLimit(1), true, "limited")

		loader.services.Players.PlayerRemoving:Fire({ UserId = 1 })
		expect.equal(limit:CheckRateLimit(1), false, "allowed again")
	end)
end
