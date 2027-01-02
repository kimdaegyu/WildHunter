--!strict
-- Weapon-sheet tail access: front overlap stays a body hit, rear and prone aim can break.

local fs = require("@lune/fs")
local BossCombatFSM = require("../../src/ReplicatedStorage/Shared/Rules/BossCombatFSM")
local BossHitboxRules = require("../../src/ReplicatedStorage/Shared/Rules/BossHitboxRules")
local CombatActionFSM = require("../../src/ReplicatedStorage/Shared/Rules/CombatActionFSM")
local CombatSessionDomain = require("../../src/ServerScriptService/Server/Domain/CombatSessionDomain")
local DamageRules = require("../../src/ReplicatedStorage/Shared/Rules/DamageRules")
local CombatTableLoader = require("../../src/ReplicatedStorage/Shared/Config/CombatTableLoader")
local CsvParser = require("../../src/ReplicatedStorage/Core/CsvParser")
local DungeonTableLoader = require("../../src/ReplicatedStorage/Shared/Config/DungeonTableLoader")

local TABLE_ROOT = "src/ReplicatedStorage/Shared/Table/"
local WEAPON_TYPES = { "Greatsword", "Hammer", "DualBlades", "Staff" }
local MOVE_SLOTS = { "Normal1", "Skill1", "Skill2" }
local YAWS = { 0, math.rad(37), math.rad(90), math.rad(180) }

type Vec3 = BossHitboxRules.Vec3

local function readRows(fileName: string): { { [string]: string } }
	return CsvParser.parseRows(fs.readFile(TABLE_ROOT .. fileName) :: string)
end

local function vec(x: number, z: number): Vec3
	return { x = x, y = 0, z = z }
end

local function rotate(point: Vec3, yaw: number): Vec3
	local c = math.cos(yaw)
	local s = math.sin(yaw)
	return {
		x = point.x * c - point.z * s,
		y = point.y,
		z = point.x * s + point.z * c,
	}
end

local function aimToward(from: Vec3, toward: Vec3): Vec3
	return {
		x = toward.x - from.x,
		y = 0,
		z = toward.z - from.z,
	}
end

local function behindAt(deg: number, radius: number): Vec3
	local rad = math.rad(deg)
	return vec(math.sin(rad) * radius, math.cos(rad) * radius)
end

