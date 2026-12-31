--!strict

local CsvParser = require("../../src/ReplicatedStorage/Core/CsvParser")
local BigNumberRules = require("../../src/ReplicatedStorage/Shared/Rules/BigNumberRules")
local PenWorldRules = require("../../src/ReplicatedStorage/Shared/Rules/PenWorldRules")
local IdleSessionDomain = require("../../src/ServerScriptService/Server/Domain/IdleSessionDomain")

local NAN = 0 / 0
local EPSILON = 1e-8
local FACILITY_HEADER = "FacilityType,Level,UpgradeGoldCost,PenSlots,PenGoldMult,PenHatchSpeedMult,DummyMasteryPerHit"

local function buildIdleConfig(facilityCsv: string)
	return IdleSessionDomain.buildConfig({
		consts = {
			{ Key = "PenEggMaxQueue", Value = "4" },
			{ Key = "OfflineGoldCapHours", Value = "12" },
			{ Key = "MasteryDamagePctPerPoint", Value = "0.01" },
		},
		grades = {},
		monsters = {},
		eggs = {},
		facilities = CsvParser.parseRows(facilityCsv),
	})
end

local function constantRng(value: number): () -> number
	return function()
		return value
	end
end

local function cyclingRng(values: { number }): () -> number
	local index = 0
	return function()
		index = index % #values + 1
		return values[index]
	end
end

local function walkingAgent(targetX: number, targetZ: number, yaw: number): PenWorldRules.WanderAgent
	return {
		uid = "beast",
		x = 0,
		z = 0,
		yaw = yaw,
		state = "Walk",
		targetX = targetX,
		targetZ = targetZ,
		speed = 5,
		waitRemaining = 0,
		walkPhase = 0.4,
		bobY = 0,
	}
end

