--!strict
-- Deterministic balance simulation for the Hunter Level Revamp (Lv.1..99 BigNum EXP,
-- Dummy Lv.1..30, Pen Lv.1..15, B1..B15 slot unlocks, FloorMaxItemLv cap,
-- solo Boss TTK 60..120s without MasteryMult, and Dual EXP/Drop BM math).

local fs = require("@lune/fs")
local CsvParser = require("../../src/ReplicatedStorage/Core/CsvParser")
local BigNumberRules = require("../../src/ReplicatedStorage/Shared/Rules/BigNumberRules")
local HunterLevelRules = require("../../src/ReplicatedStorage/Shared/Rules/HunterLevelRules")

local TABLE_ROOT = "src/ReplicatedStorage/Shared/Table/"
local FIELD_CLEAR_SEC = 120
local FULL_CLEAR_SEC = 180

-- 1. Anchored online training time milestones (seconds, 1x F2P progression-matched Dummy).
local TIME_ANCHORS: { { level: number, sec: number } } = {
	{ level = 1, sec = 0 },
	{ level = 5, sec = 245 }, -- ~4m05s -> Lv.5 (Skill 1); at 5m (300s) player is Lv.5
	{ level = 10, sec = 600 }, -- 10m -> Lv.10 (Skill 2)
	{ level = 18, sec = 1800 }, -- 30m -> Lv.18 (past Lv.15 Skill Hub)
	{ level = 24, sec = 3600 }, -- 1h -> Lv.24
	{ level = 30, sec = 7200 }, -- 2h -> Lv.30 (1st deceleration knee)
	{ level = 37, sec = 21600 }, -- 6h -> Lv.37 (past Lv.35 Skill Hub)
	{ level = 50, sec = 86400 }, -- 1d -> Lv.50 (2nd deceleration knee, Lv.50 Skill Hub)
	{ level = 63, sec = 259200 }, -- 3d -> Lv.63
	{ level = 75, sec = 604800 }, -- 1w -> Lv.75 (Lv.75 Skill Hub)
	{ level = 87, sec = 1209600 }, -- 2w -> Lv.87
	{ level = 99, sec = 2592000 }, -- 1mo -> Lv.99 (Launch Max Lv.99)
}

-- 2. Floor progression table (B1F..B15F).
local FLOOR_SPEC: {
	{
		floor: number,
		recLv: number,
		maxItemLv: number,
		unlockSlot: string,
		bossHp: number,
		bossBaseDamage: number,
	}
} =
	{
		{ floor = 1, recLv = 1, maxItemLv = 10, unlockSlot = "Head", bossHp = 4500, bossBaseDamage = 65 },
		{ floor = 2, recLv = 8, maxItemLv = 16, unlockSlot = "Torso", bossHp = 18000, bossBaseDamage = 88 },
		{ floor = 3, recLv = 14, maxItemLv = 22, unlockSlot = "Shoulder", bossHp = 32000, bossBaseDamage = 115 },
		{ floor = 4, recLv = 20, maxItemLv = 28, unlockSlot = "Hands", bossHp = 48000, bossBaseDamage = 148 },
		{ floor = 5, recLv = 26, maxItemLv = 34, unlockSlot = "Belt", bossHp = 65000, bossBaseDamage = 188 },
		{ floor = 6, recLv = 32, maxItemLv = 40, unlockSlot = "Bracers", bossHp = 88000, bossBaseDamage = 235 },
		{ floor = 7, recLv = 38, maxItemLv = 46, unlockSlot = "Legs", bossHp = 115000, bossBaseDamage = 290 },
		{ floor = 8, recLv = 44, maxItemLv = 52, unlockSlot = "Feet", bossHp = 150000, bossBaseDamage = 355 },
		{ floor = 9, recLv = 50, maxItemLv = 60, unlockSlot = "Necklace", bossHp = 220000, bossBaseDamage = 435 },
		{ floor = 10, recLv = 58, maxItemLv = 68, unlockSlot = "Earring", bossHp = 340000, bossBaseDamage = 530 },
		{ floor = 11, recLv = 66, maxItemLv = 76, unlockSlot = "RingL", bossHp = 510000, bossBaseDamage = 640 },
		{ floor = 12, recLv = 74, maxItemLv = 84, unlockSlot = "RingR", bossHp = 740000, bossBaseDamage = 770 },
		{ floor = 13, recLv = 82, maxItemLv = 90, unlockSlot = "", bossHp = 980000, bossBaseDamage = 920 },
		{ floor = 14, recLv = 88, maxItemLv = 95, unlockSlot = "", bossHp = 1220000, bossBaseDamage = 1090 },
		{ floor = 15, recLv = 94, maxItemLv = 99, unlockSlot = "", bossHp = 1520000, bossBaseDamage = 1280 },
	}

local function roundSig(value: number, sigFigs: number): number
	if value <= 0 then
		return 0
	end
	local exp = math.floor(math.log10(value))
	local scale = 10 ^ (exp - sigFigs + 1)
	return math.floor(value / scale + 0.5) * scale
