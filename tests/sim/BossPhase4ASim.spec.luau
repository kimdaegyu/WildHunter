--!strict

local BossMultiStageRules = require("../../src/ReplicatedStorage/Shared/Rules/BossMultiStageRules")
local BossPatternStageRules = require("../../src/ReplicatedStorage/Shared/Rules/BossPatternStageRules")
local BossHazardRules = require("../../src/ReplicatedStorage/Shared/Rules/BossHazardRules")
local BossGimmickRules = require("../../src/ReplicatedStorage/Shared/Rules/BossGimmickRules")

local function ctx(overrides: { [string]: any }?): any
	local value = {
		resetSeq = 1,
		castId = 4,
		originX = 0,
		originZ = 0,
		dirX = 0,
		dirZ = 1,
		floorY = 0,
		startServerTime = 0,
		baseDamage = 100,
		arenaRadius = 75,
		arenaCenterX = 0,
		arenaCenterZ = 0,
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

local function player(userId: number, x: number, z: number): any
	return {
		userId = userId,
		prevX = x,
		prevZ = z,
		x = x,
		z = z,
		footY = 0,
	}
end

local function dist(ax: number, az: number, bx: number, bz: number): number
	local dx = ax - bx
	local dz = az - bz
	return math.sqrt(dx * dx + dz * dz)
end

local function rotate(dirX: number, dirZ: number, angle: number): (number, number)
	local c = math.cos(angle)
	local s = math.sin(angle)
	return dirX * c - dirZ * s, dirX * s + dirZ * c
end

return function(t: any)
	local assert = t.assert

	t.test("P023 rotating breath is walkable, wall-safe, cooldown-gated, and non-reaiming", function()
		local plan = mustPlan("P023")
		assert.equal(plan.stages[1].stage.defenseTag, "Blockable")
		local land = plan.stages[2].stage
		assert.truthy(dist(land.originX, land.originZ, 0, 0) <= 55 + 1e-9)
		local hazardSpec = plan.stages[2].spawnsHazardSpec
		local omega = hazardSpec.angularSpeedRadPerSec
		assert.near(omega, (2 * math.pi) / 2.40, 1e-6)
		assert.near(plan.stages[2].stage.hitEndServerTime - plan.stages[2].stage.hitStartServerTime, 2.40, 1e-9)

		local wallPlan = mustPlan("P023", { originX = 0, originZ = 62, dirX = 0, dirZ = 1 })
		local wallLand = wallPlan.stages[2].stage
		assert.truthy(dist(wallLand.originX, wallLand.originZ, 0, 0) <= 55 + 1e-9)

		local ok, world = BossHazardRules.reserveGroup(BossHazardRules.createWorld(1), { hazardSpec })
		assert.truthy(ok)
		local hitStart = hazardSpec.hitStartTime
		local innerHits = 0
		local now = hitStart
		local state = world
		for _ = 1, 50 do
			local nextWorld, hits =
				BossHazardRules.step(state, now, 0.10, { player(1, land.originX, land.originZ + 8) })
			state = nextWorld
			innerHits += #hits
			now += 0.10
		end
		assert.equal(innerHits, 0)

		local standOk, standWorld = BossHazardRules.reserveGroup(BossHazardRules.createWorld(1), { hazardSpec })
		assert.truthy(standOk)
		local hitTimes: { number } = {}
		now = hitStart
		state = standWorld
		for _ = 1, 50 do
			local nextWorld, hits =
				BossHazardRules.step(state, now, 0.10, { player(2, land.originX, land.originZ + 20) })
			state = nextWorld
			if #hits > 0 then
				table.insert(hitTimes, now)
			end
			now += 0.10
		end
		assert.truthy(#hitTimes >= 1)
		for index = 2, #hitTimes do
			assert.truthy(hitTimes[index] - hitTimes[index - 1] >= 0.75 - 1e-9)
		end

		local walkOk, walkWorld = BossHazardRules.reserveGroup(BossHazardRules.createWorld(1), { hazardSpec })
		assert.truthy(walkOk)
		local walkHits = 0
		now = hitStart
		state = walkWorld
		local angle = math.rad(32)
		local radius = 6
		for _ = 1, 25 do
			local rx, rz = rotate(0, 1, angle)
			local sample = player(3, land.originX + rx * radius, land.originZ + rz * radius)
			local nextWorld, hits = BossHazardRules.step(state, now, 0.10, { sample })
			state = nextWorld
			walkHits += #hits
			angle += (16 / radius) * 0.10
			now += 0.10
		end
		assert.equal(walkHits, 0)

		local aimOk, aimWorld = BossHazardRules.reserveGroup(BossHazardRules.createWorld(1), { hazardSpec })
		assert.truthy(aimOk)
		local still = aimWorld
		local moving = aimWorld
		now = hitStart
		for _ = 1, 12 do
			still = BossHazardRules.step(still, now, 0.10, { player(4, land.originX, land.originZ + 18) })
			moving = BossHazardRules.step(moving, now, 0.10, { player(4, land.originX + now, land.originZ - now) })
			now += 0.10
		end
		assert.near(still.hazards[1].sweptAngleRad, moving.hazards[1].sweptAngleRad, 1e-9)
	end)

	t.test("P030 pizza Head/Tail stay safe and groggy break is a single 3.0s window", function()
		local plan = mustPlan("P030")
		local geo = plan.stages[1].stage.geometry
		assert.equal(geo.sliceCount, 12)
		assert.equal(geo.radius, 75)
		-- Left (+90 deg) and Right (-90 deg) slices are safe; front/back are lethal so players must move.
		assert.falsy(BossPatternStageRules.isPointInGeometry(0, 0, 0, 1, 18, 0, geo))
		assert.falsy(BossPatternStageRules.isPointInGeometry(0, 0, 0, 1, -18, 0, geo))
		assert.truthy(BossPatternStageRules.isPointInGeometry(0, 0, 0, 1, 0, 18, geo))
		assert.truthy(BossPatternStageRules.isPointInGeometry(0, 0, 0, 1, 0, -18, geo))
		for _, deg in ipairs({ 60, -60, 120, -120 }) do
			local rad = math.rad(deg)
			local px = 18 * math.sin(rad)
			local pz = 18 * math.cos(rad)
			assert.truthy(BossPatternStageRules.isPointInGeometry(0, 0, 0, 1, px, pz, geo), tostring(deg))
		end

		local groggy =
			BossGimmickRules.createGroggyBreakState(4, plan.groggyBreakThreshold, plan.groggyBreakDurationSec)
		local first = BossGimmickRules.recordGroggyDamage(groggy, plan.groggyBreakThreshold, 0)
		assert.truthy(first.triggeredBreak)
		assert.truthy(first.cancelRemainingStages)
		assert.equal(first.groggyDurationSec, 3.0)
		assert.truthy(first.groggyDurationSec > 2.41)
		local second = BossGimmickRules.recordGroggyDamage(first.nextState, 50, 50)
		assert.falsy(second.triggeredBreak)
	end)

	t.test("P042 poison and P051 flower synergy stay solo/party safe", function()
		local solo = mustPlan("P042", { targetPositions = { { userId = 1, x = 6, z = 6 } } })
		assert.equal(#solo.stages, 1)
		local party = mustPlan("P042", {
			targetPositions = {
				{ userId = 1, x = 4, z = 0 },
				{ userId = 2, x = -4, z = 0 },
				{ userId = 3, x = 0, z = 4 },
				{ userId = 4, x = 0, z = -4 },
			},
		})
		assert.equal(#party.stages, 2)

		local puddleA = solo.stages[1].spawnsHazardSpec
		assert.near(puddleA.expiresAt - puddleA.hitStartTime, 12.0, 1e-9)
		assert.equal(puddleA.persistOnCancel, true)
		assert.equal(puddleA.tickIntervalSec, 0.50)
		assert.equal(puddleA.dedupeGroup, "P042_PoisonTick")

		local overlap = {
			hazardId = 0,
			resetSeq = 1,
			castId = 4,
			groupId = "P042_Poison",
			dedupeGroup = "P042_PoisonTick",
			hitMode = "Periodic",
			defenseTag = "Unblockable",
			geometry = { shape = "Circle", radius = 12 },
			originX = 8,
			originZ = 6,
			dirX = 0,
			dirZ = 1,
			floorY = 0,
			damage = puddleA.damage,
			startTime = puddleA.hitStartTime,
			hitStartTime = puddleA.hitStartTime,
			expiresAt = puddleA.expiresAt,
			tickIntervalSec = 0.50,
			persistOnCancel = true,
		}
		local ok, world = BossHazardRules.reserveGroup(BossHazardRules.createWorld(1), { puddleA, overlap })
		assert.truthy(ok)
		local _, ticks = BossHazardRules.step(world, puddleA.hitStartTime, 0.05, { player(1, 6, 6) })
		assert.equal(#ticks, 1)

		local flowers = BossGimmickRules.resolveFlowerPositions({
			arenaCenterX = 0,
			arenaCenterZ = 0,
			arenaRadius = 75,
			bossX = 0,
			bossZ = 0,
			bossBodyRadius = 6,
			poisonZones = {
				{ x = puddleA.originX, z = puddleA.originZ, radius = 12 },
				{ x = overlap.originX, z = overlap.originZ, radius = 12 },
			},
			count = 1,
			baseAngleRad = math.atan2(1, 0),
		})
		assert.equal(#flowers, 1)
		assert.truthy(dist(flowers[1].x, flowers[1].z, 0, 0) >= 14 - 1e-9)
		assert.truthy(dist(flowers[1].x, flowers[1].z, puddleA.originX, puddleA.originZ) >= 18 - 1e-9)
		assert.truthy(dist(flowers[1].x, flowers[1].z, overlap.originX, overlap.originZ) >= 18 - 1e-9)

		local flower = BossGimmickRules.createCleanseFlower(1, flowers[1].x, flowers[1].z, 50, 30)
		local destroyed = BossGimmickRules.damageCleanseFlower(flower, 50, puddleA.hitStartTime, 1, 4, 0)
		assert.truthy(destroyed.destroyedNow)
		local safe = destroyed.cleanseHazardSpec
		assert.equal(safe.groupId, "P042_Poison")
		assert.equal(safe.geometry.radius, 16)
		local reservedOk, cleansed =
			BossHazardRules.reserveGroup(BossHazardRules.createWorld(1), { puddleA, overlap, safe })
		assert.truthy(reservedOk)
		local _, protectedHits =
			BossHazardRules.step(cleansed, puddleA.hitStartTime, 0.05, { player(1, flowers[1].x, flowers[1].z) })
		assert.equal(#protectedHits, 0)
		local poisonOnlyOk, poisonOnly =
			BossHazardRules.reserveGroup(BossHazardRules.createWorld(1), { puddleA, overlap })
		assert.truthy(poisonOnlyOk)
		local _, nakedHits = BossHazardRules.step(
			poisonOnly,
			puddleA.hitStartTime,
			0.05,
			{ player(1, puddleA.originX, puddleA.originZ) }
		)
		assert.truthy(#nakedHits >= 1)
		if dist(flowers[1].x, flowers[1].z, puddleA.originX, puddleA.originZ) <= 16 then
			local _, overlapSafe = BossHazardRules.step(
				cleansed,
				puddleA.hitStartTime + 0.50,
				0.05,
				{ player(1, puddleA.originX, puddleA.originZ) }
			)
			assert.equal(#overlapSafe, 0)
		end

		local slash = mustPlan("P051", { speedMult = 1.5, poisonZones = { { x = 6, z = 6, radius = 12 } } })
		assert.truthy(slash.stages[1].stage.hitStartServerTime >= 1.73 - 1e-9)
		for index = 2, 4 do
			local gap = slash.stages[index].stage.hitStartServerTime - slash.stages[index - 1].stage.hitStartServerTime
			assert.truthy(gap >= 1.30 - 1e-9)
		end
		local normal = mustPlan("P051")
		assert.truthy(normal.stages[1].stage.hitStartServerTime >= 2.60 - 1e-9)
	end)

	t.test("reserving SafeArea plus attack at 24/24 hazards fails atomically", function()
		local world = BossHazardRules.createWorld(1)
		local fillers = {}
		for i = 1, 24 do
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
		local filledOk, filled = BossHazardRules.reserveGroup(world, fillers)
		assert.truthy(filledOk)
		assert.equal(#filled.hazards, 24)
		local flower = BossGimmickRules.createCleanseFlower(1, 0, 0, 10, 20)
		local destroyed = BossGimmickRules.damageCleanseFlower(flower, 10, 1, 1, 9, 0)
		local attack = {
			hazardId = 0,
			resetSeq = 1,
			castId = 9,
			groupId = "P042_Poison",
			hitMode = "Periodic",
			defenseTag = "Unblockable",
			geometry = { shape = "Circle", radius = 12 },
			originX = 0,
			originZ = 0,
			dirX = 0,
			dirZ = 1,
			floorY = 0,
			damage = 12,
			startTime = 1,
			hitStartTime = 1,
			expiresAt = 13,
			tickIntervalSec = 0.50,
			persistOnCancel = true,
		}
		local ok, unchanged, ids = BossHazardRules.reserveGroup(filled, { destroyed.cleanseHazardSpec, attack })
		assert.falsy(ok)
		assert.equal(#unchanged.hazards, 24)
		assert.equal(#ids, 0)
	end)
end