return function(t: any)
	local assert = t.assert
	local bounds = table.freeze(PenWorldRules.computeRoamBounds({ x = -24, z = -24 }, { x = 24, z = 24 }))
	local midpointRng = constantRng(0.5)

	local function assertInRange(value: number, lo: number, hi: number, label: string)
		assert.truthy(value >= lo and value <= hi, string.format("%s: %s outside [%s, %s]", label, value, lo, hi))
	end

	-- The harness's ordinary near assertion does not reject NaN.
	local function assertNear(actual: number, expected: number, label: string)
		assertInRange(actual, expected - EPSILON, expected + EPSILON, label)
	end

	local function assertInBounds(x: number, z: number, roamBounds: PenWorldRules.RoamBounds, label: string)
		assertInRange(x, roamBounds.minX, roamBounds.maxX, label .. " X")
		assertInRange(z, roamBounds.minZ, roamBounds.maxZ, label .. " Z")
	end

	t.test("conceals the incoming dummy only for a real upgrade, never for save load or vacate reset", function()
		-- Upgrade in flight or a raised seq.
		assert.equal(PenWorldRules.shouldConcealDummyVisual(true, nil, 0), true)
		assert.equal(PenWorldRules.shouldConcealDummyVisual(true, 3, 3), true)
		assert.equal(PenWorldRules.shouldConcealDummyVisual(false, 2, 1), true)
		assert.equal(PenWorldRules.shouldConcealDummyVisual(false, 1, 0), true)
		-- Initial save load Lv.1 -> Lv.N: seq is unchanged or missing.
		assert.equal(PenWorldRules.shouldConcealDummyVisual(false, nil, 0), false)
		assert.equal(PenWorldRules.shouldConcealDummyVisual(false, 0, 0), false)
		assert.equal(PenWorldRules.shouldConcealDummyVisual(false, 5, 5), false)
		-- Vacate reset Lv.N -> Lv.1: seq goes back or stays.
		assert.equal(PenWorldRules.shouldConcealDummyVisual(false, 0, 4), false)
		assert.equal(PenWorldRules.shouldConcealDummyVisual(false, -1, 0), false)
		-- Non-finite inputs never conceal.
		assert.equal(PenWorldRules.shouldConcealDummyVisual(false, NAN, 0), false)
		assert.equal(PenWorldRules.shouldConcealDummyVisual(false, 1, NAN), false)
		assert.equal(PenWorldRules.shouldConcealDummyVisual(false, math.huge, 0), false)
		assert.equal(PenWorldRules.shouldConcealDummyVisual(false, 1, -math.huge), false)
	end)

	t.test("floors finite levels and resolves pen fences 1:1 through tier 15", function()
		for level = 1, 15 do
			assert.deepEqual(PenWorldRules.resolvePenTier(level), {
				tier = level,
				prefabName = "PenFence_Lv" .. level,
			})
			assert.equal(PenWorldRules.resolvePenTier(level + 0.99).tier, level)
		end
		assert.deepEqual(PenWorldRules.resolvePenTier(1e308), { tier = 15, prefabName = "PenFence_Lv15" })
		assert.deepEqual(PenWorldRules.resolvePenTier(16), { tier = 15, prefabName = "PenFence_Lv15" })
		for _, invalid in { 0.99, -10, NAN, math.huge, -math.huge } do
			assert.deepEqual(PenWorldRules.resolvePenTier(invalid), { tier = 1, prefabName = "PenFence_Lv1" })
		end
	end)

	t.test("every fence tier is an open gate or a 20-stud arch", function()
		local openTiers = { 1, 2, 3, 4, 6, 7, 9 }
		local openSet: { [number]: boolean } = {}
		for _, tier in openTiers do
			openSet[tier] = true
		end
		for tier = 1, PenWorldRules.MAX_PEN_VISUAL_TIER do
			local spec = PenWorldRules.getPenFenceTierSpec(tier)
			assert.equal(spec.tier, tier)
			assert.equal(spec.prefabName, "PenFence_Lv" .. tier)
			assert.truthy(spec.wallHeight > 0)
			if openSet[tier] then
				assert.equal(spec.gateStyle, "OpenTop")
				assert.equal(spec.gateClearanceY, nil)
			else
				assert.equal(spec.gateStyle, "TallArch")
				assert.truthy(
					spec.gateClearanceY ~= nil and spec.gateClearanceY >= PenWorldRules.GATE_MIN_CLEARANCE_STUDS
				)
			end
		end
		assert.equal(PenWorldRules.getPenFenceTierSpec(3).hasTorches, true)
		assert.equal(PenWorldRules.getPenFenceTierSpec(5).hasNeonTrim, true)
		assert.equal(PenWorldRules.getPenFenceTierSpec(5).gateClearanceY, 20)
		assert.equal(PenWorldRules.getPenFenceTierSpec(6).hasElectricFence, true)
		assert.equal(PenWorldRules.getPenFenceTierSpec(7).hasSearchlights, true)
		assert.equal(PenWorldRules.getPenFenceTierSpec(7).hasElectricFence, true)
		assert.equal(PenWorldRules.getPenFenceTierSpec(8).hasRuneCrystals, true)
		assert.equal(PenWorldRules.getPenFenceTierSpec(8).gateClearanceY, 20)
		assert.equal(PenWorldRules.getPenFenceTierSpec(9).hasHologramBarrier, true)
		local citadel = PenWorldRules.getPenFenceTierSpec(10)
		assert.equal(citadel.hasSearchlights, true)
		assert.equal(citadel.hasRuneCrystals, true)
		assert.equal(citadel.hasHologramBarrier, true)
		assert.equal(citadel.hasCitadelGoldTrim, true)
		assert.equal(citadel.gateClearanceY, 20)
		assert.equal(PenWorldRules.getPenFenceTierSpec(0).tier, 1)
		assert.equal(PenWorldRules.getPenFenceTierSpec(99).tier, 15)
		assert.equal(PenWorldRules.getPenFenceTierSpec(15).hasCitadelGoldTrim, true)
		assert.equal(PenWorldRules.getPenFenceTierSpec(NAN).prefabName, "PenFence_Lv1")
	end)

	t.test("trims explicit prefab names and applies only trailing numeric level suffixes", function()
		local hugeSuffixName = "Keep_Lv" .. string.rep("9", 350)
		local cases = {
			{ level = 1, name = "\t Rune Keep_Lv04 \r\n", tier = 4, prefabName = "Rune Keep_Lv04" },
			{ level = 9, name = "Keep_Lv0", tier = 1, prefabName = "Keep_Lv0" },
			{ level = 1, name = "Keep_Lv99", tier = 15, prefabName = "Keep_Lv99" },
			{ level = 1, name = hugeSuffixName, tier = 15, prefabName = hugeSuffixName },
			{ level = 5, name = "Keep_Lv2_Alternate", tier = 5, prefabName = "Keep_Lv2_Alternate" },
			{ level = 7, name = "  Custom Keep  ", tier = 7, prefabName = "Custom Keep" },
			{ level = 3, name = " \t\r\n", tier = 3, prefabName = "PenFence_Lv3" },
		}
		for _, case in cases do
			assert.deepEqual(
				PenWorldRules.resolvePenTier(case.level, case.name),
				{ tier = case.tier, prefabName = case.prefabName }
			)
		end
	end)

	t.test("shrinks swapped corners and independently collapses a narrow axis to its midpoint", function()
		local cornerA = table.freeze({ x = 12, z = -9 })
		local cornerB = table.freeze({ x = -8, z = 11 })
		local inner = PenWorldRules.computeRoamBounds(cornerA, cornerB)
		assert.deepEqual(inner, { minX = -4.5, maxX = 8.5, minZ = -5.5, maxZ = 7.5 })
		assert.deepEqual(
			PenWorldRules.computeRoamBounds(cornerA, cornerB, -10),
			{ minX = -8, maxX = 12, minZ = -9, maxZ = 11 }
		)
		assert.deepEqual(
			PenWorldRules.computeRoamBounds({ x = 5, z = 16 }, { x = 1, z = 2 }, 3),
			{ minX = 3, maxX = 3, minZ = 5, maxZ = 13 }
		)
		assert.deepEqual(PenWorldRules.clampToBounds(table.freeze({ x = -50, z = 50 }), inner), { x = -4.5, z = 7.5 })
		assert.deepEqual(PenWorldRules.clampToBounds({ x = 1.25, z = 2.5 }, inner), { x = 1.25, z = 2.5 })
	end)

	t.test("exposes the specified default wander tuning", function()
		assert.deepEqual(PenWorldRules.defaultWanderConfig(), {
			walkSpeedMin = 4.2,
			walkSpeedMax = 6.8,
			idleSecMin = 1.2,
			idleSecMax = 3.0,
			minStepDist = 4.0,
			arrivalRadius = 0.5,
			bobAmplitude = 0.35,
			bobFrequency = 9.0,
			turnRateRad = 7.5,
			maxDt = 0.25,
		})
	end)

	t.test("bad delta times return a distinct clamped agent without advancing its state", function()
		local agent = walkingAgent(0, 0, 1)
		agent.x = 100
		agent.z = -100
		agent.bobY = 0.2
		table.freeze(agent)

		local expected = table.clone(agent)
		expected.x = bounds.maxX
		expected.z = bounds.minZ
		for _, dt in { 0, -1, NAN, math.huge, -math.huge } do
			local nextAgent = PenWorldRules.stepWanderAgent(agent, bounds, dt, midpointRng)
			assert.truthy(nextAgent ~= agent, "an invalid frame must still return a new table")
			assert.deepEqual(nextAgent, expected, "dt=" .. tostring(dt))
		end
	end)

	t.test("counts down idle time, decays bob, and finds a distant target after a near roll", function()
		local cfg = PenWorldRules.defaultWanderConfig()
		cfg.walkSpeedMin = 2
		cfg.walkSpeedMax = 3
		local agent = walkingAgent(0, 0, 0)
		agent.state = "Idle"
		agent.waitRemaining = 0.3
		agent.bobY = 0.2
		table.freeze(agent)

		local waiting = PenWorldRules.stepWanderAgent(agent, bounds, 0.1, midpointRng, cfg)
		assert.equal(waiting.state, "Idle")
		assertNear(waiting.waitRemaining, 0.2, "remaining idle time")
		assert.equal(waiting.x, agent.x)
		assert.equal(waiting.z, agent.z)
		assert.truthy(waiting.bobY >= 0 and waiting.bobY < agent.bobY, "idle bob should decay toward zero")

		-- The midpoint is too close; subsequent samples permit a valid trip.
		local rng = cyclingRng({ 0.5, 0.5, 0.75, 0.75, 0.75, 0.75 })
		local walking = PenWorldRules.stepWanderAgent(table.freeze(waiting), bounds, 0.25, rng, cfg)
		assert.equal(walking.state, "Walk")
		assertInBounds(walking.targetX, walking.targetZ, bounds, "target")
		local dx = walking.targetX - agent.x
		local dz = walking.targetZ - agent.z
		assert.truthy(math.sqrt(dx * dx + dz * dz) >= cfg.minStepDist, "wander target is too close")
		assertInRange(walking.speed, cfg.walkSpeedMin, cfg.walkSpeedMax, "rolled speed")
	end)

	t.test("walks at speed with capped frame time, Roblox yaw, and sinusoidal bob", function()
		local cfg = PenWorldRules.defaultWanderConfig()
		cfg.maxDt = 0.125
		cfg.turnRateRad = 18
		cfg.bobAmplitude = 0.7
		cfg.bobFrequency = 26
		local agent = table.freeze(walkingAgent(12, 0, 0))
		local step = PenWorldRules.stepWanderAgent(agent, bounds, 10, midpointRng, cfg)
		assert.truthy(step ~= agent)
		assert.deepEqual(step, PenWorldRules.stepWanderAgent(agent, bounds, cfg.maxDt, midpointRng, cfg))
		assert.equal(step.state, "Walk")
		assertNear(step.x, agent.speed * cfg.maxDt, "walk distance")
		assertNear(step.z, 0, "walk stays on its heading")
		assertNear(math.sin(step.yaw), -1, "positive X yaw sine")
		assertNear(math.cos(step.yaw), 0, "positive X yaw cosine")
		local expectedPhase = agent.walkPhase + cfg.maxDt * cfg.bobFrequency
		assertNear(step.walkPhase, expectedPhase, "walk phase")
		assertNear(step.bobY, math.abs(math.sin(expectedPhase)) * cfg.bobAmplitude, "bob height")
	end)

	t.test("turns across the yaw wrap by the shortest angular delta within its turn rate", function()
		local cfg = PenWorldRules.defaultWanderConfig()
		cfg.turnRateRad = 2
		local desiredYaw = -math.pi + 0.2
		local agent = walkingAgent(-math.sin(desiredYaw) * 10, -math.cos(desiredYaw) * 10, math.pi - 0.05)
		local dt = 0.02
		local step = PenWorldRules.stepWanderAgent(agent, bounds, dt, midpointRng, cfg)
		local yawDelta = step.yaw - agent.yaw
		assertNear(math.atan2(math.sin(yawDelta), math.cos(yawDelta)), cfg.turnRateRad * dt, "shortest capped turn")
	end)

	t.test("idles within arrival radius or at the target without overshooting", function()
		local cfg = PenWorldRules.defaultWanderConfig()
		local withinRadius = PenWorldRules.stepWanderAgent(walkingAgent(0.67, 0, 0), bounds, 0.04, midpointRng, cfg)
		assert.equal(withinRadius.state, "Idle")
		assertInRange(withinRadius.x, 0.67 - cfg.arrivalRadius, 0.67, "arrival X")
		assert.equal(withinRadius.bobY, 0)
		assertInRange(withinRadius.waitRemaining, cfg.idleSecMin, cfg.idleSecMax, "arrival idle roll")

		local reached = PenWorldRules.stepWanderAgent(walkingAgent(0.8, 0, 0), bounds, 0.25, midpointRng, cfg)
		assert.equal(reached.state, "Idle")
		assertNear(reached.x, 0.8, "position after reaching target")
		assertNear(reached.z, 0, "Z after reaching target")
		assert.equal(reached.bobY, 0)
	end)

	t.test("replays 640 bounded wander steps with pathological delta times and RNG", function()
		local cfg = table.freeze(PenWorldRules.defaultWanderConfig())
		local roamBounds = table.freeze(PenWorldRules.computeRoamBounds({ x = 24, z = -14 }, { x = -18, z = 16 }))
		local samples = { NAN, -1, 2, math.huge, -math.huge, 1, 0.8, 0.15, 0.56, 0.9, 0.32 }
		local rngA = cyclingRng(samples)
		local rngB = cyclingRng(samples)
		local start = table.freeze({ x = -100, z = 100 })
		local first = PenWorldRules.createWanderAgent("beast", start, rngA, cfg)
		local second = PenWorldRules.createWanderAgent("beast", start, rngB, cfg)
		assert.equal(first.x, start.x)
		assert.equal(first.z, start.z)
		assert.deepEqual(first, second)

		local dtValues = { 0, -1, NAN, math.huge, 10, 0.19, 0.04, 0.23 }
		local sawWalk = false
		local sawArrival = false
		local sawMotion = false
		for index = 1, 640 do
			local dt = dtValues[(index - 1) % #dtValues + 1]
			local nextAgent = PenWorldRules.stepWanderAgent(table.freeze(first), roamBounds, dt, rngA, cfg)
			second = PenWorldRules.stepWanderAgent(second, roamBounds, dt, rngB, cfg)
			local label = "step " .. index
			assert.truthy(nextAgent ~= first, label .. " must create a new state")
			assert.deepEqual(nextAgent, second, label .. " diverged on replay")
			assert.equal(nextAgent.uid, "beast")
			assertInBounds(nextAgent.x, nextAgent.z, roamBounds, label)
			assert.truthy(nextAgent.state == "Idle" or nextAgent.state == "Walk", label .. " has an invalid state")
			for _, value in { nextAgent.yaw, nextAgent.walkPhase, nextAgent.waitRemaining, nextAgent.speed } do
				assert.truthy(BigNumberRules.isFinite(value), label .. " has a non-finite state value")
			end
			assertInRange(nextAgent.bobY, 0, cfg.bobAmplitude, label .. " bob")
			if nextAgent.state == "Walk" then
				sawWalk = true
				assertInBounds(nextAgent.targetX, nextAgent.targetZ, roamBounds, label .. " target")
				assertInRange(nextAgent.speed, cfg.walkSpeedMin, cfg.walkSpeedMax, label .. " speed")
			end
			if first.state == "Walk" then
				sawArrival = sawArrival or nextAgent.state == "Idle"
				sawMotion = sawMotion or nextAgent.x ~= first.x or nextAgent.z ~= first.z
			end
			first = nextAgent
		end
		assert.truthy(sawWalk and sawArrival and sawMotion, "the replay must exercise both states and movement")
	end)

	t.test("stays at the midpoint and finishes a zero-length walk in a fully collapsed pen", function()
		local tight = PenWorldRules.computeRoamBounds({ x = 3, z = 7 }, { x = 5, z = 9 })
		local agent = PenWorldRules.createWanderAgent("beast", { x = 4, z = 8 }, midpointRng)
		local sawWalk = false
		local sawArrival = false
		for _ = 1, 50 do
			local nextAgent = PenWorldRules.stepWanderAgent(agent, tight, 0.25, midpointRng)
			assert.equal(nextAgent.x, 4)
			assert.equal(nextAgent.z, 8)
			assert.truthy(BigNumberRules.isFinite(nextAgent.yaw))
			sawWalk = sawWalk or nextAgent.state == "Walk"
			sawArrival = sawArrival or (agent.state == "Walk" and nextAgent.state == "Idle")
			agent = nextAgent
		end
		assert.truthy(sawWalk and sawArrival, "a tight pen should permit a clean walk-to-idle cycle")
	end)

	t.test("ranks capped gold popups by descending income then ascending UID", function()
		local earners = table.freeze({
			table.freeze({ uid = "z", x = 1, y = 2, z = 3, goldPerSec = 10 }),
			table.freeze({ uid = "low", x = 1, y = 2, z = 3, goldPerSec = 1 }),
			table.freeze({ uid = "a", x = -1, y = 4, z = 9, goldPerSec = 10 }),
			table.freeze({ uid = "winner", x = 7, y = 8, z = 9, goldPerSec = 20 }),
			table.freeze({ uid = "bad", x = NAN, y = 0, z = 0, goldPerSec = 1000 }),
		})
		local winner = { uid = "winner", x = 7, y = 8, z = 9, amount = 20, aggregated = false }
		local second = { uid = "a", x = -1, y = 4, z = 9, amount = 10, aggregated = false }
		assert.deepEqual(PenWorldRules.selectGoldPopups(earners, false, 2), { winner, second })
		assert.deepEqual(PenWorldRules.selectGoldPopups(earners, false, 0), { winner })
	end)

	t.test("limits the default individual gold popup pool to 24 highest earners", function()
		local earners: { PenWorldRules.GoldEarner } = {}
		for index = 1, 26 do
			table.insert(earners, { uid = tostring(index), x = 0, y = 1, z = 0, goldPerSec = index })
		end
		local popups = PenWorldRules.selectGoldPopups(earners, false)
		assert.equal(#popups, 24)
		for index, popup in popups do
			assert.equal(popup.amount, 27 - index)
		end
	end)

	t.test("filters invalid earners and aggregates all valid gold at their unweighted mean position", function()
		local earners = {
			{ uid = "zero", x = 100, y = 100, z = 100, goldPerSec = 0 },
			{ uid = "negative", x = 100, y = 100, z = 100, goldPerSec = -1 },
			{ uid = "nan", x = 100, y = 100, z = 100, goldPerSec = NAN },
			{ uid = "infinite", x = 100, y = 100, z = 100, goldPerSec = math.huge },
			{ uid = "badX", x = NAN, y = 1, z = 1, goldPerSec = 100 },
			{ uid = "badY", x = 1, y = math.huge, z = 1, goldPerSec = 100 },
			{ uid = "badZ", x = 1, y = 1, z = -math.huge, goldPerSec = 100 },
		}
		assert.deepEqual(PenWorldRules.selectGoldPopups(earners, false), {})
		assert.deepEqual(PenWorldRules.selectGoldPopups(earners, true), {})
		table.insert(earners, { uid = "a", x = -6, y = 2, z = 9, goldPerSec = 2 })
		table.insert(earners, { uid = "b", x = 8, y = 4, z = -5, goldPerSec = 10 })
		assert.deepEqual(
			PenWorldRules.selectGoldPopups(earners, true, 1),
			{ { uid = "pen-aggregate", x = 1, y = 3, z = 2, amount = 12, aggregated = true } }
		)
	end)

	t.test("caps aggregated gold even when finite incomes overflow their raw sum", function()
		local popups = PenWorldRules.selectGoldPopups({
			{ uid = "a", x = 0, y = 0, z = 0, goldPerSec = 1e308 },
			{ uid = "b", x = 4, y = 2, z = 6, goldPerSec = 1e308 },
		}, true)
		assert.deepEqual(
			popups,
			{ { uid = "pen-aggregate", x = 2, y = 1, z = 3, amount = BigNumberRules.MAX_CAP, aggregated = true } }
		)
	end)

	t.test("builds legacy config when the facility sheet has no prefab column", function()
		local config = buildIdleConfig(FACILITY_HEADER .. "\nPen,3,350,6,1.8,1.16,0\nDummy,3,280,0,0,0,2.1")
		local level = config.pen.penLevels[3]
		assert.equal(level.penPrefabName, nil)
		assert.equal(level.penSlots, 6)
		assert.equal(config.mastery.dummyLevels[3].masteryPerHit, 2.1)
		assert.deepEqual(
			PenWorldRules.resolvePenTier(3, level.penPrefabName),
			{ tier = 3, prefabName = "PenFence_Lv3" }
		)
	end)

	t.test("builds config with trimmed prefab overrides while treating empty cells as absent", function()
		local config = buildIdleConfig(
			FACILITY_HEADER
				.. ",PenPrefabName\nPen,1,0,4,1,1,0,  \t\nPen,2,100,5,1.35,1.08,0,"
				.. "\nPen,3,350,6,1.8,1.16,0,  Rune Keep_Lv4  \n"
		)
		assert.equal(config.pen.penLevels[1].penPrefabName, nil)
		assert.equal(config.pen.penLevels[2].penPrefabName, nil)
		local custom = config.pen.penLevels[3].penPrefabName
		assert.equal(custom, "Rune Keep_Lv4")
		assert.deepEqual(PenWorldRules.resolvePenTier(3, custom), { tier = 4, prefabName = "Rune Keep_Lv4" })
	end)

	t.test("insets roam bounds by body radius plus wall clearance", function()
		local plotMin = { x = -25, z = -50 }
		local plotMax = { x = 25, z = 50 }
		assert.deepEqual(PenWorldRules.computeAgentRoamBounds(plotMin, plotMax, 10, 2.5), {
			minX = -12.5,
			maxX = 12.5,
			minZ = -37.5,
			maxZ = 37.5,
		})
		assert.deepEqual(
			PenWorldRules.computeAgentRoamBounds({ x = -24, z = -24 }, { x = 24, z = 24 }, nil, nil),
			PenWorldRules.computeRoamBounds({ x = -24, z = -24 }, { x = 24, z = 24 })
		)
		local collapsed = PenWorldRules.computeAgentRoamBounds({ x = -4, z = -3 }, { x = 4, z = 3 }, 20, 5)
		assert.equal(collapsed.minX, 0)
		assert.equal(collapsed.maxX, 0)
		assert.equal(collapsed.minZ, 0)
		assert.equal(collapsed.maxZ, 0)
		assert.deepEqual(PenWorldRules.computeAgentRoamBounds({ x = -10, z = -10 }, { x = 10, z = 10 }, -4, 0 / 0), {
			minX = -8,
			maxX = 8,
			minZ = -8,
			maxZ = 8,
		})
		assert.deepEqual(
			PenWorldRules.computeAgentRoamBounds({ x = 0 / 0, z = math.huge }, { x = 8, z = 8 }, math.huge, -3),
			{ minX = 1.5, maxX = 6.5, minZ = 1.5, maxZ = 6.5 }
		)
	end)

	t.test("limitClamp slides back inside bounds instead of snapping", function()
		local bounds = { minX = -10, maxX = 10, minZ = -10, maxZ = 10 }
		local x, z = PenWorldRules.limitClamp(-18, 0, bounds, 0.5)
		assert.near(x, -17.5)
		assert.near(z, 0)
		local insideX, insideZ = PenWorldRules.limitClamp(1, 2, bounds, 0.5)
		assert.near(insideX, 1)
		assert.near(insideZ, 2)
		local arrivedX, arrivedZ = PenWorldRules.limitClamp(-10.2, 0, bounds, 0.5)
		assert.near(arrivedX, -10)
		assert.near(arrivedZ, 0)
	end)

	t.test("boss wander stays slower and does not hop", function()
		assert.deepEqual(PenWorldRules.bossWanderConfig(), {
			walkSpeedMin = 3.2,
			walkSpeedMax = 5.0,
			idleSecMin = 1.8,
			idleSecMax = 4.0,
			minStepDist = 6.0,
			arrivalRadius = 1.0,
			bobAmplitude = 0,
			bobFrequency = 9.0,
			turnRateRad = 4.2,
			maxDt = 0.25,
		})
	end)

	t.test("formats a taming countdown by rounding up and hiding non-positive times", function()
		assert.equal(PenWorldRules.formatRemainingTime(0), "")
		assert.equal(PenWorldRules.formatRemainingTime(-4), "")
		assert.equal(PenWorldRules.formatRemainingTime(0 / 0), "")
		assert.equal(PenWorldRules.formatRemainingTime(0.1), "1s")
		assert.equal(PenWorldRules.formatRemainingTime(45), "45s")
		assert.equal(PenWorldRules.formatRemainingTime(60), "1:00")
		assert.equal(PenWorldRules.formatRemainingTime(125), "2:05")
		assert.equal(PenWorldRules.formatRemainingTime(3661), "1:01:01")
	end)

	t.test("counts down a cage from the synced clock and falls back without freezing past zero", function()
		assert.equal(PenWorldRules.computeCageRemainingSeconds(1000, 110, 100, 30), 20)
		assert.equal(PenWorldRules.computeCageRemainingSeconds(1000, 90, 100, 30), 30)
		assert.equal(PenWorldRules.computeCageRemainingSeconds(1000, 200, 100, 30), 0)
		assert.near(PenWorldRules.computeCageRemainingSeconds(1000, 100.5, 100, 8.2), 7.7, 1e-9)
		assert.equal(PenWorldRules.computeCageRemainingSeconds(50, 20, nil, nil), 30)
		assert.equal(PenWorldRules.computeCageRemainingSeconds(10, 25, nil, nil), 0)
		assert.equal(PenWorldRules.computeCageRemainingSeconds(40, 10, 0, -5), 30)
		assert.equal(PenWorldRules.computeCageRemainingSeconds(nil, nil, nil, nil), 0)
		assert.equal(PenWorldRules.computeCageRemainingSeconds(0 / 0, 0 / 0, 0 / 0, 0 / 0), 0)
		assert.equal(PenWorldRules.computeCageRemainingSeconds(math.huge, math.huge, math.huge, math.huge), 0)
		assert.equal(PenWorldRules.computeCageRemainingSeconds(-math.huge, -math.huge, -math.huge, -math.huge), 0)
		assert.equal(PenWorldRules.computeCageRemainingSeconds(40, nil, 10, 5), 0)
		assert.equal(PenWorldRules.computeCageRemainingSeconds(80, 20, nil, 12), 60)
	end)

	t.test("clamps cage progress into 0..1 and treats a non-positive duration as finished only at zero", function()
		assert.near(PenWorldRules.computeCageProgress(10, 4), 0.6, 1e-9)
		assert.equal(PenWorldRules.computeCageProgress(10, 0), 1)
		assert.equal(PenWorldRules.computeCageProgress(10, -3), 1)
		assert.equal(PenWorldRules.computeCageProgress(10, 15), 0)
		assert.equal(PenWorldRules.computeCageProgress(0, 0), 1)
		assert.equal(PenWorldRules.computeCageProgress(0, 5), 0)
		assert.equal(PenWorldRules.computeCageProgress(-4, 0), 1)
		assert.equal(PenWorldRules.computeCageProgress(-4, 3), 0)
		assert.equal(PenWorldRules.computeCageProgress(nil, 0), 1)
		assert.equal(PenWorldRules.computeCageProgress(nil, 8), 0)
		assert.equal(PenWorldRules.computeCageProgress(0 / 0, 0), 1)
		assert.equal(PenWorldRules.computeCageProgress(0 / 0, 4), 0)
		assert.equal(PenWorldRules.computeCageProgress(math.huge, 0), 1)
		assert.equal(PenWorldRules.computeCageProgress(math.huge, 4), 0)
		assert.equal(PenWorldRules.computeCageProgress(-math.huge, 1), 0)
		assert.equal(PenWorldRules.computeCageProgress(10, nil), 1)
		assert.equal(PenWorldRules.computeCageProgress(10, 0 / 0), 1)
	end)

	t.test("blankets a 50 by 100 pen with a full-enclosure upgrade poof", function()
		local function assertPlan(
			plan: PenWorldRules.FencePoofPlan,
			minNodes: number,
			maxNodes: number,
			minEmitters: number,
			maxEmitters: number,
			minDiameter: number,
			wallHeight: number
		)
			assert.truthy(#plan.nodes >= minNodes and #plan.nodes <= maxNodes)
			assert.truthy(#plan.emitterOrigins >= minEmitters and #plan.emitterOrigins <= maxEmitters)
			assert.truthy(plan.shockwaveDiameter > 100)
			assert.near(plan.shockwaveDiameter, 120, 1e-6)
			local posX = false
			local negX = false
			local posZ = false
			local negZ = false
			local high = false
			for _, node in plan.nodes do
				assert.truthy(node.diameter >= minDiameter)
				assert.truthy(node.delaySec >= 0 and node.delaySec <= 0.14)
				assert.truthy(node.toneIndex >= 1 and node.toneIndex <= 3)
				if math.abs(node.x - 25) <= 1e-4 then
					posX = true
				end
				if math.abs(node.x + 25) <= 1e-4 then
					negX = true
				end
				if math.abs(node.z - 50) <= 1e-4 then
					posZ = true
				end
				if math.abs(node.z + 50) <= 1e-4 then
					negZ = true
				end
				if node.y > wallHeight * 0.5 then
					high = true
				end
			end
			assert.equal(posX, true)
			assert.equal(negX, true)
			assert.equal(posZ, true)
			assert.equal(negZ, true)
			assert.equal(high, true)
		end

		local full = PenWorldRules.buildFencePoofPlan(25, 50, 12, false)
		assertPlan(full, 40, 68, 10, 16, 22, 12)
		local reduced = PenWorldRules.buildFencePoofPlan(25, 50, 12, true)
		assertPlan(reduced, 16, 28, 6, 8, 26, 12)
		local fallback = PenWorldRules.buildFencePoofPlan(0 / 0, math.huge, nil, false)
		assert.equal(fallback.shockwaveDiameter, 120)
		assert.truthy(#fallback.nodes >= 40 and #fallback.nodes <= 68)
	end)

	t.test("strips tail parts from tamed pen bosses and detects recent hatches", function()
		assert.equal(PenWorldRules.shouldStripPenBossPart("Tail", nil), true)
		assert.equal(PenWorldRules.shouldStripPenBossPart("Part_Tail", nil), true)
		assert.equal(PenWorldRules.shouldStripPenBossPart("tail_tip", nil), true)
		assert.equal(PenWorldRules.shouldStripPenBossPart("MeshPart", "Tail"), true)
		assert.equal(PenWorldRules.shouldStripPenBossPart("Head", "Head"), false)
		assert.equal(PenWorldRules.shouldStripPenBossPart("UpperTorso", nil), false)
		assert.equal(PenWorldRules.shouldStripPenBossPart(nil, nil), false)

		assert.equal(PenWorldRules.isRecentHatch(100, 101.5, 4.0), true)
		assert.equal(PenWorldRules.isRecentHatch(100, 104.0, 4.0), true)
		assert.equal(PenWorldRules.isRecentHatch(100, 105.0, 4.0), false)
		assert.equal(PenWorldRules.isRecentHatch(nil, 101.5, 4.0), false)
		assert.equal(PenWorldRules.isRecentHatch(0, 1.0, 4.0), false)
		assert.equal(PenWorldRules.isRecentHatch(0 / 0, 1.0, 4.0), false)
	end)

	t.test("falls back PenFence and Dummy visuals from Lv11-15 to the highest existing tier", function()
		local available = {
			PenFence_Lv1 = true,
			PenFence_Lv10 = true,
			Dummy_Lv1 = true,
			Dummy_Lv10 = true,
		}
		assert.equal(PenWorldRules.resolvePenTierWithFallback(11, "PenFence_Lv11", available), "PenFence_Lv10")
		assert.equal(PenWorldRules.resolvePenTierWithFallback(15, "PenFence_Lv15", available), "PenFence_Lv10")
		assert.equal(PenWorldRules.resolveDummyTierWithFallback(21, "Dummy_Lv21", available), "Dummy_Lv10")
		assert.equal(PenWorldRules.resolveDummyTierWithFallback(30, "Dummy_Lv30", available), "Dummy_Lv10")
		assert.equal(PenWorldRules.resolvePenTierWithFallback(15, "PenFence_Lv15", nil), "PenFence_Lv15")
		assert.equal(
			PenWorldRules.resolveDummyTierWithFallback(30, "Dummy_Lv30", { Dummy_Lv15 = true, Dummy_Lv10 = true }),
			"Dummy_Lv15"
		)
	end)

	t.test("maps Dummy levels 1:1 through tier 30 while PenFence stays capped at 15", function()
		assert.equal(PenWorldRules.MAX_PEN_VISUAL_TIER, 15)
		assert.equal(PenWorldRules.MAX_AUTHORED_VISUAL_TIER, 15)
		assert.equal(PenWorldRules.MAX_DUMMY_VISUAL_TIER, 30)

		for level = 1, 30 do
			assert.equal(PenWorldRules.resolveDummyTierWithFallback(level, nil, nil), "Dummy_Lv" .. level)
		end
		assert.equal(PenWorldRules.resolveDummyTierWithFallback(7.9, nil, nil), "Dummy_Lv7")
		assert.equal(PenWorldRules.resolveDummyTierWithFallback(999, nil, nil), "Dummy_Lv30")
		assert.equal(PenWorldRules.resolveDummyTierWithFallback(0, nil, nil), "Dummy_Lv1")
		assert.equal(PenWorldRules.resolveDummyTierWithFallback(NAN, nil, nil), "Dummy_Lv1")

		local available = { Dummy_Lv1 = true, Dummy_Lv15 = true, Dummy_Lv22 = true }
		assert.equal(PenWorldRules.resolveDummyTierWithFallback(22, nil, available), "Dummy_Lv22")
		assert.equal(PenWorldRules.resolveDummyTierWithFallback(20, nil, available), "Dummy_Lv15")
		assert.equal(PenWorldRules.resolveDummyTierWithFallback(28, nil, available), "Dummy_Lv22")
		-- The explicit suffix wins over the level and clamps to 30.
		assert.equal(PenWorldRules.resolveDummyTierWithFallback(5, "Dummy_Lv25", available), "Dummy_Lv22")
		assert.equal(PenWorldRules.resolveDummyTierWithFallback(5, "Dummy_Lv99", available), "Dummy_Lv22")
		assert.equal(PenWorldRules.resolveDummyTierWithFallback(12, nil, {}), "Dummy_Lv1")

		assert.equal(PenWorldRules.resolvePenTierWithFallback(25, nil, nil), "PenFence_Lv15")
		assert.equal(
			PenWorldRules.resolvePenTierWithFallback(
				25,
				"PenFence_Lv25",
				{ PenFence_Lv15 = true, PenFence_Lv20 = true }
			),
			"PenFence_Lv15"
		)
	end)
end
