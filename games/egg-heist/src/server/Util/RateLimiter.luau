--!strict
-- RateLimiter: per-player token bucket for remote validation.
--   local limiter = RateLimiter.new(5, 1) -- 5 requests per 1 second (burst 5)
--   if not limiter:check(player) then return end

local RateLimiter = {}
RateLimiter.__index = RateLimiter

export type RateLimiter = typeof(setmetatable(
	{} :: { capacity: number, refillPerSecond: number, buckets: { [Player]: { tokens: number, last: number } } },
	RateLimiter
))

function RateLimiter.new(maxRequests: number, perSeconds: number): RateLimiter
	local self = setmetatable({
		capacity = maxRequests,
		refillPerSecond = maxRequests / perSeconds,
		-- weak keys: entries vanish once the Player instance is garbage collected
		buckets = setmetatable({}, { __mode = "k" }) :: any,
	}, RateLimiter)
	return self
end

function RateLimiter.check(self: RateLimiter, player: Player): boolean
	local now = os.clock()
	local bucket = self.buckets[player]
	if not bucket then
		bucket = { tokens = self.capacity, last = now }
		self.buckets[player] = bucket
	end
	bucket.tokens = math.min(self.capacity, bucket.tokens + (now - bucket.last) * self.refillPerSecond)
	bucket.last = now
	if bucket.tokens >= 1 then
		bucket.tokens -= 1
		return true
	end
	return false
end

return RateLimiter
