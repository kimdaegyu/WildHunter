--!strict
-- Repo-root relative sheet paths. scripts/run-tests.luau is launched from the repository root.

local fs = require("@lune/fs")
local BossCombatFSM = require("../../src/ReplicatedStorage/Shared/Rules/BossCombatFSM")
local BossMultiStageRules = require("../../src/ReplicatedStorage/Shared/Rules/BossMultiStageRules")
local BossNeutralComboRules = require("../../src/ReplicatedStorage/Shared/Rules/BossNeutralComboRules")
local BossNeutralHabitRules = require("../../src/ReplicatedStorage/Shared/Rules/BossNeutralHabitRules")
local CsvParser = require("../../src/ReplicatedStorage/Core/CsvParser")
local DungeonTableLoader = require("../../src/ReplicatedStorage/Shared/Config/DungeonTableLoader")
local DungeonRuntimeDomain = require("../../src/ServerScriptService/Server/Domain/DungeonRuntimeDomain")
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
			if row.PatternCode == "N02" and numberField(row, "MonsterId") == 113 then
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

	t.test("MonsterDataSheet multiplier columns default to 1 and loader falls back on invalid values", function()
		local monsterRows = readRows("MonsterDataSheet.txt")
		assert.truthy(#monsterRows > 0)
		local roster: { [string]: { [string]: string } } = {
			["101"] = {
				PatternCastSpeedMult = "1.05",
				ChargeWidthMult = "1",
				ChargeSpeedMult = "1",
				AttackIntervalMult = "0.95",
				RecoveryMult = "1",
			},
			["102"] = {
				PatternCastSpeedMult = "1.05",
				ChargeWidthMult = "0.9",
				ChargeSpeedMult = "1.15",
				AttackIntervalMult = "0.85",
				RecoveryMult = "0.95",
			},
			["103"] = {
				PatternCastSpeedMult = "1.05",
				ChargeWidthMult = "1",
				ChargeSpeedMult = "1",
				AttackIntervalMult = "0.9",
				RecoveryMult = "0.95",
			},
			["104"] = {
				PatternCastSpeedMult = "1",
				ChargeWidthMult = "1.15",
				ChargeSpeedMult = "1.05",
				AttackIntervalMult = "1",
				RecoveryMult = "1.05",
			},
			["105"] = {
				PatternCastSpeedMult = "0.95",
				ChargeWidthMult = "1.2",
				ChargeSpeedMult = "0.95",
				AttackIntervalMult = "1.05",
				RecoveryMult = "1.1",
			},
			["106"] = {
				PatternCastSpeedMult = "0.9",
				ChargeWidthMult = "1",
				ChargeSpeedMult = "1",
				AttackIntervalMult = "1.15",
				RecoveryMult = "1.2",
			},
			["107"] = {
				PatternCastSpeedMult = "1",
				ChargeWidthMult = "1.3",
				ChargeSpeedMult = "1",
				AttackIntervalMult = "1",
				RecoveryMult = "1.05",
			},
			["108"] = {
				PatternCastSpeedMult = "1.1",
				ChargeWidthMult = "1",
				ChargeSpeedMult = "1",
				AttackIntervalMult = "0.75",
				RecoveryMult = "1",
			},
			["109"] = {
				PatternCastSpeedMult = "1.05",
				ChargeWidthMult = "1.1",
				ChargeSpeedMult = "1.08",
				AttackIntervalMult = "0.9",
				RecoveryMult = "1",
			},
			["110"] = {
				PatternCastSpeedMult = "0.95",
				ChargeWidthMult = "1.6",
				ChargeSpeedMult = "0.9",
				AttackIntervalMult = "1.1",
				RecoveryMult = "1.1",
			},
			["111"] = {
				PatternCastSpeedMult = "0.95",
				ChargeWidthMult = "1",
				ChargeSpeedMult = "1",
				AttackIntervalMult = "1.1",
				RecoveryMult = "1.15",
			},
			["112"] = {
				PatternCastSpeedMult = "1",
				ChargeWidthMult = "1",
				ChargeSpeedMult = "1",
				AttackIntervalMult = "1.05",
				RecoveryMult = "1.1",
			},
			["113"] = {
				PatternCastSpeedMult = "0.95",
				ChargeWidthMult = "1",
				ChargeSpeedMult = "1",
				AttackIntervalMult = "1.1",
				RecoveryMult = "1.15",
			},
			["114"] = {
				PatternCastSpeedMult = "0.9",
				ChargeWidthMult = "1.8",
				ChargeSpeedMult = "0.8",
				AttackIntervalMult = "1.2",
				RecoveryMult = "1.4",
			},
			["115"] = {
				PatternCastSpeedMult = "1.15",
				ChargeWidthMult = "1.2",
				ChargeSpeedMult = "1.2",
				AttackIntervalMult = "0.8",
				RecoveryMult = "0.95",
			},
		}
		for _, row in monsterRows do
			local want = roster[row.Id]
			if want ~= nil then
				assert.equal(row.PatternCastSpeedMult, want.PatternCastSpeedMult)
				assert.equal(row.ChargeWidthMult, want.ChargeWidthMult)
				assert.equal(row.ChargeSpeedMult, want.ChargeSpeedMult)
				assert.equal(row.AttackIntervalMult, want.AttackIntervalMult)
				assert.equal(row.RecoveryMult, want.RecoveryMult)
			else
				assert.equal(row.PatternCastSpeedMult, "1")
				assert.equal(row.ChargeWidthMult, "1")
				assert.equal(row.ChargeSpeedMult, "1")
				assert.equal(row.AttackIntervalMult, "1")
				assert.equal(row.RecoveryMult, "1")
			end
		end

		local tables = {
			consts = readRows("ConstDataSheet.txt"),
			dungeons = readRows("DungeonDataSheet.txt"),
			monsters = monsterRows,
			bossParts = readRows("BossPartDataSheet.txt"),
			bossPatterns = readRows("BossPatternDataSheet.txt"),
			mobWeapons = readRows("MobWeaponDataSheet.txt"),
		}
		local loaded = DungeonTableLoader.build(tables)
		local loadedRoster: { [number]: { number } } = {
			[101] = { 1.05, 1.00, 1.00, 0.95, 1.00 },
			[102] = { 1.05, 0.90, 1.15, 0.85, 0.95 },
			[103] = { 1.05, 1.00, 1.00, 0.90, 0.95 },
			[104] = { 1.00, 1.15, 1.05, 1.00, 1.05 },
			[105] = { 0.95, 1.20, 0.95, 1.05, 1.10 },
			[106] = { 0.90, 1.00, 1.00, 1.15, 1.20 },
			[107] = { 1.00, 1.30, 1.00, 1.00, 1.05 },
			[108] = { 1.10, 1.00, 1.00, 0.75, 1.00 },
			[109] = { 1.05, 1.10, 1.08, 0.90, 1.00 },
			[110] = { 0.95, 1.60, 0.90, 1.10, 1.10 },
			[111] = { 0.95, 1.00, 1.00, 1.10, 1.15 },
			[112] = { 1.00, 1.00, 1.00, 1.05, 1.10 },
			[113] = { 0.95, 1.00, 1.00, 1.10, 1.15 },
			[114] = { 0.90, 1.80, 0.80, 1.20, 1.40 },
			[115] = { 1.15, 1.20, 1.20, 0.80, 0.95 },
		}
		for id, monster in loaded.monstersById do
			local want = loadedRoster[id]
			if want ~= nil then
				assert.near(monster.patternCastSpeedMult, want[1], 1e-9, "patternCast " .. tostring(id))
				assert.near(monster.chargeWidthMult, want[2], 1e-9, "chargeWidth " .. tostring(id))
				assert.near(monster.chargeSpeedMult, want[3], 1e-9, "chargeSpeed " .. tostring(id))
				assert.near(monster.attackIntervalMult, want[4], 1e-9, "interval " .. tostring(id))
				assert.near(monster.recoveryMult, want[5], 1e-9, "recovery " .. tostring(id))
			else
				assert.equal(monster.patternCastSpeedMult, 1, "patternCast " .. tostring(id))
				assert.equal(monster.chargeWidthMult, 1, "chargeWidth " .. tostring(id))
				assert.equal(monster.chargeSpeedMult, 1, "chargeSpeed " .. tostring(id))
				assert.equal(monster.attackIntervalMult, 1, "interval " .. tostring(id))
				assert.equal(monster.recoveryMult, 1, "recovery " .. tostring(id))
			end
		end
		assert.equal(loaded.monstersById[100].attackSpeedMult, 0.9)
		assert.equal(loaded.monstersById[108].attackSpeedMult, 1.20)
		assert.equal(loaded.monstersById[114].attackSpeedMult, 0.85)
		assert.equal(loaded.monstersById[115].attackSpeedMult, 1.25)

		local mutated = table.clone(monsterRows[1])
		mutated.PatternCastSpeedMult = "NaN"
		mutated.ChargeWidthMult = "0"
		mutated.ChargeSpeedMult = "-2"
		mutated.AttackIntervalMult = "Inf"
		mutated.RecoveryMult = ""
		local fallback = DungeonTableLoader.build({
			consts = tables.consts,
			dungeons = tables.dungeons,
			monsters = { mutated },
			bossParts = tables.bossParts,
			bossPatterns = tables.bossPatterns,
			mobWeapons = tables.mobWeapons,
		})
		local parsed = fallback.monstersById[tonumber(mutated.Id) :: number]
		assert.equal(parsed.patternCastSpeedMult, 1)
		assert.equal(parsed.chargeWidthMult, 1)
		assert.equal(parsed.chargeSpeedMult, 1)
		assert.equal(parsed.attackIntervalMult, 1)
		assert.equal(parsed.recoveryMult, 1)

		local moss = loaded.monstersById[1]
		local profile = DungeonTableLoader.resolveMobCombatProfile(moss, loaded.mobWeaponsById)
		local faster = table.clone(moss)
		faster.attackSpeedMult = 2
		faster.patternCastSpeedMult = 4
		faster.chargeWidthMult = 3
		local fasterProfile = DungeonTableLoader.resolveMobCombatProfile(faster, loaded.mobWeaponsById)
		assert.near(fasterProfile.attackCooldownSec, profile.attackCooldownSec / 2, 1e-9)
		assert.near(fasterProfile.attackDurationSec, profile.attackDurationSec / 2, 1e-9)
	end)

	t.test("multiplier identity keeps boss, tutorial, and structured timelines identical to baseline", function()
		local patternRows = readRows("BossPatternDataSheet.txt")
		local codesByMonster: { [number]: { string } } = {}
		for _, row in patternRows do
			local monsterId = numberField(row, "MonsterId")
			local list = codesByMonster[monsterId]
			if list == nil then
				list = {}
				codesByMonster[monsterId] = list
			end
			table.insert(list, row.PatternCode)
		end

		local function ctx(overrides: { [string]: any }?): any
			local value = {
				resetSeq = 1,
				castId = 1,
				originX = 0,
				originZ = 0,
				dirX = 0,
				dirZ = 1,
				floorY = 0,
				startServerTime = 10,
				baseDamage = 100,
				arenaShape = "Circle",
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

		local function fingerprint(plan: any): string
			local parts = {
				plan.resolvedVariant,
				tostring(plan.recoveryEndServerTime),
				tostring(plan.exhaustedDurationSec),
			}
			for _, blueprint in plan.stages do
				local stage = blueprint.stage
				table.insert(parts, tostring(stage.hitStartServerTime))
				table.insert(parts, tostring(stage.hitEndServerTime))
				table.insert(parts, tostring(stage.lockAtServerTime))
				table.insert(parts, tostring(stage.geometry.width or stage.geometry.radius or 0))
				table.insert(parts, tostring(stage.geometry.length or 0))
			end
			return table.concat(parts, "|")
		end

		local identity = {
			neutralSpeedMult = 1,
			patternCastSpeedMult = 1,
			chargeWidthMult = 1,
			chargeSpeedMult = 1,
			recoveryMult = 1,
		}
		local invalid = {
			neutralSpeedMult = 0 / 0,
			patternCastSpeedMult = math.huge,
			chargeWidthMult = 0,
			chargeSpeedMult = -1,
			recoveryMult = 0,
		}

		for monsterId = 100, 115 do
			local codes = codesByMonster[monsterId] or {}
			for _, code in codes do
				if BossMultiStageRules.isStructuredPattern(code) then
					local baseline = BossMultiStageRules.buildCastPlan(code, ctx({ monsterId = monsterId }))
					assert.truthy(baseline ~= nil, code)
					local same = BossMultiStageRules.buildCastPlan(
						code,
						ctx({
							monsterId = monsterId,
							neutralSpeedMult = identity.neutralSpeedMult,
							patternCastSpeedMult = identity.patternCastSpeedMult,
							chargeWidthMult = identity.chargeWidthMult,
							chargeSpeedMult = identity.chargeSpeedMult,
							recoveryMult = identity.recoveryMult,
						})
					)
					local bad = BossMultiStageRules.buildCastPlan(
						code,
						ctx({
							monsterId = monsterId,
							neutralSpeedMult = invalid.neutralSpeedMult,
							patternCastSpeedMult = invalid.patternCastSpeedMult,
							chargeWidthMult = invalid.chargeWidthMult,
							chargeSpeedMult = invalid.chargeSpeedMult,
							recoveryMult = invalid.recoveryMult,
						})
					)
					assert.equal(fingerprint(same), fingerprint(baseline), code .. " identity")
					assert.equal(fingerprint(bad), fingerprint(baseline), code .. " invalid")
				end
			end
		end
	end)

	t.test(
		"single-timeline FSM sync prevents double speed multiplication and matches N06 dash lerp duration",
		function()
			local monster: DungeonTableLoader.MonsterConfig = {
				id = 110,
				nameKey = "Monster.Stage10Boss.Name",
				isBoss = true,
				baseHp = 340000,
				baseDamage = 530,
				goldReward = 1,
				expReward = 1,
				stunThreshold = 3752,
				knockdownThreshold = 4807,
				chaseSpeed = 22,
				captureCageId = 514,
				respawnSec = 10,
				dropTable = {},
				modelPath = "Stage10/Boss",
				attackRange = 12,
				aggroRange = 80,
				enrageHpRatio = 0.4,
				enrageSpeedMult = 1.25,
				enrageDamageMult = 1.2,
				attackSpeedMult = 1.20,
				patternCastSpeedMult = 1.15,
				chargeWidthMult = 1.60,
				chargeSpeedMult = 1.50,
				attackIntervalMult = 1,
				recoveryMult = 1.25,
			}
			local mults = DungeonRuntimeDomain.resolveBossCastPlanMultipliers(monster)
			assert.near(mults.neutralSpeedMult, 1.20, 1e-9)
			assert.near(mults.patternCastSpeedMult, 1.15, 1e-9)
			assert.near(mults.chargeWidthMult, 1.60, 1e-9)
			assert.near(mults.chargeSpeedMult, 1.50, 1e-9)
			assert.near(mults.recoveryMult, 1.25, 1e-9)

			local startTime = 10.0
			local plan = BossMultiStageRules.buildCastPlan("N06", {
				resetSeq = 1,
				castId = 7,
				originX = 0,
				originZ = 0,
				dirX = 0,
				dirZ = 1,
				floorY = 0,
				startServerTime = startTime,
				baseDamage = 530,
				arenaShape = "Circle",
				arenaRadius = 75,
				arenaCenterX = 0,
				arenaCenterZ = 0,
				monsterId = 110,
				isEnraged = true,
				neutralSpeedMult = mults.neutralSpeedMult,
				patternCastSpeedMult = mults.patternCastSpeedMult,
				chargeWidthMult = mults.chargeWidthMult,
				chargeSpeedMult = mults.chargeSpeedMult,
				recoveryMult = mults.recoveryMult,
			}) :: BossMultiStageRules.CastPlan
			assert.truthy(plan ~= nil)
			assert.equal(plan.syncFsmTiming, true)

			local stage = plan.stages[1].stage
			local expectedWindup = stage.hitStartServerTime - startTime
			local expectedDashDur = stage.hitEndServerTime - stage.hitStartServerTime
			local expectedTotalDur = plan.recoveryEndServerTime - startTime

			local boss = BossCombatFSM.createInitial(340000, 3752, 4807, {}, {
				enrageHpRatio = 0.4,
				enrageSpeedMult = 1.25,
			})
			boss.isEnraged = true
			local rawPattern: BossCombatFSM.BossPatternConfig = {
				id = 1006,
				patternCode = "N06",
				weight = 30,
				minRange = 10,
				maxRange = 36,
				telegraphSec = 0.90,
				hitStartSec = 0.90,
				hitEndSec = 1.45,
				recoveryEndSec = 3.25,
				damageMult = 1.35,
				targetThreatWeight = 1.0,
				targetDistWeight = 1.0,
				animClipName = "Boss_102_P002_Charge",
				moveDist = 32,
				moveStartSec = 0.90,
				moveEndSec = 1.45,
				preserveTimingFloors = false,
			}
			boss = BossCombatFSM.startPattern(boss, rawPattern)

			local sync = DungeonRuntimeDomain.syncActivePatternWithCastPlan(boss, plan, startTime, mults)
			assert.equal(sync.synced, true)
			assert.near(sync.dashDurationSec :: number, expectedDashDur, 1e-9)
			assert.truthy(boss.activePattern ~= nil)
			local live = boss.activePattern :: BossCombatFSM.BossPatternConfig
			assert.equal(live.preserveTimingFloors, true, "synced CastPlan locks FSM clock to 1.0x")
			assert.equal(live.moveDist, nil, "N06 incremental FSM move cleared in favor of dash lerp")
			assert.near(live.telegraphSec, expectedWindup, 1e-6)
			assert.near(live.hitStartSec, expectedWindup, 1e-6)
			assert.near(live.hitEndSec, expectedWindup + expectedDashDur, 1e-6)
			assert.near(live.recoveryEndSec, expectedTotalDur, 1e-6)

			-- Step enraged boss at dt = 0.01s; verify HitStart, HitEnd, and Idle match CastPlan with ZERO double speed-up.
			local hitStartAt: number? = nil
			local hitEndAt: number? = nil
			local idleAt: number? = nil
			local elapsed = 0
			local dt = 0.01
			while elapsed < 10 and boss.phase ~= "Idle" do
				elapsed += dt
				local nextBoss, events = BossCombatFSM.step(boss, dt)
				for _, ev in events do
					if ev == "HitStart" and hitStartAt == nil then
						hitStartAt = elapsed
					elseif ev == "HitEnd" and hitEndAt == nil then
						hitEndAt = elapsed
					end
				end
				boss = nextBoss
				if boss.phase == "Idle" then
					idleAt = elapsed
				end
			end
			assert.truthy(hitStartAt ~= nil and hitEndAt ~= nil and idleAt ~= nil)
			assert.near(
				hitStartAt :: number,
				expectedWindup,
				dt + 1e-6,
				"HitStart matches CastPlan without enrage double-mult"
			)
			assert.near(
				hitEndAt :: number,
				expectedWindup + expectedDashDur,
				dt + 1e-6,
				"HitEnd matches N06 dash duration"
			)
			assert.near(
				idleAt :: number,
				expectedTotalDur,
				dt + 1e-6,
				"RecoveryEnd matches CastPlan recoveryEndServerTime"
			)
		end
	)

	t.test("pilot combo timelines N17/N18/N16/N20 sync with FSM without double speed multiplication", function()
		local loaded = DungeonTableLoader.build({
			consts = readRows("ConstDataSheet.txt"),
			dungeons = readRows("DungeonDataSheet.txt"),
			monsters = readRows("MonsterDataSheet.txt"),
			bossParts = readRows("BossPartDataSheet.txt"),
			bossPatterns = readRows("BossPatternDataSheet.txt"),
		})
		local pilotCombos = {
			{ monsterId = 106, code = "N11", steps = { "N02", "N03" } },
			{ monsterId = 104, code = "N12", steps = { "N06", "N05" } },
			{ monsterId = 101, code = "N13", steps = { "N08", "N07" } },
			{ monsterId = 109, code = "N14", steps = { "N04", "N06" } },
			{ monsterId = 114, code = "N15", steps = { "N09", "N07" } },
			{ monsterId = 113, code = "N19", steps = { "N03", "N09" } },
			{ monsterId = 102, code = "N17", steps = { "N01", "N08" } },
			{ monsterId = 107, code = "N18", steps = { "N06", "N06" } },
			{ monsterId = 110, code = "N16", steps = { "N10", "N06" } },
			{ monsterId = 115, code = "N20", steps = { "N01", "N08", "N06" } },
		}
		for _, entry in pilotCombos do
			local monster = loaded.monstersById[entry.monsterId]
			local mults = DungeonRuntimeDomain.resolveBossCastPlanMultipliers(monster)
			local startTime = 10.0
			local plan = BossMultiStageRules.buildCastPlan(entry.code, {
				resetSeq = 1,
				castId = 11,
				originX = 0,
				originZ = 0,
				dirX = 0,
				dirZ = 1,
				floorY = 0,
				startServerTime = startTime,
				baseDamage = monster.baseDamage,
				arenaShape = "Circle",
				arenaRadius = 75,
				arenaCenterX = 0,
				arenaCenterZ = 0,
				monsterId = entry.monsterId,
				isEnraged = true,
				neutralSpeedMult = mults.neutralSpeedMult,
				patternCastSpeedMult = mults.patternCastSpeedMult,
				chargeWidthMult = mults.chargeWidthMult,
				chargeSpeedMult = mults.chargeSpeedMult,
				recoveryMult = mults.recoveryMult,
				comboSteps = entry.steps,
				comboRecoverySec = monster.comboRecoverySec,
			}) :: BossMultiStageRules.CastPlan
			assert.truthy(plan ~= nil, entry.code)
			assert.equal(plan.syncFsmTiming, true, entry.code)
			if entry.code == "N11" then
				assert.equal(#plan.stages, 2)
				assert.equal(plan.stages[2].stage.patternCode, "N03")
			elseif entry.code == "N12" then
				local filtered = BossMultiStageRules.filterStagesForBrokenParts(plan, { Tail = true }, startTime)
				assert.equal(#filtered.stages, 1)
			elseif entry.code == "N13" then
				assert.equal(#plan.stages, 1)
				assert.truthy(plan.stages[1].backstepStartServerTime ~= nil)
			end
			if entry.code == "N13" or entry.code == "N15" then
				assert.near(
					plan.leapArcEndServerTime :: number,
					plan.stages[#plan.stages].stage.hitStartServerTime,
					1e-6
				)
			end
			-- Verify monotonic timestamps across all combo stages.
			for idx, bp in plan.stages do
				local st = bp.stage
				assert.truthy(st.startServerTime <= st.lockAtServerTime, entry.code)
				assert.truthy(st.lockAtServerTime <= st.hitStartServerTime, entry.code)
				assert.truthy(st.hitStartServerTime <= st.hitEndServerTime, entry.code)
				if idx > 1 then
					assert.truthy(
						st.hitStartServerTime >= plan.stages[idx - 1].stage.hitStartServerTime,
						entry.code .. " monotonic hitStart"
					)
				end
			end
			local lastStage = plan.stages[#plan.stages].stage
			assert.truthy(plan.recoveryEndServerTime > lastStage.hitEndServerTime, entry.code)

			local boss = BossCombatFSM.createInitial(
				monster.baseHp,
				monster.stunThreshold,
				monster.knockdownThreshold,
				{},
				{
					enrageHpRatio = monster.enrageHpRatio,
					enrageSpeedMult = monster.enrageSpeedMult,
				}
			)
			boss.isEnraged = true
			local rawCombo: BossCombatFSM.BossPatternConfig = {
				id = 9000 + entry.monsterId,
				patternCode = entry.code,
				weight = 30,
				minRange = 0,
				maxRange = 36,
				telegraphSec = 0.5,
				hitStartSec = 0.5,
				hitEndSec = 1.0,
				recoveryEndSec = 2.5,
				damageMult = 1.0,
				targetThreatWeight = 1.0,
				targetDistWeight = 1.0,
				animClipName = "Boss_Common_Combo",
				patternCategory = "Combo",
				moveDist = 10,
				preserveTimingFloors = false,
			}
			boss = BossCombatFSM.startPattern(boss, rawCombo)
			local sync = DungeonRuntimeDomain.syncActivePatternWithCastPlan(boss, plan, startTime, mults)
			assert.equal(sync.synced, true, entry.code)
			assert.equal((boss.activePattern :: any).preserveTimingFloors, true, entry.code)
			assert.equal((boss.activePattern :: any).moveDist, nil, entry.code)
			assert.near(
				(boss.activePattern :: any).recoveryEndSec,
				plan.recoveryEndServerTime - startTime,
				1e-6,
				entry.code
			)
		end
	end)

	t.test("enrage preserves guaranteed recovery windows and whiff exposure extends recovery cleanly", function()
		local loaded = DungeonTableLoader.build({
			consts = readRows("ConstDataSheet.txt"),
			dungeons = readRows("DungeonDataSheet.txt"),
			monsters = readRows("MonsterDataSheet.txt"),
			bossParts = readRows("BossPartDataSheet.txt"),
			bossPatterns = readRows("BossPatternDataSheet.txt"),
		})

		local pilotIds = { 102, 107, 110, 115 }
		for _, monsterId in pilotIds do
			local monster = loaded.monstersById[monsterId]
			local mults = DungeonRuntimeDomain.resolveBossCastPlanMultipliers(monster)
			local normalPlan = BossMultiStageRules.buildCastPlan("N06", {
				resetSeq = 1,
				castId = 1,
				originX = 0,
				originZ = 0,
				dirX = 0,
				dirZ = 1,
				floorY = 0,
				startServerTime = 10,
				baseDamage = monster.baseDamage,
				arenaShape = "Circle",
				arenaRadius = 75,
				arenaCenterX = 0,
				arenaCenterZ = 0,
				monsterId = monsterId,
				isEnraged = false,
				neutralSpeedMult = mults.neutralSpeedMult,
				patternCastSpeedMult = mults.patternCastSpeedMult,
				chargeWidthMult = mults.chargeWidthMult,
				chargeSpeedMult = mults.chargeSpeedMult,
				recoveryMult = mults.recoveryMult,
			}) :: BossMultiStageRules.CastPlan
			local enragedPlan = BossMultiStageRules.buildCastPlan("N06", {
				resetSeq = 1,
				castId = 2,
				originX = 0,
				originZ = 0,
				dirX = 0,
				dirZ = 1,
				floorY = 0,
				startServerTime = 10,
				baseDamage = monster.baseDamage,
				arenaShape = "Circle",
				arenaRadius = 75,
				arenaCenterX = 0,
				arenaCenterZ = 0,
				monsterId = monsterId,
				isEnraged = true,
				neutralSpeedMult = mults.neutralSpeedMult,
				patternCastSpeedMult = mults.patternCastSpeedMult,
				chargeWidthMult = mults.chargeWidthMult,
				chargeSpeedMult = mults.chargeSpeedMult,
				recoveryMult = mults.recoveryMult,
			}) :: BossMultiStageRules.CastPlan

			local normalRec = normalPlan.recoveryEndServerTime - normalPlan.stages[1].stage.hitEndServerTime
			local enragedRec = enragedPlan.recoveryEndServerTime - enragedPlan.stages[1].stage.hitEndServerTime
			assert.truthy(
				enragedRec >= normalRec - 1e-6,
				"enrage never shrinks guaranteed recovery for monster " .. tostring(monsterId)
			)

			local whiffRes = BossCombatFSM.resolveAttackOutcomeExposure(
				"AllMissed",
				enragedRec,
				DungeonRuntimeDomain.WHIFF_BONUS_EXPOSURE_SEC_BY_PATTERN.N06,
				BossCombatFSM.WALL_CRASH_STUN_SEC
			)
			local hitAnyRes = BossCombatFSM.resolveAttackOutcomeExposure(
				"HitAny",
				enragedRec,
				DungeonRuntimeDomain.WHIFF_BONUS_EXPOSURE_SEC_BY_PATTERN.N06,
				BossCombatFSM.WALL_CRASH_STUN_SEC
			)
			local wallRes = BossCombatFSM.resolveAttackOutcomeExposure(
				"WallCrash",
				enragedRec,
				DungeonRuntimeDomain.WHIFF_BONUS_EXPOSURE_SEC_BY_PATTERN.N06,
				BossCombatFSM.WALL_CRASH_STUN_SEC
			)
			assert.near(whiffRes.totalRecoverySec, enragedRec + 0.55, 1e-6)
			assert.near(hitAnyRes.totalRecoverySec, enragedRec, 1e-6)
			assert.near(wallRes.totalRecoverySec, enragedRec + BossCombatFSM.WALL_CRASH_STUN_SEC, 1e-6)
		end
	end)

	t.test(
		"full roster timelines honor floors, B8 vs B14 contrast, B14 shrunk-arena escape, and Tutorial immutability",
		function()
			local loaded = DungeonTableLoader.build({
				consts = readRows("ConstDataSheet.txt"),
				dungeons = readRows("DungeonDataSheet.txt"),
				monsters = readRows("MonsterDataSheet.txt"),
				bossParts = readRows("BossPartDataSheet.txt"),
				bossPatterns = readRows("BossPatternDataSheet.txt"),
			})
			local tutorial = loaded.monstersById[100]
			assert.equal(tutorial.attackSpeedMult, 0.9)
			assert.equal(tutorial.patternCastSpeedMult, 1)
			assert.equal(tutorial.chargeWidthMult, 1)
			assert.equal(tutorial.chargeSpeedMult, 1)
			assert.equal(tutorial.attackIntervalMult, 1)
			assert.equal(tutorial.recoveryMult, 1)
			assert.equal(tutorial.maxComboCount, 1)
			assert.falsy(BossCombatFSM.shouldApplyAimLeadTime(100))

			local function planFor(
				monsterId: number,
				code: string,
				extra: { [string]: any }?
			): BossMultiStageRules.CastPlan
				local monster = loaded.monstersById[monsterId]
				local ctx: { [string]: any } = {
					resetSeq = 1,
					castId = 1,
					originX = 0,
					originZ = 0,
					dirX = 0,
					dirZ = 1,
					floorY = 0,
					startServerTime = 10,
					baseDamage = monster.baseDamage,
					arenaShape = "Circle",
					arenaRadius = 75,
					arenaCenterX = 0,
					arenaCenterZ = 0,
					monsterId = monsterId,
					neutralSpeedMult = monster.attackSpeedMult,
					patternCastSpeedMult = monster.patternCastSpeedMult,
					chargeWidthMult = monster.chargeWidthMult,
					chargeSpeedMult = monster.chargeSpeedMult,
					recoveryMult = monster.recoveryMult,
				}
				if extra ~= nil then
					for key, value in extra do
						ctx[key] = value
					end
				end
				local plan, err = BossMultiStageRules.buildCastPlan(code, ctx :: any)
				assert.equal(err, nil, code .. " " .. tostring(monsterId))
				return plan :: BossMultiStageRules.CastPlan
			end

			for monsterId = 100, 115 do
				local codes = loaded.bossPatternsByMonsterId[monsterId]
				if codes ~= nil then
					for _, pattern in codes do
						if BossMultiStageRules.isStructuredPattern(pattern.patternCode) then
							local plan = planFor(monsterId, pattern.patternCode)
							for index, blueprint in plan.stages do
								local stage = blueprint.stage
								assert.truthy(stage.startServerTime <= stage.lockAtServerTime)
								assert.truthy(stage.lockAtServerTime <= stage.hitStartServerTime)
								assert.truthy(stage.hitStartServerTime <= stage.hitEndServerTime)
								if index == 1 then
									local windup = stage.hitStartServerTime - stage.startServerTime
									assert.truthy(windup >= 0.45 - 1e-6, pattern.patternCode .. " melee floor")
								end
							end
							local last = plan.stages[#plan.stages]
							assert.truthy(plan.recoveryEndServerTime >= last.stage.hitEndServerTime)
							if pattern.patternCode == "N06" or pattern.patternCode == "N01" then
								local recovery = plan.recoveryEndServerTime - last.stage.hitEndServerTime
								assert.truthy(recovery >= 1.40 - 1e-6, pattern.patternCode .. " punish floor")
							end
						end
					end
				end
			end

			local tutorialN01 = BossMultiStageRules.buildCastPlan("N01", {
				resetSeq = 1,
				castId = 1,
				originX = 0,
				originZ = 0,
				dirX = 0,
				dirZ = 1,
				floorY = 0,
				startServerTime = 10,
				baseDamage = tutorial.baseDamage,
				monsterId = 100,
			}) :: BossMultiStageRules.CastPlan
			local bareN01 = BossMultiStageRules.buildCastPlan("N01", {
				resetSeq = 1,
				castId = 1,
				originX = 0,
				originZ = 0,
				dirX = 0,
				dirZ = 1,
				floorY = 0,
				startServerTime = 10,
				baseDamage = tutorial.baseDamage,
			}) :: BossMultiStageRules.CastPlan
			assert.near(
				tutorialN01.stages[1].stage.lockAtServerTime,
				bareN01.stages[1].stage.lockAtServerTime,
				1e-9,
				"Tutorial lock stays unchanged"
			)

			local tiger = loaded.monstersById[108]
			local mammoth = loaded.monstersById[114]
			assert.near(tiger.attackSpeedMult, 1.20, 1e-9)
			assert.near(tiger.patternCastSpeedMult, 1.10, 1e-9)
			assert.near(tiger.attackIntervalMult, 0.75, 1e-9)
			assert.near(tiger.recoveryMult, 1.00, 1e-9)
			assert.near(mammoth.attackSpeedMult, 0.85, 1e-9)
			assert.near(mammoth.patternCastSpeedMult, 0.90, 1e-9)
			assert.near(mammoth.attackIntervalMult, 1.20, 1e-9)
			assert.near(mammoth.recoveryMult, 1.40, 1e-9)
			assert.falsy(BossNeutralHabitRules.getProfile(108).neutralCodes[1] == "N06")
			local tigerHasN06 = false
			for _, code in BossNeutralHabitRules.getProfile(108).neutralCodes do
				if code == "N06" then
					tigerHasN06 = true
				end
			end
			assert.falsy(tigerHasN06, "B8 must not receive a forced N06")

			local tigerN01 = planFor(108, "N01")
			local mammothN03 = planFor(114, "N03")
			assert.near(
				tigerN01.stages[1].stage.hitStartServerTime - tigerN01.stages[1].stage.lockAtServerTime,
				0.35,
				1e-6
			)
			assert.truthy(
				(mammothN03.stages[1].stage.hitStartServerTime - mammothN03.stages[1].stage.startServerTime)
					> (tigerN01.stages[1].stage.hitStartServerTime - tigerN01.stages[1].stage.startServerTime)
			)

			local mammothCharge = planFor(114, "N06")
			assert.near(mammothCharge.stages[1].stage.geometry.width :: number, 19.8, 1e-6)
			local shrunk = DungeonRuntimeDomain.resolveSafeN06ChargeWidth(19.8, 14, 0, 0, 0, 0, 0, 1, 32, nil)
			assert.equal(shrunk.viable, true)
			assert.equal(shrunk.clamped, true)
			assert.near(shrunk.finalWidth, 16.0, 1e-6)

			local foxP002 = planFor(102, "P002")
			assert.near(foxP002.stages[1].stage.geometry.width :: number, 12 * 0.90, 1e-6)
			local magma = planFor(110, "P002_Magma")
			assert.near(magma.stages[1].stage.geometry.width :: number, 12 * 1.60, 1e-6)
			local hyper = planFor(115, "P044_Hyper")
			assert.near(hyper.stages[1].stage.geometry.width :: number, 10 * 1.20, 1e-6)
			assert.near(hyper.stages[2].stage.hitStartServerTime - hyper.stages[1].stage.hitStartServerTime, 1.35, 1e-9)
			assert.near(hyper.exhaustedDurationSec :: number, 2.50, 1e-9)
			assert.equal(hyper.p044HyperCloneCount, 2)

			local n12 = BossNeutralComboRules.getDefinition("N12")
			assert.truthy(n12 ~= nil)
			assert.equal((n12 :: any).requiresUnbrokenTailForStep[2], true)
			assert.truthy(BossNeutralComboRules.getDefinition("N11") ~= nil)
			local n15 = BossMultiStageRules.buildCastPlan("N15", {
				resetSeq = 1,
				castId = 1,
				originX = 0,
				originZ = 0,
				dirX = 0,
				dirZ = 1,
				floorY = 0,
				startServerTime = 10,
				baseDamage = 100,
				monsterId = 106,
				arenaRadius = 75,
			}) :: BossMultiStageRules.CastPlan
			local n15Gap = n15.stages[2].stage.hitStartServerTime - n15.stages[1].stage.hitStartServerTime
			assert.truthy(n15Gap >= 1.75 - 1e-6, "N15 post-jump movement buffer")
		end
	)
end
