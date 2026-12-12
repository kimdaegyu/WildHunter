--!strict

local SoundVoiceBudget = require("../../src/ReplicatedStorage/Shared/Util/SoundVoiceBudget")

local function voice(rowId: number, priority: number, startedAt: number)
	return {
		RowId = rowId,
		Priority = priority,
		StartedAt = startedAt,
	}
end

local function copyVoices(active)
	local copy = {}
	for _, entry in active do
		table.insert(copy, voice(entry.RowId, entry.Priority, entry.StartedAt))
	end
	return copy
end

return function(t: any)
	local assert = t.assert

	t.test("allowCooldown opens immediately and rejects non-finite clocks", function()
		assert.equal(SoundVoiceBudget.allowCooldown(0 / 0, 10, 0), true)
		assert.equal(SoundVoiceBudget.allowCooldown(math.huge, 0 / 0, -1), true)
		assert.equal(SoundVoiceBudget.allowCooldown(0 / 0, 10, 1), false)
		assert.equal(SoundVoiceBudget.allowCooldown(math.huge, 10, 1), false)
		assert.equal(SoundVoiceBudget.allowCooldown(0, math.huge, 1), false)
		assert.equal(SoundVoiceBudget.allowCooldown(0, 10, math.huge), false)
		assert.equal(SoundVoiceBudget.allowCooldown(6, 10, 4), true)
		assert.equal(SoundVoiceBudget.allowCooldown(6.1, 10, 4), false)
		assert.equal(SoundVoiceBudget.allowCooldown(0, 10, 4), true)
		assert.equal(SoundVoiceBudget.allowCooldown(nil, 10, 0.1), true)
		assert.equal(SoundVoiceBudget.allowCooldown(nil, 0 / 0, 0.1), false)
		assert.equal(SoundVoiceBudget.allowCooldown(nil, 10, math.huge), false)
		assert.equal(SoundVoiceBudget.allowCooldown(-math.huge, 10, 0.1), false)
	end)

	t.test("isCurrentGeneration compares the captured token", function()
		assert.equal(SoundVoiceBudget.isCurrentGeneration(4, 4), true)
		assert.equal(SoundVoiceBudget.isCurrentGeneration(4, 5), false)
		assert.equal(SoundVoiceBudget.isCurrentGeneration(0 / 0, 0 / 0), false)
	end)

	t.test("pickPlayable prefers a live row and falls back once", function()
		local preferred = { Id = 1, AssetId = "rbxassetid://hit" }
		local common = { Id = 2, AssetId = "rbxassetid://common" }
		local sameAsset = { Id = 9, AssetId = "rbxassetid://hit" }
		local sameId = { Id = 1, AssetId = "rbxassetid://other" }
		local failed = {
			["rbxassetid://hit"] = true,
		}

		local picked = SoundVoiceBudget.pickPlayable(preferred, common, {})
		assert.equal(picked, preferred)

		local fallback = SoundVoiceBudget.pickPlayable(preferred, common, failed)
		assert.equal(fallback, common)

		assert.equal(SoundVoiceBudget.pickPlayable(preferred, sameAsset, failed), nil)
		assert.equal(SoundVoiceBudget.pickPlayable(preferred, sameId, failed), nil)
		assert.equal(
			SoundVoiceBudget.pickPlayable(preferred, common, {
				["rbxassetid://hit"] = true,
				["rbxassetid://common"] = true,
			}),
			nil
		)
		assert.equal(SoundVoiceBudget.pickPlayable(nil, common, {}), common)
		assert.equal(SoundVoiceBudget.pickPlayable({ Id = 1, AssetId = "" }, common, {}), common)
		assert.equal(SoundVoiceBudget.pickPlayable(preferred, { Id = 2, AssetId = "" }, failed), nil)
		assert.equal(failed["rbxassetid://hit"], true)
	end)

	t.test("admit plays under the caps and does not mutate the active list", function()
		local active = { voice(1, 10, 1) }
		local before = copyVoices(active)
		local result = SoundVoiceBudget.admit(active, voice(2, 10, 2), 4, 3, false)
		assert.equal(result.Action, "play")
		assert.equal(result.VictimIndex, nil)
		assert.deepEqual(active, before)
	end)

	t.test("admit steals the oldest voice in a full row", function()
		local active = {
			voice(4, 1, 5),
			voice(4, 99, 1),
			voice(9, 1, 0),
		}
		local result = SoundVoiceBudget.admit(active, voice(4, 50, 8), 8, 2, nil)
		assert.equal(result.Action, "steal")
		assert.equal(result.VictimIndex, 2)
	end)

	t.test("priorityRowCap drops when every row voice outranks the request", function()
		local active = {
			voice(4, 80, 1),
			voice(4, 90, 2),
		}
		local result = SoundVoiceBudget.admit(active, voice(4, 10, 3), 8, 2, true)
		assert.equal(result.Action, "drop")
		assert.equal(result.VictimIndex, nil)
	end)

	t.test("priorityRowCap steals the lowest priority then the oldest", function()
		local active = {
			voice(4, 10, 4),
			voice(4, 10, 1),
			voice(4, 3, 9),
		}
		local tied = SoundVoiceBudget.admit(active, voice(4, 10, 12), 8, 3, true)
		assert.equal(tied.Action, "steal")
		assert.equal(tied.VictimIndex, 3)

		local oldestTie = {
			voice(4, 10, 4),
			voice(4, 10, 1),
		}
		local byAge = SoundVoiceBudget.admit(oldestTie, voice(4, 10, 6), 8, 2, true)
		assert.equal(byAge.Action, "steal")
		assert.equal(byAge.VictimIndex, 2)
	end)

	t.test("admit steals the global lowest priority voice or drops", function()
		local active = {
			voice(1, 40, 3),
			voice(2, 10, 8),
			voice(3, 10, 2),
		}
		local stolen = SoundVoiceBudget.admit(active, voice(9, 20, 9), 3, 3, false)
		assert.equal(stolen.Action, "steal")
		assert.equal(stolen.VictimIndex, 3)

		local crowded = {
			voice(1, 50, 1),
			voice(2, 60, 2),
		}
		local dropped = SoundVoiceBudget.admit(crowded, voice(3, 10, 3), 2, 3, false)
		assert.equal(dropped.Action, "drop")
		assert.equal(dropped.VictimIndex, nil)
	end)

	t.test("admit drops when either cap is non-positive or non-finite", function()
		local active = { voice(1, 1, 1) }
		local before = copyVoices(active)
		local request = voice(1, 5, 2)
		for _, caps in { { 0, 3 }, { 4, 0 }, { -1, 3 }, { 4, -math.huge }, { 0 / 0, 3 }, { 4, math.huge } } do
			local result = SoundVoiceBudget.admit(active, request, caps[1], caps[2], true)
			assert.equal(result.Action, "drop")
			assert.equal(result.VictimIndex, nil)
		end
		assert.deepEqual(active, before)
	end)
end
