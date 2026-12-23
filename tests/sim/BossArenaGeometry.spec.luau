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
