--!strict
-- Repo-root relative sheet paths. scripts/run-tests.luau is launched from the repository root.

local fs = require("@lune/fs")
local BossCombatFSM = require("../../src/ReplicatedStorage/Shared/Rules/BossCombatFSM")
local CsvParser = require("../../src/ReplicatedStorage/Core/CsvParser")
local LobbyLayoutRules = require("../../src/ReplicatedStorage/Shared/Rules/LobbyLayoutRules")
local TargetSelectionRules = require("../../src/ReplicatedStorage/Shared/Rules/TargetSelectionRules")

local TABLE_ROOT = "src/ReplicatedStorage/Shared/Table/"
local HIT_ZONES = { Weak = true, Normal = true, Armored = true }

local function readRows(fileName: string): { { [string]: string } }
	local content = fs.readFile(TABLE_ROOT .. fileName) :: string
	return CsvParser.parseRows(content)
end

local function numberField(row: { [string]: string }, key: string): number
	local value = tonumber(row[key])
	if value == nil then
		error("missing number " .. key .. "=" .. tostring(row[key]), 2)
	end
	return value
end

local function constNumber(consts: { [string]: string }, key: string): number
	local value = tonumber(consts[key])
	if value == nil then
		error("missing const " .. key, 2)
	end
	return value
end

local function xzLength(point: { x: number, z: number }): number
	return math.sqrt(point.x * point.x + point.z * point.z)
end

local function hasEvent(events: { string }, name: string): boolean
	for _, eventName in events do
		if eventName == name then
			return true
		end
	end
	return false
end

