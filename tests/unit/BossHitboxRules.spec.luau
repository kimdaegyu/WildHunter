--!strict

local BossHitboxRules = require("../../src/ReplicatedStorage/Shared/Rules/BossHitboxRules")

local NAN = 0 / 0

local function part(
	partId: string,
	x: number,
	y: number,
	z: number,
	hitZone: "Weak" | "Normal" | "Armored",
	isBreakable: boolean,
	isBroken: boolean
): BossHitboxRules.PartHitCandidate
	return {
		partId = partId,
		partPos = { x = x, y = y, z = z },
		hitZone = hitZone,
		isBreakable = isBreakable,
		isBroken = isBroken,
	}
end

return function(t: any)
	local assert = t.assert
	t.test("tail needs rear access or a clear downed tail hit", function()
		local body = { x = 0, y = 0, z = 0 }
		local tail = { x = 0, y = 0, z = 5 }
		local ahead = { x = 0, y = 0, z = -1 }
		local function ok(x: number, z: number, dx: number, dz: number, down: boolean)
			return BossHitboxRules.canStrikeTail(
				{ x = x, y = 0, z = z },
				body,
				ahead,
				tail,
				{ x = dx, y = 0, z = dz },
				down
			)
		end
		assert.equal(ok(0, -6, 0, 1, false), false)
		assert.equal(ok(0, -6, 0, 1, true), false)
		assert.equal(ok(0, 9, 0, -1, false), true)
		assert.equal(ok(0, 3, 0, -1, false), true)
		assert.equal(ok(9, 5, -1, 0, false), false)
		assert.equal(ok(9, 5, -1, 0, true), true)
		assert.equal(ok(9, 5, -9, -5, true), false)
		assert.equal(ok(9, 5, 1, 0, true), false)
		assert.equal(ok(NAN, 5, 1, 0, true), false)
	end)

	t.test("returns nil when no part overlaps the swing", function()
		assert.equal(
			BossHitboxRules.selectBestPart(
				{},
				{ x = 0, y = 0, z = 0 },
				{ x = 0, y = 0, z = 1 },
				{ x = 0, y = 0, z = 1 }
			),
			nil
		)
	end)

	t.test("equal overlap picks the unbroken weak part", function()
		local picked = BossHitboxRules.selectBestPart({
			part("Back", 0, 2, 4, "Armored", true, false),
			part("Tail", 0, 2, 4, "Normal", true, false),
			part("Head", 0, 2, 4, "Weak", true, false),
		}, { x = 0, y = 0, z = 0 }, { x = 0, y = 0, z = 1 }, { x = 0, y = 2, z = 4 })
		assert.equal(picked.partId, "Head")
	end)

	t.test("a close weak-part bonus beats a slightly nearer armored part", function()
		local picked = BossHitboxRules.selectBestPart({
			part("Back", 0, 0, 5, "Armored", true, false),
			part("Head", 0, 0, 5.4, "Weak", true, false),
		}, { x = 0, y = 0, z = 0 }, { x = 0, y = 0, z = 1 }, { x = 0, y = 0, z = 5 })
		assert.equal(picked.partId, "Head")
	end)

	t.test("an intentional leg strike is not pulled onto the head", function()
		local picked = BossHitboxRules.selectBestPart({
			part("Head", 3, 0, 0, "Weak", true, false),
			part("Leg", 0.5, 0, 0, "Normal", false, false),
		}, { x = 0, y = 0, z = 0 }, { x = 1, y = 0, z = 0 }, { x = 0, y = 0, z = 0 })
		assert.equal(picked.partId, "Leg")
	end)

	t.test("equal scores break alphabetically and duplicate part ids compete by position", function()
		local tied = BossHitboxRules.selectBestPart({
			part("Tail", 0, 0, 3, "Normal", false, false),
			part("Back", 0, 0, 3, "Normal", false, false),
		}, { x = 0, y = 0, z = 0 }, { x = 0, y = 0, z = 1 }, { x = 0, y = 0, z = 3 })
		assert.equal(tied.partId, "Back")

		local legs = BossHitboxRules.selectBestPart({
			part("Leg", 4, 0, 0, "Normal", false, false),
			part("Leg", 0.4, 0, 0, "Normal", false, false),
		}, { x = 0, y = 0, z = 0 }, { x = 1, y = 0, z = 0 }, { x = 0.4, y = 0, z = 0 })
		assert.equal(legs.partId, "Leg")
		assert.truthy(legs.score > -1)
	end)

	t.test("sanitizes NaN positions and a zero facing vector", function()
		local picked = BossHitboxRules.selectBestPart({
			part("Head", 0, 0, -1, "Normal", false, false),
			part("Tail", 0, 1, 0, "Normal", false, false),
		}, { x = NAN, y = 0, z = 0 }, { x = 0, y = 0, z = 0 }, { x = NAN, y = NAN, z = NAN })
		assert.equal(picked.partId, "Head")

		local fallback = BossHitboxRules.selectBestPart({
			part("Head", 0, 0, -2, "Weak", true, false),
		}, { x = 0, y = 0, z = 0 }, { x = NAN, y = 0, z = 1 }, { x = 0, y = 0, z = -2 })
		assert.equal(fallback.partId, "Head")
		assert.equal(
			BossHitboxRules.selectBestPart(
				{},
				{ x = NAN, y = NAN, z = NAN },
				{ x = 0, y = 0, z = 0 },
				{ x = 0, y = 0, z = 0 }
			),
			nil
		)
	end)

	t.test("spaces multi-hit ticks across the active window", function()
		assert.deepEqual(BossHitboxRules.computeHitTickTimes(0.4, 1.2, 1), { 0.4 })
		assert.deepEqual(BossHitboxRules.computeHitTickTimes(0.4, 0.2, 3), { 0.4 })
		assert.deepEqual(BossHitboxRules.computeHitTickTimes(0.4, 1.2, 0), { 0.4 })
		assert.deepEqual(BossHitboxRules.computeHitTickTimes(NAN, 1, NAN), { 0 })

		local two = BossHitboxRules.computeHitTickTimes(0, 1, 2)
		assert.equal(#two, 2)
		assert.near(two[1], 0, 1e-9)
		assert.near(two[2], 0.5, 1e-9)

		local three = BossHitboxRules.computeHitTickTimes(0, 1, 3)
		assert.equal(#three, 3)
		assert.near(three[1], 0, 1e-9)
		assert.near(three[2], 1 / 3, 1e-9)
		assert.near(three[3], 2 / 3, 1e-9)

		local four = BossHitboxRules.computeHitTickTimes(0.2, 1.0, 4.9)
		assert.equal(#four, 4)
		assert.near(four[1], 0.2, 1e-9)
		assert.near(four[2], 0.4, 1e-9)
		assert.near(four[3], 0.6, 1e-9)
		assert.near(four[4], 0.8, 1e-9)
	end)

	t.test("blade sweep samples along hilt-to-tip and scales sweep radius", function()
		local pts = BossHitboxRules.sampleBladePoints({ x = 0, y = 0, z = 0 }, { x = 0, y = 0, z = -8 }, 3)
		assert.equal(#pts, 3)
		assert.near(pts[1].z, -2.0, 1e-6)
		assert.near(pts[2].z, -5.0, 1e-6)
		assert.near(pts[3].z, -8.0, 1e-6)

		local single = BossHitboxRules.sampleBladePoints({ x = 2, y = 0, z = 0 }, { x = 6, y = 4, z = 0 }, 1)
		assert.equal(#single, 1)
		assert.near(single[1].x, 4, 1e-6)
		assert.near(single[1].y, 2, 1e-6)

		local rShort = BossHitboxRules.computeBladeSweepRadius(2, 1)
		local rMid = BossHitboxRules.computeBladeSweepRadius(7, 1)
		local rMulti = BossHitboxRules.computeBladeSweepRadius(7, 3)
		local rHuge = BossHitboxRules.computeBladeSweepRadius(100, 1)
		assert.near(rShort, 1.1, 1e-6)
		assert.near(rMid, 1.68, 1e-6)
		assert.truthy(rMulti < rMid)
		assert.near(rHuge, 2.4, 1e-6)
		assert.near(BossHitboxRules.computeBladeSweepRadius(NAN, nil), 1.2, 1e-6)
	end)

	t.test("isAttackerBehindBoss covers the rear 120 degree arc only", function()
		local behind = BossHitboxRules.isAttackerBehindBoss
		local boss = { x = 10, y = 8, z = 20 }
		local forward = { x = 0, y = 0, z = -2 }
		-- Position at `deg` away from directly behind the boss.
		local function at(deg: number): BossHitboxRules.Vec3
			local rad = math.rad(deg)
			return { x = 10 + math.sin(rad) * 8, y = 3, z = 20 + math.cos(rad) * 8 }
		end
		assert.truthy(behind(at(0), boss, forward))
		assert.truthy(behind(at(59), boss, forward))
		assert.truthy(behind(at(-59), boss, forward))
		assert.falsy(behind(at(61), boss, forward))
		assert.falsy(behind(at(90), boss, forward))
		assert.falsy(behind(at(-90), boss, forward))
		assert.falsy(behind(at(180), boss, forward))
		assert.falsy(behind(at(45), boss, forward, 30))
		assert.truthy(behind(at(75), boss, forward, 80))
	end)

	t.test("isAttackerBehindBoss rejects degenerate and non-finite input", function()
		local behind = BossHitboxRules.isAttackerBehindBoss
		local origin = { x = 0, y = 0, z = 0 }
		local rear = { x = 0, y = 0, z = 5 }
		local forward = { x = 0, y = 0, z = -1 }
		assert.falsy(behind(origin, origin, forward))
		assert.falsy(behind({ x = 0, y = 9, z = 0 }, origin, forward))
		assert.falsy(behind(rear, origin, origin))
		assert.falsy(behind(rear, origin, { x = 0, y = -1, z = 0 }))
		assert.falsy(behind({ x = NAN, y = 0, z = 5 }, origin, forward))
		assert.falsy(behind(rear, { x = 0, y = 0, z = math.huge }, forward))
		assert.falsy(behind(rear, origin, { x = 0, y = 0, z = -math.huge }))
		assert.falsy(behind(rear, origin, forward, NAN))
		assert.falsy(behind(rear, origin, forward, math.huge))
	end)

	t.test("preferRearTail favors an unbroken Tail and drops the boost once broken", function()
		local attacker = { x = 0, y = 0, z = 10 }
		local dir = { x = 0, y = 0, z = -1 }
		local strike = { x = 0, y = 0, z = 4 }
		local torso = part("Back", 0, 0, 4, "Normal", true, false)
		local tail = part("Tail", 0, 0, 6, "Normal", true, false)
		local select = BossHitboxRules.selectBestPart

		assert.equal(select({ torso, tail }, attacker, dir, strike).partId, "Back")
		assert.equal(select({ torso, tail }, attacker, dir, strike, false).partId, "Back")
		assert.equal(select({ torso, tail }, attacker, dir, strike, true).partId, "Tail")
		assert.near(
			select({ tail }, attacker, dir, strike, true).score - select({ tail }, attacker, dir, strike).score,
			2.2,
			1e-9
		)
		assert.near(
			select({ torso }, attacker, dir, strike, true).score,
			select({ torso }, attacker, dir, strike).score,
			1e-9
		)

		local brokenTail = part("Tail", 0, 0, 6, "Normal", true, true)
		assert.equal(select({ torso, brokenTail }, attacker, dir, strike, true).partId, "Back")
		assert.near(
			select({ brokenTail }, attacker, dir, strike, true).score,
			select({ brokenTail }, attacker, dir, strike).score,
			1e-9
		)
	end)
end
