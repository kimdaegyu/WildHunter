--!strict

local fs = require("@lune/fs")
local CsvParser = require("../../src/ReplicatedStorage/Core/CsvParser")
local LobbyLayoutRules = require("../../src/ReplicatedStorage/Shared/Rules/LobbyLayoutRules")

local CONFIG = {
	maxPlayers = 12,
	plotCenterDist = 130,
	plotSideLength = 44,
	dummyOffset = 28,
}

local function xzLength(point: { x: number, z: number }): number
	return math.sqrt(point.x * point.x + point.z * point.z)
end

local function dotTowardOrigin(center: { x: number, z: number }, facing: { x: number, z: number }): number
	local length = xzLength(center)
	return facing.x * (-center.x / length) + facing.z * (-center.z / length)
end

return function(t: any)
	local assert = t.assert

	t.test("places 12 inward-facing plots on the configured radius", function()
		local plots = LobbyLayoutRules.computeAllPlots(CONFIG)
		assert.equal(#plots, 12)
		assert.truthy(LobbyLayoutRules.checkPlotsNonOverlapping(plots, CONFIG.plotSideLength))
		assert.equal(plots[1].penInnerHalfSize, 19)
		assert.near(plots[1].angleRad, 0)
		assert.near(plots[2].angleRad, 2 * math.pi / 12)
		assert.near(plots[1].plotCenter.x, 130)
		assert.near(plots[1].plotCenter.z, 0)
		assert.equal(plots[1].plotCenter.y, 0)

		for _, plot in plots do
			assert.near(xzLength(plot.plotCenter), CONFIG.plotCenterDist)
			assert.near(xzLength(plot.dummyPos), CONFIG.plotCenterDist - CONFIG.dummyOffset)
			assert.near(dotTowardOrigin(plot.plotCenter, plot.facingToOrigin), 1, 1e-9)
			assert.near(dotTowardOrigin(plot.plotCenter, plot.dummyFacing), 1, 1e-9)
			assert.equal(plot.dummyFacing.x, plot.facingToOrigin.x)
			assert.equal(plot.dummyFacing.z, plot.facingToOrigin.z)
			assert.equal(plot.penInnerHalfWidth, 19)
			assert.equal(plot.penInnerHalfDepth, 19)
			assert.equal(#plot.eggLocalOffsets, 8)
			local seen: { [string]: boolean } = {}
			local previousZ = -math.huge
			for _, offset in plot.eggLocalOffsets do
				assert.near(offset.x, -17.5)
				assert.truthy(math.abs(offset.x) < plot.penInnerHalfSize)
				assert.truthy(math.abs(offset.z) < plot.penInnerHalfSize)
				assert.truthy(offset.z > previousZ)
				previousZ = offset.z
				seen[string.format("%.3f,%.3f", offset.x, offset.z)] = true
			end
			local unique = 0
			for _ in seen do
				unique += 1
			end
			assert.equal(unique, 8)
			assert.near(plot.eggLocalOffsets[1].z, -16)
			assert.near(plot.eggLocalOffsets[8].z, 16)
			assert.near(plot.eggLocalOffsets[2].z - plot.eggLocalOffsets[1].z, 32 / 7)
			assert.truthy(math.abs(plot.eggLocalOffsets[8].z) < plot.penInnerHalfDepth)
		end

		local raised = LobbyLayoutRules.computeAllPlots({
			maxPlayers = 12,
			plotCenterDist = 130,
			plotSideLength = 44,
			dummyOffset = 28,
			groundY = 5,
		})
		assert.equal(raised[1].plotCenter.y, 5)
		assert.equal(raised[1].dummyPos.y, 5)
	end)

	t.test("places a 50x100 pen with a left-shifted dummy, 8 wall cages, and a gate-facing spawn", function()
		local expanded = {
			maxPlayers = 12,
			plotCenterDist = 155,
			plotSideLength = 50,
			plotDepth = 100,
			dummyOffset = 59,
			dummyLateralOffset = 12,
			eggSlotCount = 8,
			groundY = 0,
		}
		local plots = LobbyLayoutRules.computeAllPlots(expanded)
		assert.equal(#plots, 12)
		assert.truthy(LobbyLayoutRules.checkPlotsNonOverlapping(plots, 50, 100))
		assert.truthy(LobbyLayoutRules.checkPlotsNonOverlapping(plots, 54, 100))
		assert.falsy(LobbyLayoutRules.checkPlotsNonOverlapping(plots, 55, 100))
		assert.falsy(LobbyLayoutRules.checkPlotsNonOverlapping({ plots[1], plots[1] }, 50, 100))
		assert.falsy(LobbyLayoutRules.checkPlotsNonOverlapping(plots, 50, 0 / 0))

		local expectedZ = { -44, -38.8, -33.6, -28.4, -23.2, -18.0, -12.8, -7.6 }
		for _, plot in plots do
			assert.equal(plot.penInnerHalfSize, 22)
			assert.equal(plot.penInnerHalfWidth, 22)
			assert.equal(plot.penInnerHalfDepth, 47)
			assert.equal(#plot.eggLocalOffsets, 8)
			local rightX = -plot.facingToOrigin.z
			local rightZ = plot.facingToOrigin.x
			local radialX = plot.dummyPos.x - plot.plotCenter.x
			local radialZ = plot.dummyPos.z - plot.plotCenter.z
			assert.near(radialX * plot.facingToOrigin.x + radialZ * plot.facingToOrigin.z, 59, 1e-6)
			assert.near(radialX * rightX + radialZ * rightZ, 12, 1e-6)
			for index, offset in plot.eggLocalOffsets do
				assert.near(offset.x, -20.5)
				assert.near(offset.z, expectedZ[index])
			end

			local spawn = LobbyLayoutRules.computeLobbySpawn(plot, 100, -8)
			local spawnX = spawn.position.x - plot.plotCenter.x
			local spawnZ = spawn.position.z - plot.plotCenter.z
			local lookX = spawn.lookTarget.x - plot.plotCenter.x
			local lookZ = spawn.lookTarget.z - plot.plotCenter.z
			assert.near(spawnX * rightX + spawnZ * rightZ, 4, 1e-6)
			assert.near(spawnX * plot.facingToOrigin.x + spawnZ * plot.facingToOrigin.z, 59, 1e-6)
			assert.near(lookX * rightX + lookZ * rightZ, 0, 1e-6)
			assert.near(lookX * plot.facingToOrigin.x + lookZ * plot.facingToOrigin.z, 50, 1e-6)
			local intoX = spawn.lookTarget.x - spawn.position.x
			local intoZ = spawn.lookTarget.z - spawn.position.z
			assert.truthy(intoX * plot.facingToOrigin.x + intoZ * plot.facingToOrigin.z < 0)
		end

		local first = plots[1]
		assert.near(first.plotCenter.x, 155)
		assert.near(first.plotCenter.z, 0)
		assert.near(first.dummyPos.x, 96)
		assert.near(first.dummyPos.z, -12)
		local spawn = LobbyLayoutRules.computeLobbySpawn(first, 100, -8)
		assert.near(spawn.position.x, 96)
		assert.near(spawn.position.z, -4)
		assert.near(spawn.lookTarget.x, 105)
		assert.near(spawn.lookTarget.z, 0)
	end)

	t.test("packs 8 cages tightly along the -X wall of a 50x130 pen", function()
		local plots = LobbyLayoutRules.computeAllPlots({
			maxPlayers = 12,
			plotCenterDist = 155,
			plotSideLength = 50,
			plotDepth = 130,
			dummyOffset = 59,
			eggSlotCount = 8,
		})
		local expectedZ = { -59.0, -53.8, -48.6, -43.4, -38.2, -33.0, -27.8, -22.6 }
		for _, plot in plots do
			assert.equal(#plot.eggLocalOffsets, 8)
			assert.equal(plot.penInnerHalfDepth, 62)
			for index, offset in plot.eggLocalOffsets do
				assert.near(offset.x, -20.5)
				assert.near(offset.z, expectedZ[index])
			end
			assert.near(plot.eggLocalOffsets[8].z + 2, -20.6)
			assert.truthy(plot.eggLocalOffsets[8].z + 2 < 64)
		end
	end)

	t.test("rejects overlapping plots and a duplicated center", function()
		local plots = LobbyLayoutRules.computeAllPlots(CONFIG)
		assert.falsy(LobbyLayoutRules.checkPlotsNonOverlapping(plots, 80))
		assert.falsy(LobbyLayoutRules.checkPlotsNonOverlapping({ plots[1], plots[1] }, 44))
		assert.truthy(LobbyLayoutRules.checkPlotsNonOverlapping({ plots[1] }, 44))
		assert.truthy(LobbyLayoutRules.checkPlotsNonOverlapping({}, 44))
	end)

	t.test("assigns the lowest free slot and rejects the 13th player", function()
		local state = LobbyLayoutRules.createState(12)
		for userId = 1, 12 do
			local ok, nextState, slotIndex = LobbyLayoutRules.assignSlot(state, userId)
			assert.truthy(ok)
			assert.equal(slotIndex, userId)
			assert.equal(state.slotByUser[userId], nil)
			state = nextState
		end

		local fullOk, reason = LobbyLayoutRules.assignSlot(state, 99)
		assert.falsy(fullOk)
		assert.equal(reason, "LobbyFull")
		assert.equal(state.slotByUser[99], nil)

		local occupied = state.slotByUser[4]
		local againOk, againState, againSlot = LobbyLayoutRules.assignSlot(state, 4)
		assert.truthy(againOk)
		assert.equal(againSlot, occupied)
		assert.equal(againState.ownerBySlot[5], 5)

		state = LobbyLayoutRules.releaseSlot(state, 1)
		assert.equal(state.slotByUser[1], nil)
		assert.equal(state.ownerBySlot[1], nil)
		local reusedOk, reusedState, reusedSlot = LobbyLayoutRules.assignSlot(state, 99)
		assert.truthy(reusedOk)
		assert.equal(reusedSlot, 1)
		assert.equal(reusedState.ownerBySlot[1], 99)
		assert.equal(reusedState.slotByUser[2], 2)
	end)

	t.test("allows PVP damage only when both hunters opted in", function()
		local _, withFirst, firstSlot = LobbyLayoutRules.assignSlot(LobbyLayoutRules.createState(12), 10)
		local _, state = LobbyLayoutRules.assignSlot(withFirst, 20)
		assert.equal(firstSlot, 1)
		assert.falsy(LobbyLayoutRules.canPvpDamage(state, 10, 20))
		assert.falsy(LobbyLayoutRules.canPvpDamage(state, 10, 10))

		state = LobbyLayoutRules.setPvpEnabled(state, 10, true)
		assert.falsy(LobbyLayoutRules.canPvpDamage(state, 10, 20))
		assert.equal(LobbyLayoutRules.getWeaponAttachmentName(false), "WeaponSheath")
		assert.equal(LobbyLayoutRules.getWeaponAttachmentName(true), "WeaponGrip")

		state = LobbyLayoutRules.setPvpEnabled(state, 20, true)
		assert.truthy(LobbyLayoutRules.canPvpDamage(state, 10, 20))
		assert.truthy(LobbyLayoutRules.canPvpDamage(state, 20, 10))
		assert.falsy(LobbyLayoutRules.canPvpDamage(state, 10, 10))

		state = LobbyLayoutRules.setPvpEnabled(state, 20, false)
		assert.falsy(LobbyLayoutRules.canPvpDamage(state, 10, 20))

		state = LobbyLayoutRules.setPvpEnabled(state, 20, true)
		state = LobbyLayoutRules.releaseSlot(state, 20)
		assert.falsy(LobbyLayoutRules.canPvpDamage(state, 10, 20))
		assert.equal(state.pvpEnabledByUser[20], nil)
	end)

	t.test("grips a weapon for PVP, attacks, or dummy auto-train unless a cage is carried", function()
		local flags = { false, true }
		for _, carryingCage in flags do
			for _, pvpEnabled in flags do
				for _, isAttacking in flags do
					for _, isDummyAutoTraining in flags do
						local gripped = LobbyLayoutRules.shouldGripWeapon(
							pvpEnabled,
							isAttacking,
							isDummyAutoTraining,
							carryingCage
						)
						local expected = (not carryingCage) and (pvpEnabled or isAttacking or isDummyAutoTraining)
						assert.equal(gripped, expected)
					end
				end
			end
		end
		assert.equal(LobbyLayoutRules.shouldGripWeapon(false, false, true, false), true)
		assert.equal(LobbyLayoutRules.shouldGripWeapon(false, false, false, false), false)
		assert.equal(LobbyLayoutRules.shouldGripWeapon(true, false, false, false), true)
		assert.equal(LobbyLayoutRules.shouldGripWeapon(true, true, true, true), false)
	end)

	t.test("places the owner avatar at the front quarter of the gym and 150% of the previous height", function()
		local rows = CsvParser.parseRows(fs.readFile("src/ReplicatedStorage/Shared/Table/ConstDataSheet.txt") :: string)
		local height: number? = nil
		local depth = 130
		for _, row in rows do
			if row.Key == "LobbyOwnerAvatarHeightY" then
				height = tonumber(row.Value)
			elseif row.Key == "LobbyPlotDepth" then
				depth = tonumber(row.Value) or depth
			end
		end
		assert.equal(height, 37.125)
		assert.equal(depth, 130)
		local anchor = LobbyLayoutRules.computeOwnerAvatarAnchor(depth, height)
		assert.equal(anchor.x, 0)
		assert.equal(anchor.y, 37.125)
		assert.near(anchor.z, -32.5)
		assert.near(anchor.z + depth / 2, depth / 4)
		assert.equal(LobbyLayoutRules.resolveOwnerAvatarHeightY(nil), 37.125)
		assert.equal(LobbyLayoutRules.resolveOwnerAvatarHeightY(0 / 0), 37.125)
		assert.equal(LobbyLayoutRules.computeOwnerAvatarAnchor(0 / 0, 24.75).z, 0)
	end)

	t.test("ConstDataSheet centers the dummy at local X +16 and the lobby spawn at local X +2", function()
		local rows = CsvParser.parseRows(fs.readFile("src/ReplicatedStorage/Shared/Table/ConstDataSheet.txt") :: string)
		local lateral: number? = nil
		local exitOffset: number? = nil
		local depth = 100
		local dummyOffset = 59
		local centerDist = 155
		local side = 50
		for _, row in rows do
			if row.Key == "LobbyPlotDummyLateralOffset" then
				lateral = tonumber(row.Value)
			elseif row.Key == "DummyExitOffsetRightStuds" then
				exitOffset = tonumber(row.Value)
			elseif row.Key == "LobbyPlotDepth" then
				depth = tonumber(row.Value) or depth
			elseif row.Key == "LobbyPlotDummyOffset" then
				dummyOffset = tonumber(row.Value) or dummyOffset
			elseif row.Key == "LobbyPlotCenterDist" then
				centerDist = tonumber(row.Value) or centerDist
			elseif row.Key == "LobbyPlotSideLength" then
				side = tonumber(row.Value) or side
			end
		end
		assert.equal(lateral, 16)
		assert.equal(depth, 130)
		assert.equal(centerDist - depth / 2, 105)
		assert.equal(centerDist - dummyOffset, 96)
		assert.equal(exitOffset, -14)
		local plots = LobbyLayoutRules.computeAllPlots({
			maxPlayers = 12,
			plotCenterDist = centerDist,
			plotSideLength = side,
			plotDepth = depth,
			dummyOffset = dummyOffset,
			dummyLateralOffset = lateral,
			groundY = 0,
		})
		local plot = plots[1]
		local rightX = -plot.facingToOrigin.z
		local rightZ = plot.facingToOrigin.x
		local radialX = plot.dummyPos.x - plot.plotCenter.x
		local radialZ = plot.dummyPos.z - plot.plotCenter.z
		assert.near(radialX * rightX + radialZ * rightZ, 16, 1e-6)
		local spawn = LobbyLayoutRules.computeLobbySpawn(plot, depth, exitOffset :: number)
		local spawnX = spawn.position.x - plot.plotCenter.x
		local spawnZ = spawn.position.z - plot.plotCenter.z
		assert.near(spawnX * rightX + spawnZ * rightZ, 2, 1e-6)
	end)

	t.test("resolves dummy sign height and reads LobbyDummySignHeightY as 12.5", function()
		assert.equal(LobbyLayoutRules.DEFAULT_DUMMY_SIGN_HEIGHT_Y, 12.5)
		assert.equal(LobbyLayoutRules.resolveDummySignHeightY(nil), 12.5)
		assert.equal(LobbyLayoutRules.resolveDummySignHeightY(0), 12.5)
		assert.equal(LobbyLayoutRules.resolveDummySignHeightY(-5), 12.5)
		assert.equal(LobbyLayoutRules.resolveDummySignHeightY(0 / 0), 12.5)
		assert.equal(LobbyLayoutRules.resolveDummySignHeightY(math.huge), 12.5)
		assert.equal(LobbyLayoutRules.resolveDummySignHeightY(-math.huge), 12.5)
		assert.equal(LobbyLayoutRules.resolveDummySignHeightY(12.5), 12.5)
		assert.equal(LobbyLayoutRules.resolveDummySignHeightY(9), 9)

		local rows = CsvParser.parseRows(fs.readFile("src/ReplicatedStorage/Shared/Table/ConstDataSheet.txt") :: string)
		local found = false
		for _, row in rows do
			if row.Key == "LobbyDummySignHeightY" then
				found = true
				assert.equal(tonumber(row.Value), 12.5)
			end
		end
		assert.truthy(found)
	end)

	t.test("resolves dummy front yaw toward lobby center, including non-finite fallbacks", function()
		assert.equal(LobbyLayoutRules.DEFAULT_DUMMY_FRONT_YAW_DEG, 0)
		assert.near(LobbyLayoutRules.resolveDummyFrontYawRad(nil), 0, 1e-9)
		assert.near(LobbyLayoutRules.resolveDummyFrontYawRad(0 / 0), 0, 1e-9)
		assert.near(LobbyLayoutRules.resolveDummyFrontYawRad(math.huge), 0, 1e-9)
		assert.near(LobbyLayoutRules.resolveDummyFrontYawRad(-math.huge), 0, 1e-9)
		assert.equal(LobbyLayoutRules.resolveDummyFrontYawRad(0), 0)
		assert.near(LobbyLayoutRules.resolveDummyFrontYawRad(90), math.pi / 2, 1e-9)
		assert.near(LobbyLayoutRules.resolveDummyFrontYawRad(-180), -math.pi, 1e-9)
		assert.near(LobbyLayoutRules.resolveDummyFrontYawRad(180), math.pi, 1e-9)
	end)

	t.test("infers dummy front yaw from an explicit attribute or the head attachment", function()
		assert.equal(LobbyLayoutRules.inferDummyFrontYawDeg(37, 1, 1), 37)
		assert.equal(LobbyLayoutRules.inferDummyFrontYawDeg(0, 0, 1), 0)
		assert.equal(LobbyLayoutRules.inferDummyFrontYawDeg(-90, nil, nil), -90)
		assert.equal(LobbyLayoutRules.inferDummyFrontYawDeg(nil, 0, -1), 0)
		assert.equal(LobbyLayoutRules.inferDummyFrontYawDeg(nil, 0.2, -0.8), 0)
		assert.equal(LobbyLayoutRules.inferDummyFrontYawDeg(nil, 0, 1), 180)
		assert.equal(LobbyLayoutRules.inferDummyFrontYawDeg(nil, 1, 1), 180)
		assert.equal(LobbyLayoutRules.inferDummyFrontYawDeg(nil, 1, -1), 0)
		assert.equal(LobbyLayoutRules.inferDummyFrontYawDeg(nil, 1, 0), 90)
		assert.equal(LobbyLayoutRules.inferDummyFrontYawDeg(nil, 0.8, 0.2), 90)
		assert.equal(LobbyLayoutRules.inferDummyFrontYawDeg(nil, -1, 0), -90)
		assert.equal(LobbyLayoutRules.inferDummyFrontYawDeg(nil, -0.9, 0.2), -90)
		assert.equal(LobbyLayoutRules.inferDummyFrontYawDeg(nil, 0.01, 0.01), 0)
		assert.equal(LobbyLayoutRules.inferDummyFrontYawDeg(nil, nil, nil), 0)
		assert.equal(LobbyLayoutRules.inferDummyFrontYawDeg(0 / 0, 0, 1), 180)
		assert.equal(LobbyLayoutRules.inferDummyFrontYawDeg(math.huge, -1, 0), -90)
		assert.equal(LobbyLayoutRules.inferDummyFrontYawDeg(-math.huge, nil, nil), 0)
	end)

	t.test("gates lobby attacks behind PVP mode while keeping dungeon combat always active", function()
		-- Lobby PVP OFF blocks attacks; Lobby PVP ON allows attacks; Dungeon always allows attacks.
		assert.equal(LobbyLayoutRules.canPlayerAttack(false, false, false, false), false)
		assert.equal(LobbyLayoutRules.canPlayerAttack(false, true, false, false), true)
		assert.equal(LobbyLayoutRules.canPlayerAttack(true, false, false, false), true)
		assert.equal(LobbyLayoutRules.canPlayerAttack(true, true, false, false), true)
		-- Carrying a cage or auto-training blocks manual attacks everywhere.
		assert.equal(LobbyLayoutRules.canPlayerAttack(true, true, true, false), false)
		assert.equal(LobbyLayoutRules.canPlayerAttack(false, true, false, true), false)
		-- Dungeon always grips the weapon unless carrying a cage.
		assert.equal(LobbyLayoutRules.shouldGripWeapon(false, false, false, false, true), true)
		assert.equal(LobbyLayoutRules.shouldGripWeapon(false, false, false, true, true), false)
		assert.equal(LobbyLayoutRules.shouldGripWeapon(false, false, false, false, false), false)
	end)

	t.test("renders equipped weapon visuals only while the humanoid is alive", function()
		assert.equal(LobbyLayoutRules.shouldRenderWeaponVisual(100, false), true)
		assert.equal(LobbyLayoutRules.shouldRenderWeaponVisual(0, false), false)
		assert.equal(LobbyLayoutRules.shouldRenderWeaponVisual(100, true), false)
		assert.equal(LobbyLayoutRules.shouldRenderWeaponVisual(-5, false), false)
		assert.equal(LobbyLayoutRules.shouldRenderWeaponVisual(nil, false), false)
		assert.equal(LobbyLayoutRules.shouldRenderWeaponVisual(0 / 0, false), false)
		assert.equal(LobbyLayoutRules.shouldRenderWeaponVisual(math.huge, false), false)
	end)
end
