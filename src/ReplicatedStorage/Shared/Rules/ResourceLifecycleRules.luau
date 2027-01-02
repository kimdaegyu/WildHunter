--!strict
-- Pure resource ownership: per-slot desired sets, reference counts, and generation tokens.
-- Mutates only the passed State. No engine cache and no async work.

local ResourceLifecycleRules = {}

export type Keys = { [string]: boolean }
export type State = {
	owners: { [string]: Keys },
	refs: { [string]: number },
	generations: { [string]: number },
	serial: number,
}
export type Delta = { acquire: { string }, release: { string }, token: number }

local function copyDesired(desired: Keys): Keys
	local copy: Keys = {}
	if type(desired) ~= "table" then
		return copy
	end
	for key, enabled in desired do
		if type(key) == "string" and key ~= "" and enabled == true then
			copy[key] = true
		end
	end
	return copy
end

local function isEmpty(keys: Keys?): boolean
	return keys == nil or next(keys) == nil
end

local function sortedKeys(keys: { string }): { string }
	table.sort(keys)
	return keys
end

function ResourceLifecycleRules.new(): State
	return {
		owners = {},
		refs = {},
		generations = {},
		serial = 0,
	}
end

function ResourceLifecycleRules.replace(state: State, owner: string, desired: Keys): Delta
	state.serial += 1
	local token = state.serial
	local acquire: { string } = {}
	local release: { string } = {}

	if type(owner) ~= "string" or owner == "" then
		return {
			acquire = acquire,
			release = release,
			token = token,
		}
	end

	local nextKeys = copyDesired(desired)
	local previous = state.owners[owner]

	if previous ~= nil then
		for key in previous do
			if nextKeys[key] ~= true then
				local count = (state.refs[key] or 0) - 1
				if count <= 0 then
					state.refs[key] = nil
					table.insert(release, key)
				else
					state.refs[key] = count
				end
			end
		end
	end

	for key in nextKeys do
		if previous == nil or previous[key] ~= true then
			local count = (state.refs[key] or 0) + 1
			state.refs[key] = count
			if count == 1 then
				table.insert(acquire, key)
			end
		end
	end

	if isEmpty(nextKeys) then
		state.owners[owner] = nil
		state.generations[owner] = nil
	else
		state.owners[owner] = nextKeys
		state.generations[owner] = token
	end

	return {
		acquire = sortedKeys(acquire),
		release = sortedKeys(release),
		token = token,
	}
end

function ResourceLifecycleRules.current(state: State, owner: string, token: number): boolean
	if type(state) ~= "table" or type(owner) ~= "string" or owner == "" then
		return false
	end
	if type(token) ~= "number" then
		return false
	end
	local keys = state.owners[owner]
	if isEmpty(keys) then
		return false
	end
	return state.generations[owner] == token
end

return ResourceLifecycleRules
