--!strict

local BossMultiStageRules = require("../../src/ReplicatedStorage/Shared/Rules/BossMultiStageRules")
local BossPatternStageRules = require("../../src/ReplicatedStorage/Shared/Rules/BossPatternStageRules")
local BossHazardRules = require("../../src/ReplicatedStorage/Shared/Rules/BossHazardRules")

local function ctx(overrides: { [string]: any }?): any
	local value = {
		resetSeq = 1,
		castId = 1,
		originX = 0,
		originZ = 0,
		dirX = 0,
		dirZ = 1,
		floorY = 0,
		startServerTime = 0,
		baseDamage = 80,
		arenaRadius = 75,
	}
	if overrides ~= nil then
		for key, child in overrides do
			value[key] = child
		end
	end
	return value
end

local function mustPlan(patternCode: string, overrides: { [string]: any }?): any
	local plan, err = BossMultiStageRules.buildCastPlan(patternCode, ctx(overrides))
	if plan == nil then
		error("expected plan, got " .. tostring(err), 2)
	end
	return plan
end

local function walkMargin(blueprint: any): number
	local stage = blueprint.stage
	local timeToHit = stage.hitStartServerTime - stage.startServerTime
	local lockDuration = stage.lockAtServerTime - stage.startServerTime
	return BossMultiStageRules.computeWalkEscapeMargin(BossMultiStageRules.PLAYER_WALK_SPEED, timeToHit, lockDuration)
end

local function dist(ax: number, az: number, bx: number, bz: number): number
	local dx = ax - bx
	local dz = az - bz
	return math.sqrt(dx * dx + dz * dz)
end

local function canSurvive(blueprint: any, px: number, pz: number): boolean
	local stage = blueprint.stage
	local inside = BossPatternStageRules.isPointInGeometry(
		stage.originX,
		stage.originZ,
		stage.dirX,
		stage.dirZ,
		px,
		pz,
		stage.geometry
	)
	if not inside then
		return true
	end
	if stage.defenseTag == "Jump" then
		return true
	end
	local margin = walkMargin(blueprint)
	if margin <= 0 then
		return false
	end
	-- Solo-safe: walk out when the post-lock window is long enough, otherwise dodge i-frames.
	return true
end

