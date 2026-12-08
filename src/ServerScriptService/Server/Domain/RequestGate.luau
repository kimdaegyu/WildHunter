--!strict
-- Pure per-user remote limiter: payload shape, allow-list, token bucket, and per-action cooldown.
-- Unknown action names are rejected without being stored as cooldown keys.

export type Options = {
	Actions: { [string]: number },
	Capacity: number,
	RefillPerSecond: number,
	MaxActionLength: number,
	Clock: () -> number,
}

type UserState = {
	Tokens: number,
	At: number,
	Last: { [string]: number },
}

local RequestGate = {}
RequestGate.__index = RequestGate

export type RequestGate<K> = typeof(setmetatable(
	{} :: {
		_options: Options,
		_users: { [K]: UserState },
		_userCount: number,
		_rejected: number,
	},
	RequestGate
))

function RequestGate.new<K>(options: Options): RequestGate<K>
	local self = setmetatable({
		_options = options,
		_users = {} :: { [K]: UserState },
		_userCount = 0,
		_rejected = 0,
	}, RequestGate)
	return (self :: any) :: RequestGate<K>
end

function RequestGate.check<K>(self: RequestGate<K>, user: K, action: unknown): (boolean, string?)
	local options = self._options
	local now = options.Clock()
	local state = self._users[user]
	if state == nil then
		state = { Tokens = options.Capacity, At = now, Last = {} }
		self._users[user] = state
		self._userCount += 1
	end
	local refill = (now - state.At) * options.RefillPerSecond
	state.Tokens = math.min(options.Capacity, state.Tokens + math.max(0, refill))
	state.At = now
	if state.Tokens < 1 then
		self._rejected += 1
		return false, "RateLimited"
	end
	state.Tokens -= 1

	if type(action) ~= "string" or #action == 0 or #action > options.MaxActionLength then
		self._rejected += 1
		return false, "BadValue"
	end
	local cooldown = options.Actions[action]
	if cooldown == nil then
		self._rejected += 1
		return false, "BadValue"
	end
	local last = state.Last[action]
	if last ~= nil and now - last < cooldown then
		self._rejected += 1
		return false, "Cooldown"
	end
	state.Last[action] = now
	return true, nil
end

function RequestGate.forget<K>(self: RequestGate<K>, user: K)
	if self._users[user] ~= nil then
		self._users[user] = nil
		self._userCount -= 1
	end
end

function RequestGate.userCount<K>(self: RequestGate<K>): number
	return self._userCount
end

function RequestGate.keyCount<K>(self: RequestGate<K>, user: K): number
	local state = self._users[user]
	if state == nil then
		return 0
	end
	local count = 0
	for _ in state.Last do
		count += 1
	end
	return count
end

function RequestGate.rejected<K>(self: RequestGate<K>): number
	return self._rejected
end

return RequestGate