return function(t: any)
	local assert = t.assert

	t.test("loads M4 sheets into a 12-plot lobby and 15 reactable boss floors", function()
		local constRows = readRows("ConstDataSheet.txt")
		local dungeonRows = readRows("DungeonDataSheet.txt")
		local partRows = readRows("BossPartDataSheet.txt")
		local patternRows = readRows("BossPatternDataSheet.txt")
		local monsterRows = readRows("MonsterDataSheet.txt")
		local itemRows = readRows("ItemDataSheet.txt")

		local consts: { [string]: string } = {}
		for _, row in constRows do
			consts[row.Key] = row.Value
		end
		local maxPlayers = constNumber(consts, "LobbyMaxPlayers")
		local centerDist = constNumber(consts, "LobbyPlotCenterDist")
		local sideLength = constNumber(consts, "LobbyPlotSideLength")
		local dummyOffset = constNumber(consts, "LobbyPlotDummyOffset")
		local dungeonSize = constNumber(consts, "DungeonSizeStuds")
		local floorCount = constNumber(consts, "DungeonFloorCount")
		local scaleDelay = constNumber(consts, "HpScaleDownDelaySec")
		local dodgeStart = constNumber(consts, "DodgeIFrameStartSec")
		assert.equal(maxPlayers, 12)
		assert.equal(centerDist, 170)
		assert.equal(sideLength, 50)
		assert.equal(dummyOffset, 74)
		assert.equal(dungeonSize, 500)
		assert.equal(floorCount, 15)
		assert.equal(scaleDelay, 10)

		local plots = LobbyLayoutRules.computeAllPlots({
			maxPlayers = maxPlayers,
			plotCenterDist = centerDist,
			plotSideLength = sideLength,
			dummyOffset = dummyOffset,
		})
		assert.equal(#plots, 12)
		assert.truthy(LobbyLayoutRules.checkPlotsNonOverlapping(plots, sideLength))
		for _, plot in plots do
			assert.near(xzLength(plot.plotCenter), centerDist)
			assert.near(xzLength(plot.dummyPos), centerDist - dummyOffset)
			local length = xzLength(plot.plotCenter)
			local dot = plot.facingToOrigin.x * (-plot.plotCenter.x / length)
				+ plot.facingToOrigin.z * (-plot.plotCenter.z / length)
			assert.near(dot, 1, 1e-9)
			assert.near(plot.dummyFacing.x, plot.facingToOrigin.x)
			assert.near(plot.dummyFacing.z, plot.facingToOrigin.z)
		end

		local monsters: { [number]: { [string]: string } } = {}
		for _, row in monsterRows do
			monsters[numberField(row, "Id")] = row
		end
		local items: { [number]: boolean } = {}
		for _, row in itemRows do
			items[numberField(row, "Id")] = true
		end

		assert.equal(#dungeonRows, 15)
		local seenFloors: { [number]: boolean } = {}
		for _, row in dungeonRows do
			local floor = numberField(row, "Floor")
			seenFloors[floor] = true
			assert.equal(row.OriginY, nil)
			assert.equal(row.EntryMode, if floor == 1 then "Solo" else "Party")
			assert.equal(numberField(row, "BossArenaDiameter"), 150)
			assert.equal(numberField(row, "PortalToBossDist"), 180)
			assert.equal(numberField(row, "MaxPlayers"), constNumber(consts, "DungeonMaxPlayers"))
			local bossId = numberField(row, "BossMonsterId")
			local boss = monsters[bossId]
			assert.truthy(boss ~= nil, "dungeon boss " .. tostring(bossId))
			assert.equal(string.upper(boss.IsBoss), "TRUE")
			assert.equal(numberField(row, "HpMult2P"), 1.7)
			assert.equal(numberField(row, "HpMult3P"), 2.4)
			assert.equal(numberField(row, "HpMult4P"), 3.2)
		end
		for floor = 1, 15 do
			assert.truthy(seenFloors[floor], "floor " .. tostring(floor))
		end

		local partsByMonster: { [number]: { any } } = {}
		local partIds: { [string]: boolean } = {}
		for _, row in partRows do
			local monsterId = numberField(row, "MonsterId")
			local boss = monsters[monsterId]
			assert.truthy(boss ~= nil and string.upper(boss.IsBoss) == "TRUE", row.BreakPartId)
			local rewardId = numberField(row, "BreakRewardItemId")
			if rewardId > 0 then
				assert.truthy(items[rewardId] == true, "reward " .. tostring(rewardId))
			else
				assert.equal(numberField(row, "BreakThresholdRatio"), 0)
			end
			assert.truthy(HIT_ZONES[row.HitZone] == true, row.HitZone)
			local key = tostring(monsterId) .. ":" .. row.BreakPartId
			assert.falsy(partIds[key], key)
			partIds[key] = true
			local part = {
				breakPartId = row.BreakPartId,
				hitZone = row.HitZone,
				hitZoneMult = numberField(row, "HitZoneMult"),
				breakThresholdRatio = numberField(row, "BreakThresholdRatio"),
				breakRewardItemId = rewardId,
				breakRewardCount = numberField(row, "BreakRewardCount"),
			}
			if partsByMonster[monsterId] == nil then
				partsByMonster[monsterId] = {}
			end
			table.insert(partsByMonster[monsterId], part)
		end

		local patterns = {}
		local patternIds: { [number]: boolean } = {}
		for _, row in patternRows do
			local id = numberField(row, "Id")
			assert.falsy(patternIds[id], "duplicate pattern " .. tostring(id))
			patternIds[id] = true
			local monsterId = numberField(row, "MonsterId")
			local boss = monsters[monsterId]
			assert.truthy(boss ~= nil and string.upper(boss.IsBoss) == "TRUE", row.PatternCode)
			local telegraph = numberField(row, "TelegraphSec")
			local hitStart = numberField(row, "HitStartSec")
			local hitEnd = numberField(row, "HitEndSec")
			local recovery = numberField(row, "RecoveryEndSec")
			assert.truthy(telegraph >= 0.45, row.PatternCode)
			assert.truthy(telegraph > dodgeStart, row.PatternCode)
			assert.truthy(hitStart >= telegraph, row.PatternCode)
			assert.truthy(hitStart < hitEnd and hitEnd < recovery, row.PatternCode)
			assert.truthy(row.AnimClipName ~= nil and row.AnimClipName ~= "", row.PatternCode)
			table.insert(patterns, {
				id = id,
				patternCode = row.PatternCode,
				weight = numberField(row, "Weight"),
				minRange = numberField(row, "MinRange"),
				maxRange = numberField(row, "MaxRange"),
				telegraphSec = telegraph,
				hitStartSec = hitStart,
				hitEndSec = hitEnd,
				recoveryEndSec = recovery,
				damageMult = numberField(row, "DamageMult"),
				targetThreatWeight = numberField(row, "TargetThreatWeight"),
				targetDistWeight = numberField(row, "TargetDistWeight"),
				animClipName = row.AnimClipName,
				monsterId = monsterId,
			})
		end
		assert.truthy(#patterns >= 1)
		assert.truthy(#(partsByMonster[101] or {}) >= 1)

		local ash = monsters[101]
		local ashHp = numberField(ash, "BaseHP")
		local ashParts = partsByMonster[101]
		local partsById = {}
		for _, part in ashParts do
			partsById[part.breakPartId] = part
		end
		local boss = BossCombatFSM.createInitial(
			ashHp,
			numberField(ash, "StunThreshold"),
			numberField(ash, "KnockdownThreshold"),
			ashParts
		)
		assert.equal(
			boss.parts.Tail.threshold,
			math.max(1, math.floor(ashHp * partsById.Tail.breakThresholdRatio + 0.5))
		)
		local hornBreak = BossCombatFSM.applyHit(boss, {
			damage = 100,
			stunDamage = 0,
			knockdownDamage = 0,
			partBreakDamage = boss.parts.Tail.threshold,
			partId = "Tail",
		}, partsById)
		assert.near(hornBreak.appliedHpDamage, 100 * partsById.Tail.hitZoneMult)
		assert.equal(hornBreak.brokenPartId, "Tail")
		assert.equal(hornBreak.bonusDrop.itemId, partsById.Tail.breakRewardItemId)
		assert.equal(hornBreak.bonusDrop.count, partsById.Tail.breakRewardCount)
		assert.truthy(items[hornBreak.bonusDrop.itemId])

		for _, bossPattern in patterns do
			local started = BossCombatFSM.startPattern(boss, bossPattern)
			assert.equal(started.phase, "Telegraph")
			local activeState, activeEvents = BossCombatFSM.step(started, bossPattern.hitStartSec)
			assert.equal(activeState.phase, "Active")
			assert.truthy(hasEvent(activeEvents, "HitStart"))
			local idleState, idleEvents = BossCombatFSM.step(started, bossPattern.recoveryEndSec)
			assert.equal(idleState.phase, "Idle")
			assert.truthy(hasEvent(idleEvents, "HitEnd"))
			local distance = (bossPattern.minRange + bossPattern.maxRange) / 2
			local chosen = BossCombatFSM.choosePattern(patterns, distance, function()
				return 0
			end)
			assert.truthy(chosen ~= nil)
			assert.truthy(chosen.minRange <= distance and distance <= chosen.maxRange)
		end

		local opener = patterns[1]
		local picked = TargetSelectionRules.selectTarget({
			{
				userId = 1,
				distance = opener.maxRange,
				recentThreat = 0,
				alive = true,
			},
			{
				userId = 2,
				distance = 0,
				recentThreat = 100,
				alive = true,
			},
			{
				userId = 3,
				distance = 0,
				recentThreat = 9999,
				alive = false,
			},
		}, {
			baseWeight = 10,
			threatWeight = opener.targetThreatWeight,
			distWeight = opener.targetDistWeight,
			maxRange = opener.maxRange,
		}, function()
			return 0.99
		end)
		assert.equal(picked, 2)
	end)

	t.test("multi-dt timelines keep identical HitStart/HitEnd counts including mid-cast Enrage", function()
		local patternRows = readRows("BossPatternDataSheet.txt")
		local claw = nil
		for _, row in patternRows do
			if row.PatternCode == "ClawSwipe" and numberField(row, "MonsterId") == 106 then
				claw = {
					id = numberField(row, "Id"),
					patternCode = row.PatternCode,
					weight = numberField(row, "Weight"),
					minRange = numberField(row, "MinRange"),
					maxRange = numberField(row, "MaxRange"),
					telegraphSec = numberField(row, "TelegraphSec"),
					hitStartSec = numberField(row, "HitStartSec"),
					hitEndSec = numberField(row, "HitEndSec"),
					recoveryEndSec = numberField(row, "RecoveryEndSec"),
					damageMult = numberField(row, "DamageMult"),
					targetThreatWeight = numberField(row, "TargetThreatWeight"),
					targetDistWeight = numberField(row, "TargetDistWeight"),
					animClipName = row.AnimClipName,
				}
				break
			end
		end
		assert.truthy(claw ~= nil)

		local function countTimeline(dt: number, enrageMidCast: boolean): (number, number)
			local boss = BossCombatFSM.createInitial(4500, 250, 320, {}, {
				enrageHpRatio = 0.4,
				enrageSpeedMult = 1.15,
			})
			local state = BossCombatFSM.startPattern(boss, claw)
			local hitStarts = 0
			local hitEnds = 0
			local elapsed = 0
			local enraged = false
			while state.phase ~= "Idle" and elapsed < 20 do
				if enrageMidCast and not enraged and state.phaseElapsed >= 0.2 then
					local dropped = BossCombatFSM.applyHit(state, {
						damage = 4500 * 0.61,
						stunDamage = 0,
						knockdownDamage = 0,
						partBreakDamage = 0,
					}, {})
					assert.truthy(dropped.triggeredEnrage)
					state = dropped.state
					enraged = true
				end
				local nextState, events = BossCombatFSM.step(state, dt)
				if hasEvent(events, "HitStart") then
					hitStarts += 1
				end
				if hasEvent(events, "HitEnd") then
					hitEnds += 1
				end
				state = nextState
				elapsed += dt
			end
			return hitStarts, hitEnds
		end

		local startA, endA = countTimeline(0.05, false)
		local startB, endB = countTimeline(0.016, false)
		assert.equal(startA, 1)
		assert.equal(endA, 1)
		assert.equal(startB, startA)
		assert.equal(endB, endA)

		local startC, endC = countTimeline(0.05, true)
		local startD, endD = countTimeline(0.016, true)
		assert.equal(startC, 1)
		assert.equal(endC, 1)
		assert.equal(startD, startC)
		assert.equal(endD, endC)
	end)

	t.test("legacy Vulnerable hits still grant rewards and expose the six damage states", function()
		local boss = BossCombatFSM.createInitial(4500, 250, 320, {})
		local result = BossCombatFSM.applyHit(boss, {
			damage = 10,
			stunDamage = 0,
			knockdownDamage = 0,
			partBreakDamage = 0,
		}, {})
		assert.equal(result.damageState, "Vulnerable")
		assert.truthy(result.grantHitRewards)
		assert.equal(result.reflectedDamage, 0)
		assert.equal(BossCombatFSM.resolveDamageState(boss), "Vulnerable")
	end)
end