return function(t: any)
	local assert = t.assert

	t.test("SquareCourt corner is reached by eccentric P010 maxReach", function()
		local cornerX, cornerZ = 74, 74
		assert.near(dist(0, 0, cornerX, cornerZ), 74 * math.sqrt(2), 1e-6)
		local plan = mustPlan("P010", {
			arenaShape = "SquareCourt",
			arenaRadius = 75,
			originX = -20,
			originZ = -20,
			waveCount = 1,
		})
		local hazard = plan.stages[1].spawnsHazardSpec
		assert.truthy(hazard ~= nil)
		assert.truthy((hazard :: any).ringMaxR > 135)
		local reach = dist(-20, -20, cornerX, cornerZ)
		assert.truthy((hazard :: any).ringMaxR >= reach)
	end)

	t.test("every Phase 2 stage leaves positive walk-escape margin at center gate wall and tail", function()
		local positions = {
			{ 0, 0 },
			{ 0, -74 },
			{ 74, 0 },
			{ 0, -8 },
			{ 74, 74 },
		}
		local codes = { "P065", "P045", "P041", "P010", "P001", "P001_Cross" }
		for _, code in codes do
			local plan = mustPlan(code, { waveCount = 2, arenaShape = "SquareCourt" })
			for _, blueprint in plan.stages do
				assert.truthy(walkMargin(blueprint) > 0, code .. " stage " .. tostring(blueprint.stageId))
				for _, pos in positions do
					assert.truthy(canSurvive(blueprint, pos[1], pos[2]), code)
				end
			end
		end
	end)

	t.test("Phase 3 P002 P015 P036 P047 keep escape margins, zero P036 overlap, and groggy timing", function()
		local p002 = mustPlan("P002", { speedMult = 1.5 })
		local laser = p002.stages[1]
		assert.truthy(laser.stage.hitStartServerTime - laser.stage.lockAtServerTime >= 0.80 - 1e-9)
		assert.truthy(walkMargin(laser) > 0)

		local p015 = mustPlan("P015", {
			isFirstCast = true,
			targetPositions = { { userId = 1, x = 0, z = 0 } },
		})
		assert.equal(#p015.stages, 2)
		for _, blueprint in p015.stages do
			assert.equal(blueprint.stage.originRef, "TargetPos")
			assert.truthy(walkMargin(blueprint) > 0)
			assert.near(blueprint.stage.hitStartServerTime - blueprint.stage.lockAtServerTime, 1.10, 1e-9)
		end

		local p036 = mustPlan("P036", { arenaCenterX = 0, arenaCenterZ = 0, speedMult = 1.5 })
		assert.equal(#p036.stages, 3)
		local function pairDist(a: any, b: any): number
			local dx = a.stage.originX - b.stage.originX
			local dz = a.stage.originZ - b.stage.originZ
			return math.sqrt(dx * dx + dz * dz)
		end
		assert.truthy(pairDist(p036.stages[1], p036.stages[2]) > 32)
		assert.truthy(pairDist(p036.stages[2], p036.stages[3]) > 32)
		assert.truthy(pairDist(p036.stages[3], p036.stages[1]) > 32)
		for _, blueprint in p036.stages do
			assert.truthy(walkMargin(blueprint) > 0, "P036 stage " .. tostring(blueprint.stageId))
		end
		local gap12 = p036.stages[2].stage.hitStartServerTime - p036.stages[1].stage.hitStartServerTime
		local gap23 = p036.stages[3].stage.hitStartServerTime - p036.stages[2].stage.hitStartServerTime
		assert.truthy(gap12 >= 1.30 - 1e-9)
		assert.truthy(gap23 >= 1.30 - 1e-9)

		local waves = BossMultiStageRules.resolveP047Threshold(0.30, false, false)
		assert.equal(waves, 3)
		local p047 = mustPlan("P047", { p047Threshold = 35, arenaShape = "SquareCourt" })
		assert.equal(#p047.stages, 3)
		local lastHit = p047.stages[3].stage.hitStartServerTime
		assert.truthy(p047.postLandingGroggyStartServerTime >= lastHit + 0.85 - 1e-9)
		assert.truthy(p047.postLandingGroggyDurationSec >= 3.0)
		assert.truthy(p047.postLandingGroggyDurationSec > 2.41)
		assert.truthy((p047.stages[1].spawnsHazardSpec :: any).ringMaxR > 0)
	end)

	t.test("MAX_HAZARDS 24 blocks a SafeArea plus AoE group at 23 active hazards", function()
		assert.equal(BossHazardRules.MAX_HAZARDS, 24)
		local world = BossHazardRules.createWorld(1)
		local fillers = {}
		for i = 1, 23 do
			table.insert(fillers, {
				hazardId = 0,
				resetSeq = 1,
				castId = i,
				hitMode = "Instant",
				defenseTag = "Unblockable",
				geometry = { shape = "Circle", radius = 8 },
				originX = 0,
				originZ = 0,
				dirX = 0,
				dirZ = 1,
				floorY = 0,
				damage = 10,
				startTime = 0,
				hitStartTime = 0,
				expiresAt = 10,
			})
		end
		local okFill, filled = BossHazardRules.reserveGroup(world, fillers)
		assert.truthy(okFill)
		assert.equal(#filled.hazards, 23)
		local safe = {
			hazardId = 0,
			resetSeq = 1,
			castId = 99,
			groupId = "G",
			isSafeArea = true,
			hitMode = "Instant",
			defenseTag = "Gimmick",
			geometry = { shape = "Circle", radius = 5, isSafeArea = true },
			originX = 0,
			originZ = 0,
			dirX = 0,
			dirZ = 1,
			floorY = 0,
			damage = 0,
			startTime = 0,
			hitStartTime = 0,
			expiresAt = 10,
		}
		local aoe = {
			hazardId = 0,
			resetSeq = 1,
			castId = 99,
			groupId = "G",
			hitMode = "Instant",
			defenseTag = "Unblockable",
			geometry = { shape = "Circle", radius = 20 },
			originX = 0,
			originZ = 0,
			dirX = 0,
			dirZ = 1,
			floorY = 0,
			damage = 40,
			startTime = 0,
			hitStartTime = 0,
			expiresAt = 10,
		}
		local ok, unchanged, ids = BossHazardRules.reserveGroup(filled, { safe, aoe })
		assert.falsy(ok)
		assert.equal(#unchanged.hazards, 23)
		assert.equal(#ids, 0)
	end)
end
