--!strict

local fs = require("@lune/fs")
local BossPatternStageRules = require("../../src/ReplicatedStorage/Shared/Rules/BossPatternStageRules")
local BossPoseRules = require("../../src/ReplicatedStorage/Shared/Rules/BossPoseRules")
local CsvParser = require("../../src/ReplicatedStorage/Core/CsvParser")
local DungeonLayoutRules = require("../../src/ReplicatedStorage/Shared/Rules/DungeonLayoutRules")

local TABLE_ROOT = "src/ReplicatedStorage/Shared/Table/"

local function samplePoints(): { { number } }
	return {
		{ 0, 0 },
		{ 0, 8 },
		{ 0, 14 },
		{ 0, 22 },
		{ 0, 26 },
		{ 5, 20 },
		{ 7, 10 },
		{ 0, -4 },
		{ 12, 0 },
		{ -9, 6 },
		{ 3, 3 },
		{ 18, 18 },
	}
end

return function(t: any)
	local assert = t.assert

	t.test("accepts only the 9 exact StageShape strings", function()
		local known = { "Circle", "Cone", "Rect", "Line", "Donut", "Cross", "Star", "Pizza", "ExpandingJumpRing" }
		for _, shape in known do
			assert.truthy(BossPatternStageRules.isKnownShape(shape), shape)
		end
		assert.falsy(BossPatternStageRules.isKnownShape("Triangle"))
		assert.falsy(BossPatternStageRules.isKnownShape("Ring"))
		assert.falsy(BossPatternStageRules.isKnownShape(""))
		assert.falsy(BossPatternStageRules.isKnownShape(nil))
		assert.falsy(BossPatternStageRules.isKnownShape("circle"))
	end)

	t.test("validateGeometry rejects unknown shapes, bad dimensions, and NaN", function()
		local okUnknown, errUnknown = BossPatternStageRules.validateGeometry({ shape = "Triangle" } :: any)
		assert.falsy(okUnknown)
		assert.equal(errUnknown, "UnknownShape")
		local okEmpty = BossPatternStageRules.validateGeometry({ shape = "" } :: any)
		assert.falsy(okEmpty)
		local okNil = BossPatternStageRules.validateGeometry({ shape = nil } :: any)
		assert.falsy(okNil)

		local okDonut = BossPatternStageRules.validateGeometry({
			shape = "Donut",
			innerRadius = 12,
			outerRadius = 12,
		})
		assert.falsy(okDonut)
		local okNan = BossPatternStageRules.validateGeometry({
			shape = "Circle",
			radius = 0 / 0,
		})
		assert.falsy(okNan)
		local okHuge = BossPatternStageRules.validateGeometry({
			shape = "Circle",
			radius = math.huge,
		})
		assert.falsy(okHuge)
		local okCone = BossPatternStageRules.validateGeometry({
			shape = "Cone",
			radius = 10,
			halfAngleDeg = 0,
		})
		assert.falsy(okCone)
		local okPizza = BossPatternStageRules.validateGeometry({
			shape = "Pizza",
			radius = 10,
			sliceCount = 1,
		})
		assert.falsy(okPizza)
		local okCircle = BossPatternStageRules.validateGeometry({
			shape = "Circle",
			radius = 8,
		})
		assert.truthy(okCircle)
	end)

	t.test("covers all 9 shapes with deterministic inside/outside samples", function()
		assert.truthy(BossPatternStageRules.isPointInGeometry(0, 0, 0, 1, 0, 5, { shape = "Circle", radius = 8 }))
		assert.falsy(BossPatternStageRules.isPointInGeometry(0, 0, 0, 1, 0, 9, { shape = "Circle", radius = 8 }))

		assert.truthy(
			BossPatternStageRules.isPointInGeometry(
				0,
				0,
				0,
				1,
				0,
				10,
				{ shape = "Donut", innerRadius = 6, outerRadius = 12 }
			)
		)
		assert.falsy(
			BossPatternStageRules.isPointInGeometry(
				0,
				0,
				0,
				1,
				0,
				3,
				{ shape = "Donut", innerRadius = 6, outerRadius = 12 }
			)
		)

		assert.truthy(
			BossPatternStageRules.isPointInGeometry(
				0,
				0,
				0,
				1,
				0,
				10,
				{ shape = "Cone", radius = 14, halfAngleDeg = 55 }
			)
		)
		assert.falsy(
			BossPatternStageRules.isPointInGeometry(
				0,
				0,
				0,
				1,
				0,
				-4,
				{ shape = "Cone", radius = 14, halfAngleDeg = 55 }
			)
		)

		assert.truthy(
			BossPatternStageRules.isPointInGeometry(0, 0, 0, 1, 2, 10, { shape = "Rect", length = 20, width = 8 })
		)
		assert.falsy(
			BossPatternStageRules.isPointInGeometry(0, 0, 0, 1, 6, 10, { shape = "Rect", length = 20, width = 8 })
		)
		assert.truthy(
			BossPatternStageRules.isPointInGeometry(0, 0, 0, 1, 2, 10, { shape = "Line", length = 20, width = 8 })
		)
		assert.falsy(
			BossPatternStageRules.isPointInGeometry(0, 0, 0, 1, 0, -1, { shape = "Line", length = 20, width = 8 })
		)

		assert.truthy(
			BossPatternStageRules.isPointInGeometry(0, 0, 0, 1, 0, 8, { shape = "Cross", length = 10, width = 4 })
		)
		assert.truthy(
			BossPatternStageRules.isPointInGeometry(0, 0, 0, 1, 8, 0, { shape = "Cross", length = 10, width = 4 })
		)
		assert.falsy(
			BossPatternStageRules.isPointInGeometry(0, 0, 0, 1, 8, 8, { shape = "Cross", length = 10, width = 4 })
		)

		assert.truthy(
			BossPatternStageRules.isPointInGeometry(
				0,
				0,
				0,
				1,
				0,
				8,
				{ shape = "Star", length = 10, width = 3, rayCount = 5 }
			)
		)
		assert.falsy(
			BossPatternStageRules.isPointInGeometry(
				0,
				0,
				0,
				1,
				8,
				8,
				{ shape = "Star", length = 10, width = 2, rayCount = 4 }
			)
		)

		local pizza = {
			shape = "Pizza" :: "Pizza",
			radius = 12,
			sliceCount = 4,
			activeMask = { [1] = true, [2] = false, [3] = true, [4] = false },
		}
		assert.truthy(BossPatternStageRules.isPointInGeometry(0, 0, 0, 1, 1, 1, pizza))
		assert.falsy(BossPatternStageRules.isPointInGeometry(0, 0, 0, 1, 20, 0, pizza))

		assert.truthy(
			BossPatternStageRules.isPointInGeometry(
				0,
				0,
				0,
				1,
				0,
				10,
				{ shape = "ExpandingJumpRing", radius = 10, ringThickness = 4 }
			)
		)
		assert.falsy(
			BossPatternStageRules.isPointInGeometry(
				0,
				0,
				0,
				1,
				0,
				2,
				{ shape = "ExpandingJumpRing", radius = 10, ringThickness = 4 }
			)
		)
	end)

	t.test("legacy 4-pattern geometry matches DungeonLayoutRules.isPointInTelegraph", function()
		local rows = CsvParser.parseRows(fs.readFile(TABLE_ROOT .. "BossPatternDataSheet.txt") :: string)
		assert.equal(#rows, 50)
		local opts = {
			resetSeq = 1,
			castId = 7,
			originX = 0,
			originZ = 0,
			dirX = 0,
			dirZ = 1,
			floorY = 0,
			startServerTime = 10,
		}
		-- All live bosses (100..115) now run Phase 2..5 structured casts; preserve legacy 4-shape compatibility here.
		local legacyPatterns = {
			{
				patternCode = "ClawSwipe",
				telegraphShape = "Cone",
				hitboxRange = 14,
				hitboxWidth = 110,
				maxRange = 14,
				trackStopSec = 0.38,
				telegraphSec = 1,
				hitStartSec = 1,
				hitEndSec = 1.22,
			},
			{
				patternCode = "TailSweep",
				telegraphShape = "Cone",
				hitboxRange = 22,
				hitboxWidth = 180,
				maxRange = 22,
				trackStopSec = 0.5,
				telegraphSec = 0.65,
				hitStartSec = 0.65,
				hitEndSec = 0.92,
			},
			{
				patternCode = "LungingBite",
				telegraphShape = "Line",
				hitboxRange = 34,
				hitboxWidth = 12,
				maxRange = 36,
				trackStopSec = 0.5,
				telegraphSec = 0.75,
				hitStartSec = 0.75,
				hitEndSec = 1.05,
			},
			{
				patternCode = "AshRoarSlam",
				telegraphShape = "Circle",
				hitboxRange = 26,
				hitboxWidth = 26,
				maxRange = 26,
				trackStopSec = 0.6,
				telegraphSec = 0.9,
				hitStartSec = 0.9,
				hitEndSec = 1.25,
			},
		}
		local legacyRows = 0
		for _, pattern in legacyPatterns do
			legacyRows += 1
			local stage, err = BossPatternStageRules.buildLegacyStageFromPattern(pattern, opts)
			assert.truthy(stage ~= nil, pattern.patternCode .. " " .. tostring(err))
			assert.equal(stage.stageId, 1)
			assert.equal(stage.hitMode, "Instant")
			assert.equal(stage.defenseTag, "Unblockable")
			local spec = BossPoseRules.telegraphSpecForPattern(pattern)
			for _, point in samplePoints() do
				local legacy = DungeonLayoutRules.isPointInTelegraph(0, 0, 0, 1, point[1], point[2], spec)
				local nextHit = BossPatternStageRules.isPointInGeometry(0, 0, 0, 1, point[1], point[2], stage.geometry)
				assert.equal(
					nextHit,
					legacy,
					pattern.patternCode .. " @ " .. tostring(point[1]) .. "," .. tostring(point[2])
				)
			end
		end
		assert.equal(legacyRows, 4)
	end)

	t.test("scales lock and hit clocks by 1/speedMult and freezes aim after lock", function()
		local pattern = {
			patternCode = "ClawSwipe",
			telegraphShape = "Cone",
			hitboxRange = 14,
			hitboxWidth = 110,
			trackStopSec = 0.38,
			telegraphSec = 1,
			hitStartSec = 1,
			hitEndSec = 1.22,
		}
		local stage = BossPatternStageRules.buildLegacyStageFromPattern(pattern, {
			resetSeq = 2,
			castId = 3,
			originX = 1,
			originZ = 2,
			dirX = 0,
			dirZ = 1,
			floorY = 4,
			startServerTime = 10,
			speedMult = 1.15,
		})
		assert.truthy(stage ~= nil)
		assert.near(stage.lockAtServerTime, 10 + 0.38 / 1.15, 1e-9)
		assert.near(stage.hitStartServerTime, 10 + 1 / 1.15, 1e-9)
		assert.near(stage.hitEndServerTime, 10 + 1.22 / 1.15, 1e-9)

		local aimed = BossPatternStageRules.updateAimBeforeLock(stage, 10.1, 5, 6, 1, 0)
		assert.equal(aimed.originX, 5)
		assert.equal(aimed.originZ, 6)
		assert.near(aimed.dirX, 1, 1e-9)
		assert.falsy(aimed.locked)

		local locked, didLock = BossPatternStageRules.updateAimBeforeLock(aimed, stage.lockAtServerTime, 9, 9, 0, -1)
		assert.truthy(didLock)
		assert.truthy(locked.locked)
		assert.equal(locked.seq, 1)
		local frozen, didLockAgain =
			BossPatternStageRules.updateAimBeforeLock(locked, stage.lockAtServerTime + 1, 0, 0, 1, 0)
		assert.falsy(didLockAgain)
		assert.equal(frozen.originX, 9)
		assert.equal(frozen.dirZ, -1)
	end)

	t.test("swept jump-ring catches opposite motion and misses a high jump", function()
		local runner = {
			userId = 1,
			prevX = 0,
			prevZ = 20,
			x = 0,
			z = 14,
			footY = 0,
		}
		assert.truthy(BossPatternStageRules.isSweptRingHit(0, 0, 0, 14, 18, 4.5, 4.0, runner))
		local jumper = {
			userId = 1,
			prevX = 0,
			prevZ = 20,
			x = 0,
			z = 14,
			footY = 4.0,
		}
		assert.falsy(BossPatternStageRules.isSweptRingHit(0, 0, 0, 14, 18, 4.5, 4.0, jumper))
	end)

	t.test("buildPacket copies stage fields and isPacketStale drops old reset/seq/expiry", function()
		local stage = BossPatternStageRules.buildLegacyStageFromPattern({
			patternCode = "AshRoarSlam",
			telegraphShape = "Circle",
			hitboxRange = 26,
			hitboxWidth = 26,
			trackStopSec = 0.6,
			telegraphSec = 0.9,
			hitStartSec = 0.9,
			hitEndSec = 1.25,
		}, {
			resetSeq = 4,
			castId = 11,
			originX = 2,
			originZ = -3,
			dirX = 1,
			dirZ = 0,
			floorY = 0,
			startServerTime = 20,
		})
		assert.truthy(stage ~= nil)
		local packet = BossPatternStageRules.buildPacket("Spawn", stage, 20.1)
		assert.equal(packet.kind, "Spawn")
		assert.equal(packet.resetSeq, 4)
		assert.equal(packet.castId, 11)
		assert.equal(packet.stageId, 1)
		assert.equal(packet.seq, 0)
		assert.equal(packet.serverNow, 20.1)
		assert.falsy(BossPatternStageRules.isPacketStale(4, 4, 1, nil, stage.hitEndServerTime, 20.2))
		assert.truthy(BossPatternStageRules.isPacketStale(3, 4, 1, nil, stage.hitEndServerTime, 20.2))
		assert.truthy(BossPatternStageRules.isPacketStale(4, 4, 1, 1, stage.hitEndServerTime, 20.2))
		assert.truthy(
			BossPatternStageRules.isPacketStale(4, 4, 2, 1, stage.hitEndServerTime, stage.hitEndServerTime + 0.01)
		)
	end)

	t.test("invertHit safe circle protects inside radius and hits everywhere else in the 150-stud arena", function()
		local safeGeo: BossPatternStageRules.StageGeometry = {
			shape = "Circle",
			radius = 16,
			isSafeArea = true,
			invertHit = true,
			dangerOriginX = 0,
			dangerOriginZ = 0,
			dangerRadius = 75,
		}
		assert.truthy((BossPatternStageRules.validateGeometry(safeGeo)))
		-- Safe circle centered at (22, 0), radius 16.
		assert.falsy(BossPatternStageRules.isPointInGeometry(22, 0, 0, 1, 22, 0, safeGeo))
		assert.falsy(BossPatternStageRules.isPointInGeometry(22, 0, 0, 1, 38, 0, safeGeo))
		-- Outside safe circle inside 150-stud arena takes damage.
		assert.truthy(BossPatternStageRules.isPointInGeometry(22, 0, 0, 1, 39, 0, safeGeo))
		assert.truthy(BossPatternStageRules.isPointInGeometry(22, 0, 0, 1, 0, 0, safeGeo))
		assert.truthy(BossPatternStageRules.isPointInGeometry(22, 0, 0, 1, -74, 0, safeGeo))
		-- Far outside arena boundary is not hit.
		assert.falsy(BossPatternStageRules.isPointInGeometry(22, 0, 0, 1, -120, 0, safeGeo))
	end)
end