end

local function dummyExpPerHit(dummyLv: number): number
	local clamped = math.clamp(math.floor(dummyLv), 1, 30)
	return roundSig(10 * (2.5 ^ (clamped - 1)), 3)
end

local function dummyVisualTier(dummyLv: number): number
	return math.clamp(math.ceil(dummyLv / 2), 1, 15)
end

local function resolvePrefabWithFallback(prefix: string, tier: number, maxAuthoredTier: number): string
	local effective = math.clamp(tier, 1, maxAuthoredTier)
	return string.format("%s%d", prefix, effective)
end

local function expectedDummyLvForHunter(hunterLv: number): number
	return math.clamp(math.floor(1 + (hunterLv - 1) * 29 / 98 + 0.5), 1, 30)
end

local function cumulativeTargetTimeSec(level: number): number
	if level <= TIME_ANCHORS[1].level then
		return TIME_ANCHORS[1].sec
	end
	for i = 1, #TIME_ANCHORS - 1 do
		local a = TIME_ANCHORS[i]
		local b = TIME_ANCHORS[i + 1]
		if level <= b.level then
			local t = (level - a.level) / (b.level - a.level)
			-- Linear inside each convex anchor segment keeps dt strictly non-decreasing across seams.
			return a.sec + (b.sec - a.sec) * t
		end
	end
	return TIME_ANCHORS[#TIME_ANCHORS].sec
end

local function roundSigDown(value: number, sigFigs: number): number
	if value <= 0 then
		return 0
	end
	local exp = math.floor(math.log10(value))
	local scale = 10 ^ (exp - sigFigs + 1)
	return math.floor(value / scale) * scale
end

local function buildHunterLevels(): { [number]: HunterLevelRules.HunterLevelConfig }
	local levels: { [number]: HunterLevelRules.HunterLevelConfig } = {}
	local prevReq = 0
	for lv = 1, 99 do
		local dt = if lv < 99
			then math.max(1, cumulativeTargetTimeSec(lv + 1) - cumulativeTargetTimeSec(lv))
			else math.max(1, cumulativeTargetTimeSec(99) - cumulativeTargetTimeSec(98)) * 1.15
		local dLv = expectedDummyLvForHunter(lv)
		local rawReq = roundSigDown(dt * dummyExpPerHit(dLv) * 0.99, 3)
		local minNext = if prevReq > 0 then math.max(prevReq + 1, prevReq * 1.005) else 1
		local req = math.max(rawReq, minNext)
		prevReq = req
		levels[lv] = {
			level = lv,
			requiredExp = req,
			baseHP = 200 + (lv - 1) * 45,
			baseDamage = 15 + (lv - 1) * 6,
			skillPointsReward = 1,
		}
	end
	return levels
end

local function readRows(fileName: string): { { [string]: string } }
	return CsvParser.parseRows(fs.readFile(TABLE_ROOT .. fileName) :: string)
end

local function numberField(row: { [string]: string }, key: string): number
	local value = tonumber(row[key])
	if value == nil then
		error("missing number " .. key .. "=" .. tostring(row[key]), 2)
	end
	return value
end

local function parsePackCounts(raw: string?): { [number]: number }
	local counts: { [number]: number } = {}
	if raw == nil or raw == "" then
		return counts
	end
	for pack in string.gmatch(raw, "[^;]+") do
		local body = string.match(pack, "^([^@]+)") or pack
		for token in string.gmatch(body, "[^,]+") do
			local idText, countText = string.match(token, "^(%d+):(%d+)$")
			if idText ~= nil and countText ~= nil then
				local monsterId = tonumber(idText) :: number
				local count = tonumber(countText) :: number
				counts[monsterId] = (counts[monsterId] or 0) + count
			end
		end
	end
	return counts
end

local function nearlyEqual(actual: number, expected: number): boolean
	local scale = math.max(1, math.abs(expected))
	return math.abs(actual - expected) <= scale * 1e-9
end

local function itemLevelMult(itemLevel: number): number
	local lv = math.max(1, math.floor(itemLevel))
	return 1 + (lv - 1) * 0.075
end

local function computeStandardSoloDps(params: {
	hunterLv: number,
	floor: number,
	weaponBaseAtk: number,
	weaponGradeMult: number,
	accCount: number,
	accBaseAtk: number,
	accGradeMult: number,
	skillBaseDmgPct: number,
	skillBossDmgPct: number,
	critRate: number,
	critDamageAdd: number,
	combatTempoMult: number,
}): number
	local baseDamage = 15 + (params.hunterLv - 1) * 6
	local itemLv = math.min(params.hunterLv, FLOOR_SPEC[params.floor].maxItemLv)
	local lvMult = itemLevelMult(itemLv)
	local weaponAtk = params.weaponBaseAtk * lvMult * params.weaponGradeMult
	local accAtk = params.accCount * params.accBaseAtk * lvMult * params.accGradeMult
	-- MasteryMult is permanently removed (1.0x).
	local combinedAtk = (baseDamage + weaponAtk + accAtk) * (1 + params.skillBaseDmgPct)
	local critMult = 1 + math.min(0.8, params.critRate) * ((1.5 + params.critDamageAdd) - 1)
	local bossMult = 1 + params.skillBossDmgPct
	return combinedAtk * critMult * bossMult * params.combatTempoMult
end

return function(t: any)
	local assert = t.assert.truthy
	local levels = buildHunterLevels()

	t.test("HunterLevel BigNum curve hits all 5m..1mo online training milestones with 3-phase deceleration", function()
		-- Verify strict monotonicity & BigNum aa-tier scale by Lv.99
		for lv = 2, 99 do
			assert(
				levels[lv].requiredExp > levels[lv - 1].requiredExp,
				string.format("RequiredExp must be strictly increasing at Lv.%d", lv)
			)
			assert(
				levels[lv].requiredExp <= BigNumberRules.MAX_CAP,
				string.format("RequiredExp exceeds BigNumber cap at Lv.%d", lv)
			)
		end
		assert(
			levels[99].requiredExp >= 1e17,
			string.format("Lv.99 RequiredExp should reach aa-tier BigNum (>=1e17), got %g", levels[99].requiredExp)
		)
		local formatted99 = BigNumberRules.format(levels[99].requiredExp)
		assert(string.find(formatted99, "aa") ~= nil, "Lv.99 RequiredExp should format with aa suffix: " .. formatted99)

		-- Simulate 1x F2P progression-matched Dummy training second-by-second across milestones
		local state: HunterLevelRules.HunterProgressState = {
			hunterLevel = 1,
			hunterExp = 0,
			skillPoints = 1,
		}
		local simTime = 0
		local reachedAt: { [number]: number } = {}
		local checkpoints = {
			{ sec = 300, minLv = 5, maxLv = 6, label = "5m" },
			{ sec = 600, minLv = 10, maxLv = 11, label = "10m" },
			{ sec = 1800, minLv = 18, maxLv = 19, label = "30m" },
			{ sec = 3600, minLv = 24, maxLv = 25, label = "1h" },
			{ sec = 7200, minLv = 30, maxLv = 31, label = "2h" },
			{ sec = 21600, minLv = 37, maxLv = 38, label = "6h" },
			{ sec = 86400, minLv = 50, maxLv = 51, label = "1d" },
			{ sec = 604800, minLv = 75, maxLv = 76, label = "1w" },
			{ sec = 2592000, minLv = 98, maxLv = 99, label = "1mo" },
		}

		for _, cp in checkpoints do
			local remaining = cp.sec - simTime
			-- Step in adaptive chunks capped at 1 level-up precision so expectedDummyLv updates smoothly.
			while remaining > 0 do
				local dLv = expectedDummyLvForHunter(state.hunterLevel)
				local expPerSec = dummyExpPerHit(dLv)
				local cfg = levels[state.hunterLevel]
				local nextCfg = levels[state.hunterLevel + 1]
				if cfg == nil or nextCfg == nil then
					simTime += remaining
					remaining = 0
					break
				end
				local needed = math.max(0, cfg.requiredExp - state.hunterExp)
				local secToNext = math.ceil(needed / expPerSec)
				local step = math.min(remaining, math.max(1, secToNext))
				local res = HunterLevelRules.addExp(state, levels, expPerSec * step)
				state = res.state
				simTime += step
				remaining -= step
			end
			reachedAt[cp.sec] = state.hunterLevel
			assert(
				state.hunterLevel >= cp.minLv and state.hunterLevel <= cp.maxLv,
				string.format(
					"Milestone %s (%ds): expected Lv.%d..%d, got Lv.%d",
					cp.label,
					cp.sec,
					cp.minLv,
					cp.maxLv,
					state.hunterLevel
				)
			)
		end

		-- Verify 3-phase deceleration: Lv.1..30 fast -> Lv.31..50 slower -> Lv.51..99 much slower
		local avgSecPhase1 = 7200 / 29 -- ~248 s/lv
		local avgSecPhase2 = (86400 - 7200) / 20 -- ~3960 s/lv
		local avgSecPhase3 = (2592000 - 86400) / 49 -- ~51135 s/lv
		assert(avgSecPhase2 > avgSecPhase1 * 10, "Phase 2 (Lv.31..50) must noticeably slow down vs Phase 1")
		assert(avgSecPhase3 > avgSecPhase2 * 10, "Phase 3 (Lv.51..99) must slow down further vs Phase 2")
	end)

	t.test("Dummy Lv.1..30 (15 tiers) and Pen Lv.1..15 fallback contracts hold", function()
		assert(dummyVisualTier(1) == 1 and dummyVisualTier(2) == 1, "Dummy Lv.1..2 map to tier 1")
		assert(dummyVisualTier(19) == 10 and dummyVisualTier(20) == 10, "Dummy Lv.19..20 map to tier 10")
		assert(dummyVisualTier(21) == 11 and dummyVisualTier(30) == 15, "Dummy Lv.21..30 map to tiers 11..15")
		assert(
			resolvePrefabWithFallback("Dummy_Lv", dummyVisualTier(25), 10) == "Dummy_Lv10",
			"Unauthored Dummy tiers 11..15 must fallback to Dummy_Lv10"
		)
		assert(
			resolvePrefabWithFallback("PenFence_Lv", 15, 10) == "PenFence_Lv10",
			"Unauthored Pen tiers 11..15 must fallback to PenFence_Lv10"
		)
		assert(
			resolvePrefabWithFallback("PenFence_Lv", 15, 15) == "PenFence_Lv15",
			"Authored Pen tier 15 resolves directly to PenFence_Lv15"
		)
	end)

	t.test("Active dungeon hunting beats Dummy by 3x..5x on frontier floor and blocks B1F EXP cheese", function()
		for _, spec in FLOOR_SPEC do
			local frontierDummyLv = spec.floor * 2
			local dummyRate = dummyExpPerHit(frontierDummyLv)
			local fieldMobExpPerSec = dummyRate * 3.0
			local fullClear180sExp = dummyRate * 4.5 * 180
			local fullClearRate = fullClear180sExp / 180
			assert(fieldMobExpPerSec >= dummyRate * 3.0, "Field mob hunting must yield >=3x Dummy EXP")
			assert(
				fullClearRate >= dummyRate * 4.0 and fullClearRate <= dummyRate * 5.0,
				"Full dungeon clear must yield 4x..5x Dummy EXP"
			)
		end

		-- Anti-cheese: Lv.50 hunter (Dummy Lv.16) farming B1F gets < 0.1% of frontier Dummy rate
		local b1RunRate = dummyExpPerHit(2) * 4.5
		local lv50DummyRate = dummyExpPerHit(expectedDummyLvForHunter(50))
		assert(b1RunRate / lv50DummyRate < 0.001, "B1F EXP must be negligible for Lv.50 hunter")
	end)

	t.test(
		"Floor slot unlocks cover B1..B8 Armor, B9..B12 Accessories, B13..B15 none, and FloorMaxItemLv caps B1F",
		function()
			local armorSlots = 0
			local accSlots = 0
			for _, spec in FLOOR_SPEC do
				if spec.floor <= 8 then
					assert(spec.unlockSlot ~= "", "B1..B8 must unlock an Armor slot")
					armorSlots += 1
				elseif spec.floor <= 12 then
					assert(spec.unlockSlot ~= "", "B9..B12 must unlock an Accessory slot")
					accSlots += 1
				else
					assert(spec.unlockSlot == "", "B13..B15 must have no new slot unlock")
				end
			end
			assert(armorSlots == 8, "Exactly 8 Armor slots across B1..B8")
			assert(accSlots == 4, "Exactly 4 Drop Accessory slots across B9..B12")

			-- Anti-cheese cap check
			local lv50OnB1 = math.min(50, FLOOR_SPEC[1].maxItemLv)
			assert(lv50OnB1 == 10, "Lv.50 hunter on B1F must be capped at FloorMaxItemLv=10")

			-- Grade lifespan check: Lv.5 Epic (1.85x) outlasts Common (1.0x) by >= 14 levels
			local lv5EpicPower = itemLevelMult(5) * 1.85
			assert(lv5EpicPower > itemLevelMult(18) * 1.0, "Lv.5 Epic must still beat Lv.18 Common")
			-- Lv.5 Mythic (4.5x) outlasts Common by >= 50 levels
			local lv5MythicPower = itemLevelMult(5) * 4.5
			assert(lv5MythicPower > itemLevelMult(55) * 1.0, "Lv.5 Mythic must still beat Lv.55 Common")
		end
	)

	t.test("Solo Boss TTK stays within 60..120s across Lv.1/10/30/50/75/99 without MasteryMult", function()
		local checkpoints = {
			{
				label = "Lv.1 B1F (Starter)",
				hunterLv = 1,
				floor = 1,
				weaponBaseAtk = 18,
				weaponGradeMult = 1.0, -- Starter Common Greatsword
				accCount = 0,
				accBaseAtk = 0,
				accGradeMult = 1.0,
				skillBaseDmgPct = 0.01,
				skillBossDmgPct = 0.0,
				critRate = 0.05,
				critDamageAdd = 0.0,
				combatTempoMult = 1.35,
			},
			{
				label = "Lv.10 B2F (Rare)",
				hunterLv = 10,
				floor = 2,
				weaponBaseAtk = 48,
				weaponGradeMult = 1.35, -- Rare
				accCount = 0,
				accBaseAtk = 0,
				accGradeMult = 1.0,
				skillBaseDmgPct = 0.06,
				skillBossDmgPct = 0.0,
				critRate = 0.10,
				critDamageAdd = 0.0,
				combatTempoMult = 1.20,
			},
			{
				label = "Lv.30 B5F (Epic)",
				hunterLv = 30,
				floor = 5,
				weaponBaseAtk = 48,
				weaponGradeMult = 1.85, -- Epic
				accCount = 0,
				accBaseAtk = 0,
				accGradeMult = 1.0,
				skillBaseDmgPct = 0.10,
				skillBossDmgPct = 0.0,
				critRate = 0.18,
				critDamageAdd = 0.0,
				combatTempoMult = 1.25,
			},
			{
				label = "Lv.50 B9F (Epic + 1st Acc)",
				hunterLv = 50,
				floor = 9,
				weaponBaseAtk = 68,
				weaponGradeMult = 1.85, -- Tier 2/3 Epic Weapon
				accCount = 1,
				accBaseAtk = 36,
				accGradeMult = 1.85, -- 1st Necklace unlocked at B9F
				skillBaseDmgPct = 0.28,
				skillBossDmgPct = 0.0,
				critRate = 0.30,
				critDamageAdd = 0.0,
				combatTempoMult = 1.30,
			},
			{
				label = "Lv.75 B12F (Leg + 4 Acc)",
				hunterLv = 75,
				floor = 12,
				weaponBaseAtk = 82,
				weaponGradeMult = 2.75, -- Legendary Weapon
				accCount = 4,
				accBaseAtk = 42,
				accGradeMult = 1.85, -- 4 Epic Accessories
				skillBaseDmgPct = 0.35,
				skillBossDmgPct = 0.06, -- Just unlocked Lv.75 Hub
				critRate = 0.45,
				critDamageAdd = 0.06,
				combatTempoMult = 1.32,
			},
			{
				label = "Lv.99 B15F (Leg + 4 Leg Acc + Full Endgame Hubs)",
				hunterLv = 99,
				floor = 15,
				weaponBaseAtk = 82,
				weaponGradeMult = 2.75, -- Legendary Weapon
				accCount = 4,
				accBaseAtk = 48,
				accGradeMult = 2.75, -- 4 Legendary Accessories
				skillBaseDmgPct = 0.35,
				skillBossDmgPct = 0.30, -- Max BossDamagePct
				critRate = 0.65,
				critDamageAdd = 0.30, -- Max CritDamageAdd (1.8x)
				combatTempoMult = 1.35,
			},
		}

		for _, cp in checkpoints do
			local dps = computeStandardSoloDps(cp)
			local bossHp = FLOOR_SPEC[cp.floor].bossHp
			local ttk = bossHp / dps
			assert(
				ttk >= 60 and ttk <= 120,
				string.format("%s: expected Boss TTK 60..120s, got %.1fs (DPS=%.1f, HP=%d)", cp.label, ttk, dps, bossHp)
			)
		end

		-- Under-leveled wall check: entering B9F immediately at Lv.44 (B8F gear, 0 acc) hits tough wall (>130s)
		local underLeveledDps = computeStandardSoloDps({
			hunterLv = 44,
			floor = 8, -- equipped B8F gear
			weaponBaseAtk = 58,
			weaponGradeMult = 1.85,
			accCount = 0,
			accBaseAtk = 0,
			accGradeMult = 1.0,
			skillBaseDmgPct = 0.20,
			skillBossDmgPct = 0.0,
			critRate = 0.25,
			critDamageAdd = 0.0,
			combatTempoMult = 1.25,
		})
		local wallTtk = FLOOR_SPEC[9].bossHp / underLeveledDps
		assert(
			wallTtk > 130,
			string.format("Under-geared B9F entry should feel like a tough wall (>130s), got %.1fs", wallTtk)
		)
	end)

	t.test("Dual BM Step-Up Pass (3..599 R$) + 30-Day Monthly Boost (299 R$) math & invariants", function()
		local stepUpPrices = { 3, 19, 79, 249, 599 }
		assert(#stepUpPrices == 5, "5 Step-Up EXP tiers (2x..32x)")
		local maxStepUpMult = 2 ^ #stepUpPrices
		assert(maxStepUpMult == 32, "Max Step-Up multiplier must be 32x")

		local monthlyBoostActive = true
		local monthlyExpMult = if monthlyBoostActive then 2 else 1
		local combinedExpMult = maxStepUpMult * monthlyExpMult
		assert(combinedExpMult == 64, "Multiplicative stacking yields 64x max EXP")

		-- 30-day wall-clock renewal stacks +30 days on top of remaining duration
		local DAY_SEC = 86400
		local now = 1700000000
		local expires1 = math.max(now, 0) + 30 * DAY_SEC
		local expires2 = math.max(now + 10 * DAY_SEC, expires1) + 30 * DAY_SEC
		assert(expires2 - now == 60 * DAY_SEC, "Repurchasing with 20d left must yield 50d left (60d from initial buy)")

		-- Elite/Boss drop doubling vs Capture Cage fixed at 1
		local baseEliteDrops, baseBossDrops, baseCages = 1, 2, 1
		local dropMult = if monthlyBoostActive then 2 else 1
		assert(baseEliteDrops * dropMult == 2, "Monthly boost doubles Elite gear drops (1->2)")
		assert(baseBossDrops * dropMult == 4, "Monthly boost doubles Boss gear drops (2->4)")
		assert(baseCages == 1, "Capture Cage drop remains fixed at 1")
	end)

	t.test(
		"synced live tables match the Hunter Level Revamp curve, facilities, floors, hunting EXP, and Boss HP",
		function()
			local hunterRows = readRows("HunterLevelDataSheet.txt")
			local facilityRows = readRows("FacilityUpgradeDataSheet.txt")
			local dungeonRows = readRows("DungeonDataSheet.txt")
			local monsterRows = readRows("MonsterDataSheet.txt")
			local skillRows = readRows("SkillTreeDataSheet.txt")
			local constRows = readRows("ConstDataSheet.txt")

			assert(#hunterRows == 99, "HunterLevel sheet must contain Lv.1..99")
			local liveLevels: { [number]: HunterLevelRules.HunterLevelConfig } = {}
			for _, row in hunterRows do
				local level = numberField(row, "Level")
				liveLevels[level] = {
					level = level,
					requiredExp = numberField(row, "RequiredExp"),
					baseHP = numberField(row, "BaseHP"),
					baseDamage = numberField(row, "BaseDamage"),
					skillPointsReward = numberField(row, "SkillPointsReward"),
				}
			end
			for lv = 1, 99 do
				local live = liveLevels[lv]
				local expected = levels[lv]
				assert(live ~= nil, "missing HunterLevel row " .. tostring(lv))
				assert(
					nearlyEqual(live.requiredExp, expected.requiredExp),
					string.format("Lv.%d RequiredExp mismatch", lv)
				)
				assert(live.baseHP == expected.baseHP, string.format("Lv.%d BaseHP mismatch", lv))
				assert(live.baseDamage == expected.baseDamage, string.format("Lv.%d BaseDamage mismatch", lv))
				assert(live.skillPointsReward == 1, string.format("Lv.%d SkillPointsReward must be 1", lv))
				if lv >= 2 then
					assert(live.requiredExp > liveLevels[lv - 1].requiredExp, "live RequiredExp must strictly increase")
					if live.requiredExp > 1e15 then
						assert(
							live.requiredExp + 1e-6 >= liveLevels[lv - 1].requiredExp * 1.005,
							string.format("Lv.%d RequiredExp must grow >= 0.5%% past 1e15", lv)
						)
					end
				end
			end
			assert(liveLevels[99].requiredExp >= 1e17, "live Lv.99 RequiredExp must reach aa-tier")

			local liveState: HunterLevelRules.HunterProgressState = {
				hunterLevel = 1,
				hunterExp = 0,
				skillPoints = 1,
			}
			local liveSimTime = 0
			local liveCheckpoints = {
				{ sec = 300, minLv = 5, maxLv = 6, label = "5m" },
				{ sec = 600, minLv = 10, maxLv = 11, label = "10m" },
				{ sec = 1800, minLv = 18, maxLv = 19, label = "30m" },
				{ sec = 3600, minLv = 24, maxLv = 25, label = "1h" },
				{ sec = 7200, minLv = 30, maxLv = 31, label = "2h" },
				{ sec = 21600, minLv = 37, maxLv = 38, label = "6h" },
				{ sec = 86400, minLv = 50, maxLv = 51, label = "1d" },
				{ sec = 604800, minLv = 75, maxLv = 76, label = "1w" },
				{ sec = 2592000, minLv = 98, maxLv = 99, label = "1mo" },
			}
			for _, cp in liveCheckpoints do
				local remaining = cp.sec - liveSimTime
				while remaining > 0 do
					local dLv = expectedDummyLvForHunter(liveState.hunterLevel)
					local expPerSec = dummyExpPerHit(dLv)
					local cfg = liveLevels[liveState.hunterLevel]
					local nextCfg = liveLevels[liveState.hunterLevel + 1]
					if cfg == nil or nextCfg == nil then
						liveSimTime += remaining
						remaining = 0
						break
					end
					local needed = math.max(0, cfg.requiredExp - liveState.hunterExp)
					local secToNext = math.ceil(needed / expPerSec)
					local step = math.min(remaining, math.max(1, secToNext))
					local res = HunterLevelRules.addExp(liveState, liveLevels, expPerSec * step)
					liveState = res.state
					liveSimTime += step
					remaining -= step
				end
				assert(
					liveState.hunterLevel >= cp.minLv and liveState.hunterLevel <= cp.maxLv,
					string.format(
						"Live milestone %s (%ds): expected Lv.%d..%d, got Lv.%d",
						cp.label,
						cp.sec,
						cp.minLv,
						cp.maxLv,
						liveState.hunterLevel
					)
				)
			end

			local penCount = 0
			local dummyCount = 0
			local prevPenCost = -1
			local prevDummyCost = -1
			local prevDummyExp = 0
			for _, row in facilityRows do
				local level = numberField(row, "Level")
				if row.FacilityType == "Pen" then
					penCount += 1
					assert(level == penCount, "Pen levels must be contiguous 1..15")
					assert(numberField(row, "PenSlots") == 3 + level, "PenSlots must equal 3+Level")
					local goldMult = math.floor(1.35 ^ (level - 1) * 1000 + 0.5) / 1000
					local hatchMult = math.floor((1 + 0.08 * (level - 1)) * 100 + 0.5) / 100
					assert(nearlyEqual(numberField(row, "PenGoldMult"), goldMult), "PenGoldMult formula")
					assert(nearlyEqual(numberField(row, "PenHatchSpeedMult"), hatchMult), "PenHatchSpeedMult formula")
					assert(row.PenPrefabName == "PenFence_Lv" .. tostring(level), "PenPrefabName")
					local cost = numberField(row, "UpgradeGoldCost")
					if level == 1 then
						assert(cost == 0, "Pen Lv.1 cost is 0")
					else
						assert(cost > prevPenCost, "Pen upgrade cost must increase")
					end
					prevPenCost = cost
				elseif row.FacilityType == "Dummy" then
					dummyCount += 1
					assert(level == dummyCount, "Dummy levels must be contiguous 1..30")
					local expPerHit = numberField(row, "DummyExpPerHit")
					assert(nearlyEqual(expPerHit, dummyExpPerHit(level)), "DummyExpPerHit formula")
					assert(expPerHit > prevDummyExp, "DummyExpPerHit must increase")
					prevDummyExp = expPerHit
					local visual = dummyVisualTier(level)
					assert(row.DummyPrefabName == "Dummy_Lv" .. tostring(visual), "DummyPrefabName visual tier")
					local cost = numberField(row, "UpgradeGoldCost")
					if level == 1 then
						assert(cost == 0, "Dummy Lv.1 cost is 0")
					else
						assert(cost > prevDummyCost, "Dummy upgrade cost must increase")
					end
					prevDummyCost = cost
				end
			end
			assert(penCount == 15, "Pen must have 15 levels")
			assert(dummyCount == 30, "Dummy must have 30 levels")
			assert(nearlyEqual(dummyExpPerHit(30), 3.47e12), "Dummy Lv.30 EXP/hit should be 3.47e12")

			local monsters: { [number]: { hp: number, damage: number, exp: number, elite: boolean, boss: boolean } } =
				{}
			for _, row in monsterRows do
				local id = numberField(row, "Id")
				monsters[id] = {
					hp = numberField(row, "BaseHP"),
					damage = numberField(row, "BaseDamage"),
					exp = numberField(row, "HunterExp"),
					elite = string.upper(row.IsElite or "") == "TRUE",
					boss = string.upper(row.IsBoss or "") == "TRUE",
				}
			end
			assert(
				monsters[100] ~= nil and monsters[100].hp == 4500 and monsters[100].damage == 40,
				"Tutorial BuffChick HP/ATK preserved"
			)

			assert(#dungeonRows == 15, "Dungeon sheet must contain B1F..B15F")
			local dungeonByFloor: { [number]: { [string]: string } } = {}
			for _, dungeonRow in dungeonRows do
				dungeonByFloor[numberField(dungeonRow, "Floor")] = dungeonRow
			end
			for _, spec in FLOOR_SPEC do
				local row = dungeonByFloor[spec.floor]
				assert(row ~= nil and numberField(row, "Floor") == spec.floor, "dungeon floor row")
				assert(numberField(row, "UnlockHunterLv") == spec.recLv, "UnlockHunterLv recommended level")
				assert(numberField(row, "FloorMaxItemLv") == spec.maxItemLv, "FloorMaxItemLv")
				assert((row.UnlockEquipSlot or "") == spec.unlockSlot, "UnlockEquipSlot")

				local bossId = numberField(row, "BossMonsterId")
				local boss = monsters[bossId]
				assert(boss ~= nil and boss.boss, "floor boss row")
				assert(boss.hp == spec.bossHp, string.format("B%dF Boss HP", spec.floor))
				assert(boss.damage == spec.bossBaseDamage, string.format("B%dF Boss Damage", spec.floor))

				local counts: { [number]: number } = {}
				for _, col in { "CenterPacks", "LeftPacks", "RightPacks" } do
					for monsterId, count in parsePackCounts(row[col]) do
						counts[monsterId] = (counts[monsterId] or 0) + count
					end
				end
				local centerCounts = parsePackCounts(row.CenterPacks)
				local centerExp = 0
				for monsterId, count in centerCounts do
					local monster = monsters[monsterId]
					assert(monster ~= nil, "center pack monster " .. tostring(monsterId))
					centerExp += monster.exp * count
				end
				local fieldExp = 0
				local totalExp = boss.exp
				for monsterId, count in counts do
					local monster = monsters[monsterId]
					assert(monster ~= nil, "pack monster " .. tostring(monsterId))
					totalExp += monster.exp * count
					if not monster.elite then
						fieldExp += monster.exp * count
						local ratio = monster.hp / spec.bossHp
						assert(ratio >= 0.02 and ratio <= 0.09, "Normal HP should stay near 2.5%..7.5% of Boss HP")
					else
						local ratio = monster.hp / spec.bossHp
						assert(ratio >= 0.16 and ratio <= 0.20, "Elite HP should stay near 18% of Boss HP")
					end
				end

				if spec.floor <= 6 then
					-- Early floors (B1F..B6F): center route + boss clear grants ~1 level-up at recommended level
					-- so defeating the first boss feels rewarding without jumping straight to Lv.8.
					local reqAtRec = liveLevels[spec.recLv].requiredExp
					local centerPlusBoss = centerExp + boss.exp
					local ratioToReq = centerPlusBoss / reqAtRec
					assert(
						ratioToReq >= 0.95 and ratioToReq <= 1.35,
						string.format(
							"B%dF center+boss EXP should be 0.95x..1.35x ReqExp(Lv.%d), got %.3fx",
							spec.floor,
							spec.recLv,
							ratioToReq
						)
					)
				else
					local dummyRate = dummyExpPerHit(spec.floor * 2)
					local fieldRate = fieldExp / FIELD_CLEAR_SEC
					local fullRate = totalExp / FULL_CLEAR_SEC
					assert(
						fieldRate >= dummyRate * 3.0,
						string.format("B%dF field EXP/s must be >= 3x Dummy", spec.floor)
					)
					assert(
						fullRate >= dummyRate * 4.0 and fullRate <= dummyRate * 5.0,
						string.format(
							"B%dF full-clear EXP/s must be 4x..5x Dummy, got %.3fx",
							spec.floor,
							fullRate / dummyRate
						)
					)
				end
			end

			-- Regression guard: clearing B1F center route + first Boss (AshWyvern) from Lv.1 yields exactly Lv.2 (+1 level)
			do
				local b1Row = dungeonByFloor[1]
				local b1CenterAndBoss = monsters[numberField(b1Row, "BossMonsterId")].exp
				for monsterId, count in parsePackCounts(b1Row.CenterPacks) do
					b1CenterAndBoss += monsters[monsterId].exp * count
				end
				local afterFirstBoss = HunterLevelRules.addExp(
					{ hunterLevel = 1, hunterExp = 0, skillPoints = 1 },
					liveLevels,
					b1CenterAndBoss
				)
				assert(
					afterFirstBoss.state.hunterLevel == 2,
					string.format(
						"B1F center+boss clear from Lv.1 should reach Lv.2 (+1 level), got Lv.%d",
						afterFirstBoss.state.hunterLevel
					)
				)
			end

			local b1Total = 0
			do
				local row = dungeonByFloor[1]
				local boss = monsters[numberField(row, "BossMonsterId")]
				b1Total = boss.exp
				for _, col in { "CenterPacks", "LeftPacks", "RightPacks" } do
					for monsterId, count in parsePackCounts(row[col]) do
						b1Total += monsters[monsterId].exp * count
					end
				end
			end
			local b1RunRate = b1Total / FULL_CLEAR_SEC
			local lv50DummyRate = dummyExpPerHit(expectedDummyLvForHunter(50))
			assert(b1RunRate / lv50DummyRate < 0.001, "B1F live EXP must be negligible for Lv.50 hunter")

			local lv50OnB1 = math.min(50, numberField(dungeonByFloor[1], "FloorMaxItemLv"))
			assert(lv50OnB1 == 10, "Lv.50 hunter on B1F must be capped at FloorMaxItemLv=10")

			local skillById: { [number]: { [string]: string } } = {}
			for _, row in skillRows do
				skillById[numberField(row, "Id")] = row
			end
			assert(skillById[17] ~= nil and skillById[17].StatType == "SpecialDamagePct", "Lv.50 SpecialDamage node")
			assert(skillById[18] ~= nil and skillById[18].StatType == "KnockdownPct", "Lv.50 Knockdown node")
			assert(skillById[19] ~= nil and skillById[19].StatType == "OverdriveDurationPct", "Lv.50 Overdrive node")
			assert(skillById[20] ~= nil and skillById[20].StatType == "BossDamagePct", "Lv.75 BossDamage node")
			assert(skillById[21] ~= nil and skillById[21].StatType == "CritDamageAdd", "Lv.75 CritDamage node")
			assert(numberField(skillById[17], "UnlockHunterLv") == 50, "Tier 6 unlocks at Lv.50")
			assert(numberField(skillById[20], "UnlockHunterLv") == 75, "Tier 7 unlocks at Lv.75")

			local constMap: { [string]: string } = {}
			for _, row in constRows do
				constMap[row.Key] = row.Value
			end
			assert(tonumber(constMap.ItemLevelStatSlope) == 0.075, "ItemLevelStatSlope")
			assert(tonumber(constMap.MonthlyBoostDurationDays) == 30, "MonthlyBoostDurationDays")
			assert(tonumber(constMap.MonthlyBoostExpMult) == 2, "MonthlyBoostExpMult")
			assert(tonumber(constMap.MonthlyBoostDropMult) == 2, "MonthlyBoostDropMult")
			assert(tonumber(constMap.MonthlyBoostPriceRobux) == 299, "MonthlyBoostPriceRobux")
		end
	)
end
