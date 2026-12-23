--!strict

local BossHazardRules = require("../../src/ReplicatedStorage/Shared/Rules/BossHazardRules")

local function circleHazard(overrides: { [string]: any }?): any
	local spec = {
		hazardId = 0,
		resetSeq = 1,
		castId = 1,
		hitMode = "Instant",
		defenseTag = "Unblockable",
		geometry = { shape = "Circle", radius = 8 },
		originX = 0,
		originZ = 0,
		dirX = 0,
		dirZ = 1,
		floorY = 0,
		damage = 20,
		startTime = 0,
		hitStartTime = 1,
		expiresAt = 1.2,
	}
	if overrides ~= nil then
		for key, value in overrides do
			spec[key] = value
		end
	end
	return spec
end

local function player(userId: number, x: number, z: number, footY: number?): any
	return {
		userId = userId,
		prevX = x,
		prevZ = z,
		x = x,
		z = z,
		footY = footY or 0,
	}
end

return function(t: any)
	local assert = t.assert

	t.test("Instant fires once at hitStart and then expires", function()
		local world = BossHazardRules.createWorld(1)
		local ok, reserved = BossHazardRules.reserveGroup(world, { circleHazard() })
		assert.truthy(ok)
		local before, early = BossHazardRules.step(reserved, 0.5, 0.05, { player(1, 0, 0) })
		assert.equal(#early, 0)
		local firedWorld, hits = BossHazardRules.step(before, 1, 0.05, { player(1, 0, 0) })
		assert.equal(#hits, 1)
		assert.equal(hits[1].userId, 1)
		assert.equal(hits[1].damage, 20)
		local _, again = BossHazardRules.step(firedWorld, 1.05, 0.05, { player(1, 0, 0) })
		assert.equal(#again, 0)
		local expired = BossHazardRules.step(firedWorld, 1.2, 0.05, { player(1, 0, 0) })
		assert.equal(#expired.hazards, 0)
	end)

	t.test("Swept ExpandingJumpRing hits a runner once and misses a jump", function()
		local world = BossHazardRules.createWorld(1)
		local spec = circleHazard({
			hitMode = "Swept",
			geometry = { shape = "ExpandingJumpRing", radius = 4, ringThickness = 4.5, waveHeight = 4 },
			hitStartTime = 0,
			expiresAt = 2,
			ringStartR = 4,
			ringSpeed = 20,
			ringMaxR = 30,
			damage = 15,
		})
		local ok, reserved = BossHazardRules.reserveGroup(world, { spec })
		assert.truthy(ok)
		local runner = {
			userId = 2,
			prevX = 0,
			prevZ = 20,
			x = 0,
			z = 14,
			footY = 0,
		}
		local after = reserved
		local hits = {}
		local now = 0.1
		for _ = 1, 12 do
			local nextWorld, stepHits = BossHazardRules.step(after, now, 0.1, { runner })
			after = nextWorld
			if #stepHits > 0 then
				hits = stepHits
				break
			end
			now += 0.1
		end
		assert.equal(#hits, 1)
		local _, again = BossHazardRules.step(after, now + 0.1, 0.1, { runner })
		assert.equal(#again, 0)

		local jumpWorldOk, jumpWorld = BossHazardRules.reserveGroup(BossHazardRules.createWorld(1), { spec })
		assert.truthy(jumpWorldOk)
		local jumper = {
			userId = 3,
			prevX = 0,
			prevZ = 20,
			x = 0,
			z = 14,
			footY = 4,
		}
		local jumpHitsTotal = 0
		local jumpNow = 0.1
		local jumpState = jumpWorld
		for _ = 1, 12 do
			local nextWorld, jumpHits = BossHazardRules.step(jumpState, jumpNow, 0.1, { jumper })
			jumpState = nextWorld
			jumpHitsTotal += #jumpHits
			jumpNow += 0.1
		end
		assert.equal(jumpHitsTotal, 0)
	end)

	t.test("Periodic ticks on interval and SafeArea protects the paired group", function()
		local world = BossHazardRules.createWorld(1)
		local safe = circleHazard({
			isSafeArea = true,
			groupId = "P014",
			geometry = { shape = "Circle", radius = 4, isSafeArea = true },
			hitStartTime = 0,
			expiresAt = 3,
			damage = 0,
		})
		local pulse = circleHazard({
			groupId = "P014",
			hitMode = "Periodic",
			tickIntervalSec = 0.5,
			geometry = { shape = "Circle", radius = 20 },
			hitStartTime = 0,
			expiresAt = 3,
			damage = 12,
		})
		local ok, reserved = BossHazardRules.reserveGroup(world, { pulse, safe })
		assert.truthy(ok)
		assert.truthy(reserved.hazards[1].isSafeArea == true)
		local afterFirst, firstHits = BossHazardRules.step(reserved, 0, 0.05, { player(1, 0, 0), player(2, 10, 0) })
		assert.equal(#firstHits, 1)
		assert.equal(firstHits[1].userId, 2)
		local _, midHits = BossHazardRules.step(afterFirst, 0.2, 0.05, { player(2, 10, 0) })
		assert.equal(#midHits, 0)
		local _, secondHits = BossHazardRules.step(afterFirst, 0.5, 0.05, { player(2, 10, 0) })
		assert.equal(#secondHits, 1)
	end)

	t.test("same-tick dedupeGroup keeps the highest damage for one user", function()
		local world = BossHazardRules.createWorld(1)
		local a = circleHazard({
			dedupeGroup = "P015_Drop",
			damage = 10,
			hitStartTime = 0,
			expiresAt = 1,
		})
		local b = circleHazard({
			dedupeGroup = "P015_Drop",
			damage = 18,
			hitStartTime = 0,
			expiresAt = 1,
			originX = 1,
		})
		local ok, reserved = BossHazardRules.reserveGroup(world, { a, b })
		assert.truthy(ok)
		local _, hits = BossHazardRules.step(reserved, 0, 0.05, { player(9, 0, 0) })
		assert.equal(#hits, 1)
		assert.equal(hits[1].damage, 18)
	end)

	t.test("reserveGroup is atomic at MAX_HAZARDS and never places AoE without SafeArea", function()
		assert.equal(BossHazardRules.MAX_HAZARDS, 24)
		local world = BossHazardRules.createWorld(1)
		local fillers = {}
		for i = 1, 23 do
			table.insert(fillers, circleHazard({ castId = i, hitStartTime = 0, expiresAt = 10 }))
		end
		local okFill, filled = BossHazardRules.reserveGroup(world, fillers)
		assert.truthy(okFill)
		assert.equal(#filled.hazards, 23)
		local safe = circleHazard({
			isSafeArea = true,
			groupId = "G",
			geometry = { shape = "Circle", radius = 5, isSafeArea = true },
		})
		local aoe = circleHazard({
			groupId = "G",
			geometry = { shape = "Circle", radius = 20 },
		})
		local ok, unchanged, ids = BossHazardRules.reserveGroup(filled, { safe, aoe })
		assert.falsy(ok)
		assert.equal(#unchanged.hazards, 23)
		assert.equal(#ids, 0)
	end)

	t.test("cancelUnfired keeps persistOnCancel residuals and resetForEncounter clears all", function()
		local world = BossHazardRules.createWorld(4)
		local pending = circleHazard({ castId = 8, hitStartTime = 5, expiresAt = 6 })
		local activeBeam = circleHazard({
			castId = 8,
			hitMode = "Periodic",
			tickIntervalSec = 0.5,
			persistOnCancel = false,
			hitStartTime = 0,
			expiresAt = 10,
			fired = true,
		})
		local poison = circleHazard({
			castId = 8,
			hitMode = "Periodic",
			tickIntervalSec = 0.5,
			persistOnCancel = true,
			hitStartTime = 0,
			expiresAt = 10,
			fired = true,
		})
		local other = circleHazard({ castId = 9, hitStartTime = 5, expiresAt = 6 })
		local ok, reserved = BossHazardRules.reserveGroup(world, { pending, activeBeam, poison, other })
		assert.truthy(ok)
		local cancelled = BossHazardRules.cancelUnfired(reserved, 8)
		assert.equal(#cancelled.hazards, 2)
		local sawPoison = false
		local sawOther = false
		for _, hazard in cancelled.hazards do
			if hazard.persistOnCancel == true then
				sawPoison = true
			end
			if hazard.castId == 9 then
				sawOther = true
			end
		end
		assert.truthy(sawPoison)
		assert.truthy(sawOther)
		local reset = BossHazardRules.resetForEncounter(cancelled, 5)
		assert.equal(reset.resetSeq, 5)
		assert.equal(#reset.hazards, 0)
	end)

	t.test("copyGeometry preserves invertHit danger fields on reserved hazards", function()
		local world = BossHazardRules.createWorld(1)
		local spec = circleHazard({
			geometry = {
				shape = "Circle",
				radius = 8,
				invertHit = true,
				dangerOriginX = 1,
				dangerOriginZ = 2,
				dangerRadius = 40,
			},
		})
		local ok, reserved = BossHazardRules.reserveGroup(world, { spec })
		assert.truthy(ok)
		local geo = reserved.hazards[1].geometry
		assert.equal(geo.invertHit, true)
		assert.equal(geo.dangerOriginX, 1)
		assert.equal(geo.dangerOriginZ, 2)
		assert.equal(geo.dangerRadius, 40)
	end)

	t.test("Swept rotating Cone hits CW/CCW, respects inner band, cooldown, SafeArea, and 2pi clamp", function()
		local omega = (2 * math.pi) / 4.80
		local function breath(overrides: { [string]: any }?): any
			local spec = circleHazard({
				hitMode = "Swept",
				geometry = { shape = "Cone", radius = 34, halfAngleDeg = 22 },
				hitStartTime = 0,
				expiresAt = 6,
				damage = 18,
				angularSpeedRadPerSec = omega,
				sweepDir = 1,
				innerSafeRadius = 10,
				hitCooldownSec = 0.75,
			})
			if overrides ~= nil then
				for key, value in overrides do
					spec[key] = value
				end
			end
			return spec
		end

		local ok, reserved = BossHazardRules.reserveGroup(BossHazardRules.createWorld(1), { breath() })
		assert.truthy(ok)
		local innerWorld, innerHits = BossHazardRules.step(reserved, 0, 0.05, { player(1, 0, 8) })
		assert.equal(#innerHits, 0)
		assert.truthy((innerWorld.hazards[1].sweptAngleRad or 0) > 0)

		local pathOk, pathWorld = BossHazardRules.reserveGroup(BossHazardRules.createWorld(1), { breath() })
		assert.truthy(pathOk)
		local firstHitsWorld, firstHits = BossHazardRules.step(pathWorld, 0, 0.05, { player(2, 0, 20) })
		assert.equal(#firstHits, 1)
		local _, cooldownHits = BossHazardRules.step(firstHitsWorld, 0.20, 0.05, { player(2, 0, 20) })
		assert.equal(#cooldownHits, 0)
		local afterCd, laterHits = BossHazardRules.step(firstHitsWorld, 0.80, 0.05, { player(2, 0, 20) })
		assert.equal(#laterHits, 1)
		assert.truthy((afterCd.hazards[1].sweptAngleRad or 0) > (firstHitsWorld.hazards[1].sweptAngleRad or 0))

		local ccwOk, ccwWorld =
			BossHazardRules.reserveGroup(BossHazardRules.createWorld(1), { breath({ sweepDir = -1 }) })
		assert.truthy(ccwOk)
		local ccwAfter = BossHazardRules.step(ccwWorld, 0.10, 0.10, { player(3, 0, 20) })
		assert.truthy((ccwAfter.hazards[1].sweptAngleRad or 0) < 0)

		local safe = circleHazard({
			isSafeArea = true,
			groupId = "BreathSafe",
			geometry = { shape = "Circle", radius = 6, isSafeArea = true },
			originX = 0,
			originZ = 20,
			hitStartTime = 0,
			expiresAt = 6,
			damage = 0,
		})
		local safeOk, safeWorld =
			BossHazardRules.reserveGroup(BossHazardRules.createWorld(1), { breath({ groupId = "BreathSafe" }), safe })
		assert.truthy(safeOk)
		local _, safeHits = BossHazardRules.step(safeWorld, 0, 0.05, { player(4, 0, 20) })
		assert.equal(#safeHits, 0)

		local clampOk, clampWorld =
			BossHazardRules.reserveGroup(BossHazardRules.createWorld(1), { breath({ expiresAt = 20 }) })
		assert.truthy(clampOk)
		local clamped = clampWorld
		local now = 0
		for _ = 1, 80 do
			clamped = BossHazardRules.step(clamped, now, 0.10, {})
			now += 0.10
		end
		assert.truthy(#clamped.hazards >= 1)
		assert.truthy(math.abs(clamped.hazards[1].sweptAngleRad or 0) <= 2 * math.pi + 1e-9)
	end)
end
