--!strict

local fs = require("@lune/fs")
local FieldMobLodRules = require("../../src/ReplicatedStorage/Shared/Rules/FieldMobLodRules")

return function(t: any)
	local assert = t.assert

	t.test("resolves Near Mid Far LOD boundaries and billboard visibility", function()
		assert.equal(FieldMobLodRules.NEAR_DIST_STUDS, 75)
		assert.equal(FieldMobLodRules.MID_DIST_STUDS, 140)
		assert.equal(FieldMobLodRules.BILLBOARD_DIST_STUDS, 55)

		local near = FieldMobLodRules.resolveLod(0, false)
		assert.equal(near.tier, "Near")
		assert.equal(near.moveStride, 1)
		assert.truthy(near.animate)
		assert.truthy(near.showBillboard)

		local edgeNear = FieldMobLodRules.resolveLod(75, false)
		assert.equal(edgeNear.tier, "Near")
		assert.equal(edgeNear.moveStride, 1)
		assert.falsy(edgeNear.showBillboard)

		local billboardEdge = FieldMobLodRules.resolveLod(55, false)
		assert.truthy(billboardEdge.showBillboard)
		local pastBillboard = FieldMobLodRules.resolveLod(55.01, false)
		assert.falsy(pastBillboard.showBillboard)

		local damagedNear = FieldMobLodRules.resolveLod(70, true)
		assert.equal(damagedNear.tier, "Near")
		assert.truthy(damagedNear.showBillboard)

		local mid = FieldMobLodRules.resolveLod(75.01, false)
		assert.equal(mid.tier, "Mid")
		assert.equal(mid.moveStride, 2)
		assert.truthy(mid.animate)
		assert.falsy(mid.showBillboard)

		local midFarEdge = FieldMobLodRules.resolveLod(140, true)
		assert.equal(midFarEdge.tier, "Mid")
		assert.falsy(midFarEdge.showBillboard)

		local far = FieldMobLodRules.resolveLod(140.01, true)
		assert.equal(far.tier, "Far")
		assert.equal(far.moveStride, 4)
		assert.falsy(far.animate)
		assert.falsy(far.showBillboard)

		local invalid = FieldMobLodRules.resolveLod(0 / 0, true)
		assert.equal(invalid.tier, "Far")
		assert.equal(invalid.moveStride, 4)
	end)

	t.test("shouldStepFrame follows 1/2/4 cadence", function()
		for frame = 0, 7 do
			assert.truthy(FieldMobLodRules.shouldStepFrame(frame, 3, 1))
		end
		assert.truthy(FieldMobLodRules.shouldStepFrame(0, 0, 2))
		assert.falsy(FieldMobLodRules.shouldStepFrame(1, 0, 2))
		assert.truthy(FieldMobLodRules.shouldStepFrame(1, 1, 2))
		assert.falsy(FieldMobLodRules.shouldStepFrame(0, 1, 2))

		assert.truthy(FieldMobLodRules.shouldStepFrame(0, 0, 4))
		assert.falsy(FieldMobLodRules.shouldStepFrame(1, 0, 4))
		assert.truthy(FieldMobLodRules.shouldStepFrame(1, 3, 4))
		assert.falsy(FieldMobLodRules.shouldStepFrame(0 / 0, 1, 2))
		assert.truthy(FieldMobLodRules.shouldStepFrame(4, 2, 0))
	end)

	t.test("parseVec3Csv accepts grip offsets and rejects malformed values", function()
		local x, y, z = FieldMobLodRules.parseVec3Csv("-0.1,-0.255,-1.1")
		assert.near(x, -0.1, 1e-9)
		assert.near(y, -0.255, 1e-9)
		assert.near(z, -1.1, 1e-9)
		local rx, ry, rz = FieldMobLodRules.parseVec3Csv("0,0,90")
		assert.equal(rx, 0)
		assert.equal(ry, 0)
		assert.equal(rz, 90)

		local cases = { nil, "", "1,2", "a,b,c", "1,2,nan", "1,2,3,4" }
		for _, raw in cases do
			local px, py, pz = FieldMobLodRules.parseVec3Csv(raw)
			assert.equal(px, 0)
			assert.equal(py, 0)
			assert.equal(pz, 0)
		end
	end)

	t.test("resolveMobFootY keeps default pose Y and applies a custom foot offset", function()
		assert.equal(FieldMobLodRules.resolveMobFootY(-497), -497)
		assert.equal(FieldMobLodRules.resolveMobRootY(-497), -497)
		assert.equal(FieldMobLodRules.resolveMobFootY(-497, 4), -496)
		assert.equal(FieldMobLodRules.resolveMobRootY(0 / 0, 3), 0)
	end)

	t.test("shot VFX tiers keep bodies and disks while decluttering tails", function()
		assert.equal(FieldMobLodRules.MAX_SHOTS, 128)
		local near = FieldMobLodRules.resolveShotVfx(75)
		assert.equal(near.tier, "Near")
		assert.truthy(near.showBody)
		assert.truthy(near.showDisk)
		assert.truthy(near.showTail)
		assert.truthy(near.showTrail)

		local mid = FieldMobLodRules.resolveShotVfx(75.01)
		assert.equal(mid.tier, "Mid")
		assert.truthy(mid.showBody)
		assert.truthy(mid.showDisk)
		assert.falsy(mid.showTail)
		assert.truthy(mid.showTrail)

		local farEdge = FieldMobLodRules.resolveShotVfx(140)
		assert.equal(farEdge.tier, "Mid")
		assert.falsy(farEdge.showTail)
		assert.truthy(farEdge.showTrail)

		local far = FieldMobLodRules.resolveShotVfx(140.01)
		assert.equal(far.tier, "Far")
		assert.truthy(far.showBody)
		assert.truthy(far.showDisk)
		assert.falsy(far.showTail)
		assert.falsy(far.showTrail)

		local invalid = FieldMobLodRules.resolveShotVfx(0 / 0)
		assert.equal(invalid.tier, "Far")
		assert.truthy(invalid.showBody)
		assert.falsy(invalid.showTrail)
	end)

	t.test("floor bands, fallback keys and reset keys stay stable", function()
		assert.equal(FieldMobLodRules.floorBand(1), 1)
		assert.equal(FieldMobLodRules.floorBand(3), 1)
		assert.equal(FieldMobLodRules.floorBand(4), 2)
		assert.equal(FieldMobLodRules.floorBand(15), 5)
		assert.equal(FieldMobLodRules.floorBand(0), 1)
		assert.equal(FieldMobLodRules.shotAccentHex(1), "95E640")
		assert.equal(FieldMobLodRules.shotAccentHex(4), "C593FF")
		assert.equal(FieldMobLodRules.shotAccentHex(7), "FFB329")
		assert.equal(FieldMobLodRules.shotAccentHex(10), "FF543A")
		assert.equal(FieldMobLodRules.shotAccentHex(13), "F049D5")
		assert.equal(FieldMobLodRules.shotPoolKey(nil), "")
		assert.equal(FieldMobLodRules.shotPoolKey(""), "")
		assert.equal(FieldMobLodRules.shotPoolKey("MonsterWeapon/ShotBolt"), "MonsterWeapon/ShotBolt")
		assert.equal(FieldMobLodRules.shotResetKey("MonsterWeapon/ShotProtein", 4), "MonsterWeapon/ShotProtein#2")
		assert.equal(FieldMobLodRules.shotResetKey("", 1), "#1")
		assert.equal(FieldMobLodRules.LANDING_SHOT_KEY, "__landing")
	end)

	t.test("shot acquire reuses fallback parked shots before creating", function()
		local emptyFirst = FieldMobLodRules.resolveShotAcquire("", false, 0, "Unknown", 0)
		assert.equal(emptyFirst.step, "CreateFallback")
		assert.equal(emptyFirst.key, FieldMobLodRules.EMPTY_SHOT_KEY)

		local emptyReuse = FieldMobLodRules.resolveShotAcquire("", false, 1, "Unknown", 1)
		assert.equal(emptyReuse.step, "Reuse")
		assert.equal(emptyReuse.key, FieldMobLodRules.EMPTY_SHOT_KEY)

		local prefabClone = FieldMobLodRules.resolveShotAcquire("MonsterWeapon/ShotBolt", false, 0, "Unknown", 1)
		assert.equal(prefabClone.step, "Clone")
		assert.equal(prefabClone.key, "MonsterWeapon/ShotBolt")

		local prefabReuse = FieldMobLodRules.resolveShotAcquire("MonsterWeapon/ShotBolt", false, 1, "Unknown", 1)
		assert.equal(prefabReuse.step, "Reuse")
		assert.equal(prefabReuse.key, "MonsterWeapon/ShotBolt")

		local missingReuse = FieldMobLodRules.resolveShotAcquire("MonsterWeapon/Missing", false, 0, "Missing", 1)
		assert.equal(missingReuse.step, "Reuse")
		assert.equal(missingReuse.key, FieldMobLodRules.EMPTY_SHOT_KEY)

		local invalidPrimary = FieldMobLodRules.resolveShotAcquire("MonsterWeapon/Broken", false, 0, "Missing", 0)
		assert.equal(invalidPrimary.step, "CreateFallback")
		assert.equal(invalidPrimary.key, FieldMobLodRules.EMPTY_SHOT_KEY)

		local destroyed = FieldMobLodRules.resolveShotAcquire("MonsterWeapon/Missing", true, 1, "Missing", 1)
		assert.equal(destroyed.step, "Reject")
	end)

	t.test("missing-path acquire shares the empty fallback pool across 100 cycles", function()
		local parked: { [string]: number } = {}
		local created = 0
		local function count(key: string): number
			return parked[key] or 0
		end
		local function take(path: string, prefabReady: boolean, retained: number): (string, number)
			local requested = FieldMobLodRules.shotPoolKey(path)
			local plan = FieldMobLodRules.resolveShotAcquire(path, false, count(requested), "Unknown", count(""))
			if plan.step == "Clone" and not prefabReady then
				plan = FieldMobLodRules.resolveShotAcquire(path, false, 0, "Missing", count(""))
			end
			if plan.step == "Clone" then
				created += 1
				return plan.key, retained
			end
			if plan.step == "Reuse" then
				parked[plan.key] = count(plan.key) - 1
				return plan.key, retained - 1
			end
			created += 1
			return plan.key, retained
		end
		local function release(key: string, retained: number, capacity: number): number
			if FieldMobLodRules.shouldRetainShot(retained, capacity) then
				parked[key] = count(key) + 1
				return retained + 1
			end
			return retained
		end

		local retained = 0
		local lastKey = ""
		for _ = 1, 100 do
			lastKey, retained = take("MonsterWeapon/Missing", false, retained)
			assert.equal(lastKey, FieldMobLodRules.EMPTY_SHOT_KEY)
			retained = release(lastKey, retained, 4)
		end
		assert.equal(created, 1)
		assert.equal(retained, 1)
		assert.equal(count(FieldMobLodRules.EMPTY_SHOT_KEY), 1)
		assert.equal(count("MonsterWeapon/Missing"), 0)

		lastKey, retained = take("", true, retained)
		assert.equal(lastKey, FieldMobLodRules.EMPTY_SHOT_KEY)
		assert.equal(created, 1)
		retained = release(lastKey, retained, 4)

		local boltKey = ""
		boltKey, retained = take("MonsterWeapon/ShotBolt", true, retained)
		assert.equal(boltKey, "MonsterWeapon/ShotBolt")
		assert.equal(created, 2)
		retained = release(boltKey, retained, 4)
		assert.equal(count("MonsterWeapon/ShotBolt"), 1)
		assert.equal(count(FieldMobLodRules.EMPTY_SHOT_KEY), 1)
	end)

	t.test("retained budget decisions hold at the shot cap", function()
		assert.truthy(FieldMobLodRules.canActivateShot(0, 128))
		assert.truthy(FieldMobLodRules.canActivateShot(127, 128))
		assert.falsy(FieldMobLodRules.canActivateShot(128, 128))
		assert.falsy(FieldMobLodRules.canActivateShot(-1, 128))
		assert.truthy(FieldMobLodRules.shouldRetainShot(127, 128))
		assert.falsy(FieldMobLodRules.shouldRetainShot(128, 128))
		assert.falsy(FieldMobLodRules.shouldRetainShot(0 / 0, 128))
	end)

	t.test("cleanup ledger tracks acquire, retain, overflow destroy and teardown", function()
		local ledger = FieldMobLodRules.newShotLedger(2)
		assert.truthy(FieldMobLodRules.ledgerAcquire(ledger))
		assert.truthy(FieldMobLodRules.ledgerAcquire(ledger))
		assert.falsy(FieldMobLodRules.ledgerAcquire(ledger))
		assert.equal(ledger.active, 2)
		assert.equal(FieldMobLodRules.ledgerRelease(ledger), "Retain")
		assert.equal(FieldMobLodRules.ledgerRelease(ledger), "Retain")
		assert.equal(ledger.active, 0)
		assert.equal(ledger.retained, 2)
		assert.equal(ledger.released, 2)
		assert.truthy(FieldMobLodRules.ledgerAcquire(ledger))
		assert.equal(FieldMobLodRules.ledgerRelease(ledger), "Destroy")
		assert.equal(ledger.retained, 2)
		assert.equal(ledger.destroyed, 1)
		FieldMobLodRules.ledgerTeardown(ledger)
		assert.equal(ledger.active, 0)
		assert.equal(ledger.retained, 0)
		assert.equal(ledger.destroyed, 3)
	end)

	t.test("shotStyle distinguishes protein, bolt and kettlebell paths", function()
		local protein = FieldMobLodRules.shotStyle("MonsterWeapon/ShotProtein", false)
		assert.equal(protein.accentHex, "61EEFF")
		assert.near(protein.trailStuds, 3.8, 1e-9)
		assert.near(protein.widthScale, 1.25, 1e-9)

		local bolt = FieldMobLodRules.shotStyle("MonsterWeapon/ShotBolt", false)
		assert.equal(bolt.accentHex, "FFBE46")
		assert.near(bolt.trailStuds, 6, 1e-9)
		assert.near(bolt.widthScale, 1.05, 1e-9)

		local kettle = FieldMobLodRules.shotStyle("MonsterWeapon/ShotKettlebell", false)
		assert.equal(kettle.accentHex, "FF536D")
		assert.near(kettle.trailStuds, 3, 1e-9)
		assert.near(kettle.widthScale, 1.15, 1e-9)
	end)

	t.test("shotStyle keeps fallback for unknown and empty paths", function()
		for _, path in { nil, "", "MonsterWeapon/Missing", "ShotProtein" } do
			local style = FieldMobLodRules.shotStyle(path, false)
			assert.equal(style.accentHex, nil)
			assert.equal(style.trailStuds, 0)
			assert.equal(style.widthScale, 1)
		end
	end)

	t.test("shotStyle halves decorative trail length under reduced VFX", function()
		local protein = FieldMobLodRules.shotStyle("MonsterWeapon/ShotProtein", true)
		assert.equal(protein.accentHex, "61EEFF")
		assert.near(protein.trailStuds, 1.9, 1e-9)
		assert.near(protein.widthScale, 1.25, 1e-9)

		local bolt = FieldMobLodRules.shotStyle("MonsterWeapon/ShotBolt", true)
		assert.near(bolt.trailStuds, 3, 1e-9)
		assert.near(bolt.widthScale, 1.05, 1e-9)

		local kettle = FieldMobLodRules.shotStyle("MonsterWeapon/ShotKettlebell", true)
		assert.near(kettle.trailStuds, 1.5, 1e-9)
		assert.near(kettle.widthScale, 1.15, 1e-9)

		local fallback = FieldMobLodRules.shotStyle("", true)
		assert.equal(fallback.accentHex, nil)
		assert.equal(fallback.trailStuds, 0)
		assert.equal(fallback.widthScale, 1)
	end)

	t.test("shot VFX still keeps 75/140 trail cutoffs and always shows disks", function()
		assert.equal(FieldMobLodRules.NEAR_DIST_STUDS, 75)
		assert.equal(FieldMobLodRules.MID_DIST_STUDS, 140)
		assert.truthy(FieldMobLodRules.resolveShotVfx(75).showTrail)
		assert.truthy(FieldMobLodRules.resolveShotVfx(75).showTail)
		assert.truthy(FieldMobLodRules.resolveShotVfx(75.01).showTrail)
		assert.falsy(FieldMobLodRules.resolveShotVfx(75.01).showTail)
		assert.truthy(FieldMobLodRules.resolveShotVfx(140).showTrail)
		assert.falsy(FieldMobLodRules.resolveShotVfx(140.01).showTrail)
		assert.truthy(FieldMobLodRules.resolveShotVfx(140.01).showDisk)
		assert.truthy(FieldMobLodRules.resolveShotVfx(200).showBody)
		assert.truthy(FieldMobLodRules.resolveShotVfx(200).showDisk)
	end)

	t.test("rules module stays pure Luau with strict mode and no Roblox globals", function()
		local source = fs.readFile("src/ReplicatedStorage/Shared/Rules/FieldMobLodRules.luau") :: string
		assert.equal(string.sub(source, 1, 9), "--!strict")
		local code = string.gsub(source, "%-%-[^\n]*", "")
		for _, banned in ipairs({
			"game",
			"workspace",
			"script",
			"RunService",
			"Players",
			"Instance",
			"task",
			"tick",
			"os",
			"Random",
			"Enum",
			"Vector3",
			"CFrame",
			"require",
		}) do
			assert.falsy(string.find(code, "%f[%w_]" .. banned .. "%f[^%w_]"), "forbidden global " .. banned)
		end
	end)
end
