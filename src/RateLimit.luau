--!strict

local RateLimit = {}
RateLimit.__index = RateLimit

type PlayerRateLimit = { count: number, resetTime: number }

export type RateLimit = {
	config: any,
	playerRateLimits: { [number]: PlayerRateLimit },
} & typeof(RateLimit)

RateLimit.New = function(config: any): RateLimit
	local ratelimit = setmetatable(
		{
			config = config,
			playerRateLimits = {},
		} :: RateLimit,
		RateLimit
	)

	game:GetService("Players").PlayerRemoving:Connect(function(pPlayer)
		ratelimit.playerRateLimits[pPlayer.UserId] = nil
	end)

	return ratelimit
end

function RateLimit.CheckRateLimit(self: RateLimit, pUserId: number): boolean
	local currentTime = os.time()
	local playerLimit = self.playerRateLimits[pUserId]

	if not playerLimit or currentTime >= playerLimit.resetTime then
		self.playerRateLimits[pUserId] = {
			count = 1,
			resetTime = currentTime + self.config.RateLimitWindow,
		}
		return false
	end

	playerLimit.count += 1

	if playerLimit.count > self.config.RateLimitMaxRequests then
		return true
	end

	return false
end

function RateLimit.GetPlayerRateLimitStats(self: RateLimit, pUserId: number): PlayerRateLimit
	return self.playerRateLimits[pUserId] or {
		count = 1,
		resetTime = os.time() + self.config.RateLimitWindow,
	}
end

function RateLimit.GetRateLimitStats(self: RateLimit): { rateLimitedUsers: number }
	local stats = { rateLimitedUsers = 0 }
	local currentTime = os.time()

	for _, limit in self.playerRateLimits do
		if currentTime < limit.resetTime and limit.count > self.config.RateLimitMaxRequests then
			stats.rateLimitedUsers += 1
		end
	end

	return stats
end

return RateLimit