return function(t: any)
	local assert = t.assert
	local dungeon = DungeonTableLoader.build({
		consts = readRows("ConstDataSheet.txt"),
		dungeons = readRows("DungeonDataSheet.txt"),
		monsters = readRows("MonsterDataSheet.txt"),
		bossParts = readRows("BossPartDataSheet.txt"),
		bossPatterns = readRows("BossPatternDataSheet.txt"),
	})
	local combat = CombatTableLoader.build({
		consts = readRows("ConstDataSheet.txt"),
		weapons = readRows("WeaponDataSheet.txt"),
		weaponMoves = readRows("WeaponMoveDataSheet.txt"),
	})
	local rabbit = dungeon.monstersById[101]
	local partList = dungeon.bossPartsByMonsterId[101]
	local partConfigs: { [string]: BossCombatFSM.BossPartConfig } = {}
	for _, part in partList do
		partConfigs[part.breakPartId] = part
	end
	assert.truthy(partConfigs.Tail ~= nil, "B1 sheet includes a Tail part")

	local function freshBoss(): BossCombatFSM.BossState
		return BossCombatFSM.createInitial(rabbit.baseHp, rabbit.stunThreshold, rabbit.knockdownThreshold, partList, {
			stunDurationSec = rabbit.stunDurationSec,
			knockdownDurationSec = rabbit.knockdownDurationSec,
			enrageHpRatio = rabbit.enrageHpRatio,
			enrageSpeedMult = rabbit.enrageSpeedMult,
			enrageDamageMult = rabbit.enrageDamageMult,
		})
	end

	local function resolvePart(attacker: Vec3, body: Vec3, forward: Vec3, tail: Vec3, aim: Vec3, down: boolean): string?
		if BossHitboxRules.canStrikeTail(attacker, body, forward, tail, aim, down) then
			return "Tail"
		end
		return nil
	end

	-- Independent expectation for an unbuffed, non-critical attack against zero defense.
	local function expectedDamage(move: CombatActionFSM.MoveConfig): number
		local count = move.hitCount or 1
		local base = combat.weaponsByType[move.weaponType].baseDamage
		return count * math.max(1, math.floor(base * move.motionValue / count + 0.5))
	end

	local function expectedBreak(move: CombatActionFSM.MoveConfig): number
		return expectedDamage(move) * move.partBreakMult * (if move.moveSlot == "Skill2" then 2 else 1)
	end

	local serial = 0
	local function applyMove(
		state: BossCombatFSM.BossState,
		move: CombatActionFSM.MoveConfig,
		partId: string?
	): (BossCombatFSM.BossState, number, number, string?, any)
		local hitCount = if type(move.hitCount) == "number" then math.max(1, math.floor(move.hitCount)) else 1
		local ticks = BossHitboxRules.computeHitTickTimes(move.hitStartSec, move.hitEndSec, hitCount)
		assert.equal(#ticks, hitCount)
		local session = CombatSessionDomain.createState(move.weaponType)
		local hpLost = 0
		local drops = 0
		local brokenPartId: string? = nil
		local bonusDrop = nil
		local nextState = state
		serial += 1
		-- One move owns a serial. Each tick consumes a different index even during skill cooldown.
		for index, at in ticks do
			local hit = CombatSessionDomain.validateAndResolveHit(session, combat, {
				weaponType = move.weaponType,
				moveSlot = move.moveSlot,
				attackerPos = { x = 0, z = 0 },
				targetPos = { x = 0, z = 4 }, -- already in reach of the selected surface
				masteryPoints = 0,
				critRoll = 1,
				now = 10 + at,
				targetIsBossOrElite = true,
				attackSerial = serial,
				hitIndex = index,
			})
			assert.truthy(hit.accepted, hit.reason or move.moveSlot)
			session = hit.nextState
			local resolved = if nextState.parts.Tail.broken then nil else partId
			local bonus = DamageRules.computeConditionalSkillBonus({
				moveKey = move.moveSlot,
				bossPhase = nextState.phase,
				bossDamageState = BossCombatFSM.resolveDamageState(nextState),
				hitPartId = resolved,
				partAlreadyBroken = nextState.parts.Tail.broken,
			})
			local result = BossCombatFSM.applyHit(nextState, {
				damage = hit.damage * bonus.hpDamageMult,
				stunDamage = hit.stunDamage,
				knockdownDamage = hit.knockdownDamage,
				partBreakDamage = hit.partBreakDamage * bonus.partBreakMult,
				partId = resolved,
				attackSerial = serial,
				attackerUserId = 1,
			}, partConfigs)
			nextState = result.state
			hpLost += result.appliedHpDamage
			if result.brokenPartId ~= nil then
				brokenPartId = result.brokenPartId
			end
			if result.bonusDrop ~= nil then
				drops += 1
				bonusDrop = result.bonusDrop
			end
		end
		return nextState, hpLost, drops, brokenPartId, bonusDrop
	end

	t.test("four weapons keep front tail overlap as body damage and preserve rear buildup", function()
		for _, weaponType in WEAPON_TYPES do
			local config = combat.configsByType[weaponType]
			assert.truthy(combat.weaponsByType[weaponType] ~= nil and config ~= nil, weaponType)
			for _, slot in MOVE_SLOTS do
				local move = config.moves[slot]
				assert.truthy(move ~= nil, weaponType .. " " .. slot)
				assert.truthy((move.hitCount or 0) >= 1, weaponType .. " " .. slot .. " hitCount")
				assert.truthy(move.partBreakMult > 0, weaponType .. " " .. slot .. " partBreakMult")
				local expectedRear = expectedBreak(move)

				for _, yaw in YAWS do
					local body = rotate(vec(0, 0), yaw)
					local forward = rotate(vec(0, -1), yaw)
					local tail = rotate(vec(0, 5), yaw)
					local front = rotate(vec(0, -6), yaw)
					local rear = rotate(vec(0, 9), yaw)
					local frontAim = rotate(vec(0, 1), yaw)
					local rearAim = rotate(vec(0, -1), yaw)

					local frontPart = resolvePart(front, body, forward, tail, frontAim, false)
					assert.equal(frontPart, nil, weaponType .. " " .. slot .. " front rejects tail")
					local frontBoss = freshBoss()
					local frontHp = frontBoss.hp
					local afterFront, frontHpLost = applyMove(frontBoss, move, frontPart)
					assert.equal(afterFront.parts.Tail.accumulated, 0, weaponType .. " " .. slot .. " front buildup")
					assert.near(frontHpLost, expectedDamage(move), 1e-8, "ordinary body damage")
					assert.truthy(afterFront.hp < frontHp, weaponType .. " " .. slot .. " front HP remains lower")
					assert.equal(afterFront.parts.Tail.broken, false)

					local rearPart = resolvePart(rear, body, forward, tail, rearAim, false)
					assert.equal(rearPart, "Tail", weaponType .. " " .. slot .. " rear allows tail")
					local rearBoss = freshBoss()
					local rearHp = rearBoss.hp
					local afterRear, rearHpLost = applyMove(rearBoss, move, rearPart)
					assert.near(
						afterRear.parts.Tail.accumulated,
						expectedRear,
						1e-9,
						weaponType .. " " .. slot .. " rear buildup"
					)
					assert.truthy(rearHpLost > 0, weaponType .. " " .. slot .. " rear HP loss")
					assert.truthy(afterRear.hp < rearHp, weaponType .. " " .. slot .. " rear HP remains lower")
					assert.equal(
						afterRear.parts.Tail.broken,
						false,
						weaponType .. " " .. slot .. " one move does not break"
					)
				end
			end
		end
	end)

	t.test("prone side tail aim builds Tail while body aim stays a body hit", function()
		for _, weaponType in WEAPON_TYPES do
			local config = combat.configsByType[weaponType]
			for _, slot in MOVE_SLOTS do
				local move = config.moves[slot]
				local expectedRear = expectedBreak(move)
				for _, yaw in YAWS do
					local body = rotate(vec(0, 0), yaw)
					local forward = rotate(vec(0, -1), yaw)
					local tail = rotate(vec(0, 5), yaw)
					local side = rotate(vec(9, 5), yaw)
					local tailAim = aimToward(side, tail)
					local bodyAim = aimToward(side, body)

					assert.equal(
						resolvePart(side, body, forward, tail, tailAim, false),
						nil,
						weaponType .. " upright side rejects tail"
					)

					local proneTailPart = resolvePart(side, body, forward, tail, tailAim, true)
					assert.equal(proneTailPart, "Tail", weaponType .. " " .. slot .. " prone tail aim")
					local tailBoss = BossCombatFSM.applyComedyKnockdown(freshBoss(), 5)
					assert.equal(tailBoss.phase, "KnockedDown")
					local afterTail, tailHpLost = applyMove(tailBoss, move, proneTailPart)
					assert.near(
						afterTail.parts.Tail.accumulated,
						expectedRear,
						1e-9,
						weaponType .. " prone tail buildup"
					)
					assert.near(
						tailHpLost,
						expectedDamage(move) * 1.5 * partConfigs.Tail.hitZoneMult,
						1e-8,
						"prone weak point"
					)

					local proneBodyPart = resolvePart(side, body, forward, tail, bodyAim, true)
					assert.equal(proneBodyPart, nil, weaponType .. " " .. slot .. " prone body aim")
					local bodyBoss = BossCombatFSM.applyComedyKnockdown(freshBoss(), 5)
					local afterBody, bodyHpLost = applyMove(bodyBoss, move, proneBodyPart)
					assert.equal(afterBody.parts.Tail.accumulated, 0, weaponType .. " prone body buildup")
					assert.near(bodyHpLost, expectedDamage(move) * 1.5, 1e-8, "prone body damage")
				end
			end
		end
	end)

	t.test("rear half-angle keeps +/-59 degree tail access and rejects +/-61", function()
		local move = combat.configsByType.Greatsword.moves.Normal1
		local expectedRear = expectedBreak(move)
		for _, yaw in YAWS do
			local body = rotate(vec(0, 0), yaw)
			local forward = rotate(vec(0, -1), yaw)
			local tail = rotate(vec(0, 5), yaw)
			for _, deg in { 59, -59, 61, -61 } do
				local attacker = rotate(behindAt(deg, 9), yaw)
				local aim = aimToward(attacker, tail)
				local partId = resolvePart(attacker, body, forward, tail, aim, false)
				local boss = freshBoss()
				local after, hpLost = applyMove(boss, move, partId)
				assert.truthy(hpLost > 0, "boundary HP loss " .. tostring(deg))
				if math.abs(deg) == 59 then
					assert.equal(partId, "Tail", "rear " .. tostring(deg))
					assert.near(after.parts.Tail.accumulated, expectedRear, 1e-9, "rear buildup " .. tostring(deg))
				else
					assert.equal(partId, nil, "outside " .. tostring(deg))
					assert.equal(after.parts.Tail.accumulated, 0, "outside buildup " .. tostring(deg))
				end
			end
		end
	end)

	t.test("a broken tail does not drop or rebuild on later rear hits", function()
		local move = combat.configsByType.DualBlades.moves.Skill2
		local body = vec(0, 0)
		local forward = vec(0, -1)
		local tail = vec(0, 5)
		local rear = vec(0, 9)
		local rearAim = vec(0, -1)
		local partId = resolvePart(rear, body, forward, tail, rearAim, false)
		assert.equal(partId, "Tail")

		local boss = freshBoss()
		local threshold = boss.parts.Tail.threshold
		assert.truthy(threshold > 0)
		local breakDamage = threshold + 1
		serial += 1
		local broken = BossCombatFSM.applyHit(boss, {
			damage = 10,
			stunDamage = 0,
			knockdownDamage = 0,
			partBreakDamage = breakDamage,
			partId = partId,
			attackSerial = serial,
			attackerUserId = 1,
		}, partConfigs)
		assert.equal(broken.brokenPartId, "Tail")
		assert.truthy(broken.bonusDrop ~= nil)
		assert.equal(broken.state.parts.Tail.broken, true)
		local dropItem = (broken.bonusDrop :: any).itemId
		local dropCount = (broken.bonusDrop :: any).count

		-- A stale Tail id must also be harmless if it reaches the FSM after a break.
		serial += 1
		local stale = BossCombatFSM.applyHit(broken.state, {
			damage = 10,
			stunDamage = 0,
			knockdownDamage = 0,
			partBreakDamage = breakDamage,
			partId = "Tail",
			attackSerial = serial,
			attackerUserId = 1,
		}, partConfigs)
		assert.equal(stale.brokenPartId, nil)
		assert.equal(stale.bonusDrop, nil)
		assert.equal(stale.state.parts.Tail.accumulated, broken.state.parts.Tail.accumulated)

		local afterBreak, hpLost, drops, brokenAgain, bonusAgain = applyMove(broken.state, move, partId)
		assert.equal(brokenAgain, nil, "later rear hits do not break again")
		assert.equal(drops, 0, "later rear hits grant no second drop")
		assert.equal(bonusAgain, nil)
		assert.equal(afterBreak.parts.Tail.broken, true)
		assert.near(afterBreak.parts.Tail.accumulated, broken.state.parts.Tail.accumulated, 1e-8)
		assert.near(hpLost, expectedDamage(move) * 1.5, 1e-8, "post-break body damage")
		assert.equal(dropItem, 102)
		assert.equal(dropCount, 2)

		local front = vec(0, -6)
		local frontPart = resolvePart(front, body, forward, tail, vec(0, 1), false)
		assert.equal(frontPart, nil)
		local afterFront, frontHpLost, frontDrops = applyMove(afterBreak, move, frontPart)
		assert.equal(frontDrops, 0)
		assert.equal(afterFront.parts.Tail.broken, true)
		assert.truthy(frontHpLost > 0)
	end)
end
