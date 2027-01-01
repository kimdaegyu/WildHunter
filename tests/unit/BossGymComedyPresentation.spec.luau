--!strict

local fs = require("@lune/fs")
local CsvParser = require("../../src/ReplicatedStorage/Core/CsvParser")
local LocalizationKeys = require("../../src/ReplicatedStorage/Core/LocalizationKeys")
local SoundTableLoader = require("../../src/ReplicatedStorage/Shared/Config/SoundTableLoader")
local BossGymComedyRules = require("../../src/ReplicatedStorage/Shared/Rules/BossGymComedyRules")
local TelegraphVisualRules = require("../../src/ReplicatedStorage/Shared/Rules/TelegraphVisualRules")
local BossEmotesSlots = require("../../src/ReplicatedStorage/Core/Atlases/BossEmotesSlots")

local LOCALIZATION_PATH = "src/localization/WildHunter.csv"
local SOUND_PATH = "src/ReplicatedStorage/Shared/Table/SoundDataSheet.txt"

local EXPECTED_STRINGS = {
	{
		key = "Boss.Callout.G02.Mirror",
		localizationKey = "Boss_Callout_G02_Mirror",
		source = "Boss is flexing! Smash the mirror or strike the Tail!",
		ko = "거울 보며 근육 자랑 중! 거울을 깨거나 꼬리를 노려라!",
	},
	{
		key = "Boss.Callout.G02.MirrorNoTail",
		localizationKey = "Boss_Callout_G02_MirrorNoTail",
		source = "Boss is flexing! Smash the mirror to topple it!",
		ko = "거울 보며 근육 자랑 중! 거울을 깨서 넘어뜨려라!",
	},
	{
		key = "Boss.Callout.G02.Shatter",
		localizationKey = "Boss_Callout_G02_Shatter",
		source = "Mirror shattered! Boss is devastated!",
		ko = "거울이 깨졌다! 보스가 충격을 받아 쓰러졌다!",
	},
	{
		key = "Boss.Gimmick.EgoMirror",
		localizationKey = "Boss_Gimmick_EgoMirror",
		source = "Ego Mirror",
		ko = "자아도취 거울",
	},
	{
		key = "Boss.Callout.G03.Squat",
		localizationKey = "Boss_Callout_G03_Squat",
		source = "Boss is overloading squats! Jump/dodge waves & strike its legs!",
		ko = "보스가 무리한 스쿼트 시작! 충격파를 넘고 다리를 노려라!",
	},
	{
		key = "Boss.Callout.G03.FinalRep",
		localizationKey = "Boss_Callout_G03_FinalRep",
		source = "Final Rep! Heavy shockwave incoming!",
		ko = "마지막 1회! 거대한 마무리 충격파가 온다!",
	},
	{
		key = "Boss.Callout.G03.Topple",
		localizationKey = "Boss_Callout_G03_Topple",
		source = "Overload topple! Plates scattered — strike now!",
		ko = "스쿼트 저지 성공! 원판이 흩어지며 엉덩방아를 찧었다!",
	},
	{
		key = "Boss.Callout.G03.Exhausted",
		localizationKey = "Boss_Callout_G03_Exhausted",
		source = "All reps done — boss is catching its breath!",
		ko = "5회 완주! 보스가 잠깐 숨을 고르고 있다!",
	},
	{
		key = "Boss.Gimmick.OverloadBarbell",
		localizationKey = "Boss_Gimmick_OverloadBarbell",
		source = "Overload Barbell",
		ko = "과적 바벨",
	},
	{
		key = "Boss.Callout.G01.Protein",
		localizationKey = "Boss_Callout_G01_Protein",
		source = "Boss spotted a protein shake! Chase and burst it down!",
		ko = "보스가 단백질 셰이커를 발견했다! 따라가서 화력을 집중하라!",
	},
	{
		key = "Boss.Callout.G01.Drink",
		localizationKey = "Boss_Callout_G01_Drink",
		source = "Boss is chugging protein! Deal heavy damage to interrupt!",
		ko = "보스가 단백질 폭풍 섭취 중! 집중 공격으로 저지하라!",
	},
	{
		key = "Boss.Callout.G01.Interrupt",
		localizationKey = "Boss_Callout_G01_Interrupt",
		source = "Spit-take! Boss dropped the shaker — strike now!",
		ko = "섭취 저지 성공! 음료를 뿜으며 쓰러졌다 — 지금 공격하라!",
	},
	{
		key = "Boss.Callout.G01.Rage",
		localizationKey = "Boss_Callout_G01_Rage",
		source = "Protein Rush! Boss power & speed surged — watch out!",
		ko = "단백질 폭주! 보스의 공격력과 속도가 급상승했다!",
	},
	{
		key = "Boss.Callout.G01.Exhausted",
		localizationKey = "Boss_Callout_G01_Exhausted",
		source = "Protein crash! Boss is catching its breath!",
		ko = "폭주 반동! 보스가 잠깐 숨을 고르고 있다!",
	},
	{
		key = "Boss.Gimmick.ProteinShaker",
		localizationKey = "Boss_Gimmick_ProteinShaker",
		source = "Protein Shaker",
		ko = "단백질 셰이커",
	},
	{
		key = "Boss.Callout.G04.Spawn",
		localizationKey = "Boss_Callout_G04_Spawn",
		source = "Boss grabbed a heavy kettlebell! Watch the swing!",
		ko = "보스가 초대형 케틀벨을 잡았다! 스윙을 주시하라!",
	},
	{
		key = "Boss.Callout.G04.Slip",
		localizationKey = "Boss_Callout_G04_Slip",
		source = "Kettlebell slipped! Dodge the path and wall bounce!",
		ko = "케틀벨이 손에서 미끄러졌다! 궤도와 벽 바운스를 피해라!",
	},
	{
		key = "Boss.Callout.G04.OffBalance",
		localizationKey = "Boss_Callout_G04_OffBalance",
		source = "Boss lost its balance! Strike now to knock it down!",
		ko = "보스가 균형을 잃고 휘청인다! 지금 공격해 넘어뜨려라!",
	},
	{
		key = "Boss.Callout.G04.Topple",
		localizationKey = "Boss_Callout_G04_Topple",
		source = "Timber! Off-balance boss knocked flat — strike now!",
		ko = "균형 붕괴 성공! 보스가 완전히 쓰러졌다 — 지금 공격하라!",
	},
	{
		key = "Boss.Callout.G04.Recovered",
		localizationKey = "Boss_Callout_G04_Recovered",
		source = "Boss caught its footing just in time!",
		ko = "보스가 간신히 균형을 되찾았다!",
	},
	{
		key = "Boss.Gimmick.DisasterKettlebell",
		localizationKey = "Boss_Gimmick_DisasterKettlebell",
		source = "Disaster Kettlebell",
		ko = "대참사 케틀벨",
	},
	{
		key = "Boss.Callout.G06.Spawn",
		localizationKey = "Boss_Callout_G06_Spawn",
		source = "Treadmill dropped! Hit the front Speed + button!",
		ko = "러닝머신 등장! 전면 속도 + 버튼을 공격하라!",
	},
	{
		key = "Boss.Callout.G06.SpeedUp",
		localizationKey = "Boss_Callout_G06_SpeedUp",
		source = "Speed up! Keep hitting the Speed + button to 999!",
		ko = "속도 상승! 속도 + 버튼을 계속 쳐서 999까지 올려라!",
	},
	{
		key = "Boss.Callout.G06.Overdrive",
		localizationKey = "Boss_Callout_G06_Overdrive",
		source = "SPEED 999 OVERDRIVE! Boss is flying into the wall!",
		ko = "속도 999 폭주! 보스가 벽으로 날아간다!",
	},
	{
		key = "Boss.Callout.G06.WallCrash",
		localizationKey = "Boss_Callout_G06_WallCrash",
		source = "CRASH! Boss slammed into the wall — strike now!",
		ko = "벽 충돌 성공! 보스가 뻗었다 — 지금 공격하라!",
	},
	{
		key = "Boss.Callout.G06.Finished",
		localizationKey = "Boss_Callout_G06_Finished",
		source = "Boss finished its cardio warm-up!",
		ko = "보스가 유산소 운동을 무사히 마쳤다!",
	},
	{
		key = "Boss.Gimmick.OverdriveTreadmill",
		localizationKey = "Boss_Gimmick_OverdriveTreadmill",
		source = "Overdrive Treadmill",
		ko = "폭주 러닝머신",
	},
	{
		key = "Boss.Callout.G05.Spawn",
		localizationKey = "Boss_Callout_G05_Spawn",
		source = "Push-up mat! Dodge the +/× lanes & attack to stack plates!",
		ko = "팔굽혀펴기 매트! +/× 충격파 사이로 파고들어 원판을 쌓아라!",
	},
	{
		key = "Boss.Callout.G05.BackPlate",
		localizationKey = "Boss_Callout_G05_BackPlate",
		source = "Weight plate stacked on the boss's back! Keep attacking!",
		ko = "보스 등에 원판 적재! 계속 공격해 짓눌러라!",
	},
	{
		key = "Boss.Callout.G05.Crush",
		localizationKey = "Boss_Callout_G05_Crush",
		source = "OVERLOAD CRUSH! Boss flattened under 3 plates — strike now!",
		ko = "과부하 붕괴! 보스가 원판에 깔렸다 — 지금 공격하라!",
	},
	{
		key = "Boss.Callout.G05.Finisher",
		localizationKey = "Boss_Callout_G05_Finisher",
		source = "Boss finished all 5 push-ups! Watch out for the chest-pump wave!",
		ko = "팔굽혀펴기 5회 완주! 가슴 펌핑 충격파를 조심하라!",
	},
	{
		key = "Boss.Callout.G05.Completed",
		localizationKey = "Boss_Callout_G05_Completed",
		source = "Boss is catching its breath after push-ups!",
		ko = "보스가 팔굽혀펴기를 마치고 숨을 고른다!",
	},
	{
		key = "Boss.Gimmick.PushUpMat",
		localizationKey = "Boss_Gimmick_PushUpMat",
		source = "Push-Up Mat",
		ko = "팔굽혀펴기 매트",
	},
	{
		key = "Boss.Callout.G07.Spawn",
		localizationKey = "Boss_Callout_G07_Spawn",
		source = "Cheat Day feast! Grab the 3 dishes first for Heal + ATK Buff!",
		ko = "치팅데이 음식 쟁탈전! 3개 음식을 먼저 먹어 회복+공격 버프를 챙겨라!",
	},
	{
		key = "Boss.Callout.G07.PlayerClaim",
		localizationKey = "Boss_Callout_G07_PlayerClaim",
		source = "Dish claimed! HP healed & Cheat Day ATK Buff active!",
		ko = "음식 선점! 체력 회복 & 치팅데이 공격력 버프 발동!",
	},
	{
		key = "Boss.Callout.G07.BellySlam",
		localizationKey = "Boss_Callout_G07_BellySlam",
		source = "Boss ate the food! Watch out for the Belly Slam shockwave!",
		ko = "보스가 음식을 먹었다! 거대한 배치기 충격파를 조심하라!",
	},
	{
		key = "Boss.Callout.G07.Tantrum",
		localizationKey = "Boss_Callout_G07_Tantrum",
		source = "ALL 3 STOLEN! Boss is throwing a tantrum — strike while it's down!",
		ko = "3개 모두 빼앗겼다! 보스가 바닥에서 떼를 쓴다 — 지금 공격하라!",
	},
	{
		key = "Boss.Callout.G07.Fed",
		localizationKey = "Boss_Callout_G07_Fed",
		source = "Boss is stuffed and catching its breath!",
		ko = "보스가 배부르게 먹고 숨을 고른다!",
	},
	{
		key = "Boss.Gimmick.CheatBurger",
		localizationKey = "Boss_Gimmick_CheatBurger",
		source = "Cheat Burger",
		ko = "치팅 버거",
	},
	{
		key = "Boss.Gimmick.CheatPizza",
		localizationKey = "Boss_Gimmick_CheatPizza",
		source = "Cheat Pizza",
		ko = "치팅 피자",
	},
	{
		key = "Boss.Gimmick.CheatChicken",
		localizationKey = "Boss_Gimmick_CheatChicken",
		source = "Cheat Chicken",
		ko = "치팅 치킨",
	},
	{
		key = "Boss.Callout.G08.Spawn",
		localizationKey = "Boss_Callout_G08_Spawn",
		source = "Flex Battle! Wait for the green flash, then strike to win the Best-of-3!",
		ko = "근육 대결! 초록 신호가 뜰 때 공격해 3판 2선승으로 자존심을 꺾어라!",
	},
	{
		key = "Boss.Callout.G08.Window",
		localizationKey = "Boss_Callout_G08_Window",
		source = "ATTACK NOW! Strike to counter the boss's pose!",
		ko = "지금 공격! 보스의 포즈를 받아쳐라!",
	},
	{
		key = "Boss.Callout.G08.EarlyMiss",
		localizationKey = "Boss_Callout_G08_EarlyMiss",
		source = "Too early! Wait for the ring to flash before attacking!",
		ko = "너무 빨랐다! 링이 초록으로 빛날 때까지 기다려라!",
	},
	{
		key = "Boss.Callout.G08.PlayerRound",
		localizationKey = "Boss_Callout_G08_PlayerRound",
		source = "FLEX COUNTER! Boss's pride is cracking!",
		ko = "포즈 카운터 성공! 보스의 자존심에 금이 갔다!",
	},
	{
		key = "Boss.Callout.G08.BossRound",
		localizationKey = "Boss_Callout_G08_BossRound",
		source = "Boss won the pose! Dodge the Flex Shockwave!",
		ko = "보스가 포즈에서 이겼다! 근육 압박 충격파를 회피하라!",
	},
	{
		key = "Boss.Callout.G08.PlayerWin",
		localizationKey = "Boss_Callout_G08_PlayerWin",
		source = "PRIDE SHATTERED! Boss collapsed — unleash everything!",
		ko = "자존심 완전 붕괴! 보스가 쓰러졌다 — 지금 총공격하라!",
	},
	{
		key = "Boss.Callout.G08.BossWin",
		localizationKey = "Boss_Callout_G08_BossWin",
		source = "Boss claimed the Flex Crown and is catching its breath!",
		ko = "보스가 근육 대결에서 승리하고 숨을 고른다!",
	},
	{
		key = "Boss.Gimmick.FlexPodium",
		localizationKey = "Boss_Gimmick_FlexPodium",
		source = "FLEX BATTLE",
		ko = "근육 대결",
	},
}

local EXPECTED_SFX = {
	{
		id = 92,
		key = "BossMirrorAppear",
		spatial = "World3D",
		assetId = "rbxassetid://9119902088",
		volume = 0.85,
		speedMin = 1.35,
		speedMax = 1.45,
		cooldown = 0.2,
		priority = 86,
		minDist = 18,
		maxDist = 160,
		fadeOut = 0.1,
		maxDuration = 1.8,
	},
	{
		id = 93,
		key = "BossMirrorSparkle",
		spatial = "World3D",
		assetId = "rbxassetid://9119144736",
		volume = 0.55,
		speedMin = 1.45,
		speedMax = 1.55,
		cooldown = 0.15,
		priority = 78,
		minDist = 16,
		maxDist = 150,
		fadeOut = 0.08,
		maxDuration = 0.9,
	},
	{
		id = 94,
		key = "BossMirrorShatter",
		spatial = "Global2D",
		assetId = "rbxassetid://9114863539",
		volume = 0.95,
		speedMin = 1.15,
		speedMax = 1.25,
		cooldown = 0.15,
		priority = 92,
		minDist = 0,
		maxDist = 0,
		fadeOut = 0.12,
		maxDuration = 2.2,
	},
}

local EXPECTED_G03_SFX = {
	{
		id = 95,
		key = "BossBarbellDrop",
		spatial = "World3D",
		assetId = "rbxassetid://9114863539",
		volume = 0.88,
		speedMin = 0.78,
		speedMax = 0.86,
		cooldown = 0.2,
		maxConcurrent = 2,
		priority = 86,
		minDist = 18,
		maxDist = 160,
		fadeOut = 0.12,
		maxDuration = 1.8,
	},
	{
		id = 96,
		key = "BossBarbellClank",
		spatial = "World3D",
		assetId = "rbxassetid://9119902088",
		volume = 0.72,
		speedMin = 0.92,
		speedMax = 1.04,
		cooldown = 0.15,
		maxConcurrent = 2,
		priority = 80,
		minDist = 16,
		maxDist = 150,
		fadeOut = 0.08,
		maxDuration = 1.0,
	},
	{
		id = 97,
		key = "BossSquatWave",
		spatial = "World3D",
		assetId = "rbxassetid://9114863539",
		volume = 0.82,
		speedMin = 0.90,
		speedMax = 1.02,
		cooldown = 0.15,
		maxConcurrent = 3,
		priority = 85,
		minDist = 18,
		maxDist = 170,
		fadeOut = 0.12,
		maxDuration = 1.6,
	},
	{
		id = 98,
		key = "BossSquatTopple",
		spatial = "Global2D",
		assetId = "rbxassetid://9114863539",
		volume = 0.96,
		speedMin = 1.08,
		speedMax = 1.18,
		cooldown = 0.15,
		maxConcurrent = 2,
		priority = 92,
		minDist = 0,
		maxDist = 0,
		fadeOut = 0.15,
		maxDuration = 2.4,
	},
}

local function findLocalizationRow(rows: { { [string]: string } }, key: string): { [string]: string }?
	for _, row in rows do
		if row.Key == key then
			return row
		end
	end
	return nil
end

return function(t: any)
	local assert = t.assert

	t.test(
		"WildHunter.csv and LocalizationKeys expose all G02, G03, G01, G04, G06, G05, G07, and G08 EN+KO strings",
		function()
			local rows = CsvParser.parseRows(fs.readFile(LOCALIZATION_PATH) :: string)
			for _, expected in EXPECTED_STRINGS do
				local row = findLocalizationRow(rows, expected.key)
				if row == nil then
					error("missing localization key " .. expected.key)
				end
				assert.equal(row.Source, expected.source)
				assert.equal(row.ko, expected.ko)
				assert.equal((LocalizationKeys :: any)[expected.localizationKey], expected.key)
			end
		end
	)

	t.test("SoundDataSheet contains G02 cues BossMirrorAppear/Sparkle/Shatter at Id 92..94", function()
		local catalog = SoundTableLoader.build(CsvParser.parseRows(fs.readFile(SOUND_PATH) :: string))
		for _, expected in EXPECTED_SFX do
			local row = SoundTableLoader.resolve(catalog, expected.key)
			if row == nil then
				error("missing sound key " .. expected.key)
			end
			assert.equal(row.Id, expected.id)
			assert.equal(row.SoundKey, expected.key)
			assert.equal(row.Category, "Combat")
			assert.equal(row.SpatialMode, expected.spatial)
			assert.equal(row.AssetId, expected.assetId)
			assert.near(row.Volume, expected.volume)
			assert.near(row.PlaybackSpeedMin, expected.speedMin)
			assert.near(row.PlaybackSpeedMax, expected.speedMax)
			assert.equal(row.Looped, false)
			assert.near(row.Cooldown, expected.cooldown)
			assert.equal(row.MaxConcurrent, 2)
			assert.equal(row.Priority, expected.priority)
			assert.equal(row.RollOffMinDistance, expected.minDist)
			assert.equal(row.RollOffMaxDistance, expected.maxDist)
			assert.near(row.FadeIn, 0)
			assert.near(row.FadeOut, expected.fadeOut)
			assert.near(row.MaxDuration, expected.maxDuration)
			assert.equal(row.Enabled, true)
		end
	end)

	t.test("shouldPreemptCallout blocks low-priority G02 banners over climax, part-break, and timeout", function()
		assert.truthy(BossGymComedyRules.shouldPreemptCallout(nil, "BossG02Mirror"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout(nil, "BossG02MirrorNoTail"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout("BossG02Mirror", "BossG02Shatter"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout("BossG02Mirror", "BossPartBreak"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout("BossEyeLock", "BossG02Mirror"))

		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossClimaxCombo", "BossG02Mirror"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossClimaxCombo", "BossG02MirrorNoTail"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossPartBreak", "BossG02Mirror"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossPartBreak", "BossG02MirrorNoTail"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossTimerExpired", "BossG02Mirror"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossTimerExpired", "BossG02MirrorNoTail"))

		assert.truthy(BossGymComedyRules.shouldPreemptCallout("BossClimaxCombo", "BossG02Shatter"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout("BossPartBreak", "BossKnockdown"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout("BossG02Mirror", "BossG02Mirror"))
	end)

	t.test("resolveMirrorVfxCounts returns full and reduced sparkle/shard budgets", function()
		local full = BossGymComedyRules.resolveMirrorVfxCounts(false)
		assert.equal(full.sparkleHearts, 6)
		assert.equal(full.shatterShards, 12)

		local defaulted = BossGymComedyRules.resolveMirrorVfxCounts(nil)
		assert.equal(defaulted.sparkleHearts, 6)
		assert.equal(defaulted.shatterShards, 12)

		local reduced = BossGymComedyRules.resolveMirrorVfxCounts(true)
		assert.equal(reduced.sparkleHearts, 3)
		assert.equal(reduced.shatterShards, 6)
	end)

	t.test("SoundDataSheet contains G03 cues BossBarbellDrop/Clank and BossSquatWave/Topple at Id 95..98", function()
		local catalog = SoundTableLoader.build(CsvParser.parseRows(fs.readFile(SOUND_PATH) :: string))
		for _, expected in EXPECTED_G03_SFX do
			local row = SoundTableLoader.resolve(catalog, expected.key)
			if row == nil then
				error("missing sound key " .. expected.key)
			end
			assert.equal(row.Id, expected.id)
			assert.equal(row.SoundKey, expected.key)
			assert.equal(row.Category, "Combat")
			assert.equal(row.SpatialMode, expected.spatial)
			assert.equal(row.AssetId, expected.assetId)
			assert.near(row.Volume, expected.volume)
			assert.near(row.PlaybackSpeedMin, expected.speedMin)
			assert.near(row.PlaybackSpeedMax, expected.speedMax)
			assert.equal(row.Looped, false)
			assert.near(row.Cooldown, expected.cooldown)
			assert.equal(row.MaxConcurrent, expected.maxConcurrent)
			assert.equal(row.Priority, expected.priority)
			assert.equal(row.RollOffMinDistance, expected.minDist)
			assert.equal(row.RollOffMaxDistance, expected.maxDist)
			assert.near(row.FadeIn, 0)
			assert.near(row.FadeOut, expected.fadeOut)
			assert.near(row.MaxDuration, expected.maxDuration)
			assert.equal(row.Enabled, true)
		end
	end)

	t.test("shouldPreemptCallout blocks low-priority G03 banners over climax, part-break, and timeout", function()
		assert.truthy(BossGymComedyRules.shouldPreemptCallout(nil, "BossG03Squat"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout(nil, "BossG03FinalRep"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout(nil, "BossG03Exhausted"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout("BossG03Squat", "BossG03Topple"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout("BossG03Squat", "BossPartBreak"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout("BossEyeLock", "BossG03Squat"))

		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossClimaxCombo", "BossG03Squat"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossClimaxCombo", "BossG03FinalRep"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossClimaxCombo", "BossG03Exhausted"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossPartBreak", "BossG03Squat"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossPartBreak", "BossG03FinalRep"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossPartBreak", "BossG03Exhausted"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossTimerExpired", "BossG03Squat"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossTimerExpired", "BossG03FinalRep"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossTimerExpired", "BossG03Exhausted"))

		assert.truthy(BossGymComedyRules.shouldPreemptCallout("BossClimaxCombo", "BossG03Topple"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout("BossPartBreak", "BossG03Topple"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout("BossTimerExpired", "BossG03Topple"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout("BossG03Squat", "BossG03Squat"))
	end)

	t.test("resolveSquatVfxCounts returns full, reduced, and clamped sweat/plate budgets", function()
		local full = BossGymComedyRules.resolveSquatVfxCounts(false, 3)
		assert.equal(full.sweatDrops, 6)
		assert.equal(full.scatterPlates, 6)

		local defaulted = BossGymComedyRules.resolveSquatVfxCounts(nil, nil)
		assert.equal(defaulted.sweatDrops, 6)
		assert.equal(defaulted.scatterPlates, 2)

		local reduced = BossGymComedyRules.resolveSquatVfxCounts(true, 3)
		assert.equal(reduced.sweatDrops, 3)
		assert.equal(reduced.scatterPlates, 3)

		local reducedNil = BossGymComedyRules.resolveSquatVfxCounts(true, nil)
		assert.equal(reducedNil.sweatDrops, 3)
		assert.equal(reducedNil.scatterPlates, 1)

		local minPairs = BossGymComedyRules.resolveSquatVfxCounts(false, 1)
		assert.equal(minPairs.scatterPlates, 2)
		local maxPairs = BossGymComedyRules.resolveSquatVfxCounts(false, 5)
		assert.equal(maxPairs.scatterPlates, 10)
		local overPairs = BossGymComedyRules.resolveSquatVfxCounts(false, 99)
		assert.equal(overPairs.scatterPlates, 10)
		local reducedOver = BossGymComedyRules.resolveSquatVfxCounts(true, 99)
		assert.equal(reducedOver.scatterPlates, 5)
		local reducedMin = BossGymComedyRules.resolveSquatVfxCounts(true, 0)
		assert.equal(reducedMin.scatterPlates, 1)

		local nanPairs = BossGymComedyRules.resolveSquatVfxCounts(false, 0 / 0)
		assert.equal(nanPairs.sweatDrops, 6)
		assert.equal(nanPairs.scatterPlates, 2)
		local infPairs = BossGymComedyRules.resolveSquatVfxCounts(true, math.huge)
		assert.equal(infPairs.sweatDrops, 3)
		assert.equal(infPairs.scatterPlates, 1)
	end)

	t.test("G03 squat waves resolve to WaveWall3D telegraph visual mode", function()
		assert.equal(
			TelegraphVisualRules.resolveTelegraphVisualMode("G03_SquatWave", "ExpandingJumpRing"),
			"WaveWall3D"
		)
		assert.equal(TelegraphVisualRules.resolveTelegraphVisualMode("G03_Finisher", "ExpandingJumpRing"), "WaveWall3D")
	end)

	t.test("SoundDataSheet contains G01 cues BossProteinSpot/Gulp/Spit/Toss/Rage at Id 100..104", function()
		local catalog = SoundTableLoader.build(CsvParser.parseRows(fs.readFile(SOUND_PATH) :: string))
		local expectedG01 = {
			{
				id = 100,
				key = "BossProteinSpot",
				spatial = "World3D",
				assetId = "rbxassetid://9119902088",
				volume = 0.85,
				speedMin = 1.22,
				speedMax = 1.34,
				cooldown = 0.2,
				maxConcurrent = 2,
				priority = 86,
				minDist = 18,
				maxDist = 160,
				fadeOut = 0.1,
				maxDuration = 1.6,
			},
			{
				id = 101,
				key = "BossProteinGulp",
				spatial = "World3D",
				assetId = "rbxassetid://9119144736",
				volume = 0.68,
				speedMin = 0.78,
				speedMax = 0.94,
				cooldown = 0.15,
				maxConcurrent = 2,
				priority = 80,
				minDist = 16,
				maxDist = 150,
				fadeOut = 0.08,
				maxDuration = 0.9,
			},
			{
				id = 102,
				key = "BossProteinSpit",
				spatial = "Global2D",
				assetId = "rbxassetid://9114863539",
				volume = 0.96,
				speedMin = 1.18,
				speedMax = 1.28,
				cooldown = 0.15,
				maxConcurrent = 2,
				priority = 92,
				minDist = 0,
				maxDist = 0,
				fadeOut = 0.15,
				maxDuration = 2.2,
			},
			{
				id = 103,
				key = "BossProteinToss",
				spatial = "World3D",
				assetId = "rbxassetid://9119902088",
				volume = 0.76,
				speedMin = 1.05,
				speedMax = 1.18,
				cooldown = 0.15,
				maxConcurrent = 2,
				priority = 82,
				minDist = 16,
				maxDist = 150,
				fadeOut = 0.1,
				maxDuration = 1.2,
			},
			{
				id = 104,
				key = "BossProteinRage",
				spatial = "Global2D",
				assetId = "rbxassetid://9114863539",
				volume = 0.92,
				speedMin = 0.74,
				speedMax = 0.84,
				cooldown = 0.2,
				maxConcurrent = 2,
				priority = 90,
				minDist = 0,
				maxDist = 0,
				fadeOut = 0.18,
				maxDuration = 2.4,
			},
		}
		for _, expected in expectedG01 do
			local row = SoundTableLoader.resolve(catalog, expected.key)
			if row == nil then
				error("missing sound key " .. expected.key)
			end
			assert.equal(row.Id, expected.id)
			assert.equal(row.SoundKey, expected.key)
			assert.equal(row.Category, "Combat")
			assert.equal(row.SpatialMode, expected.spatial)
			assert.equal(row.AssetId, expected.assetId)
			assert.near(row.Volume, expected.volume)
			assert.near(row.PlaybackSpeedMin, expected.speedMin)
			assert.near(row.PlaybackSpeedMax, expected.speedMax)
			assert.equal(row.Looped, false)
			assert.near(row.Cooldown, expected.cooldown)
			assert.equal(row.MaxConcurrent, expected.maxConcurrent)
			assert.equal(row.Priority, expected.priority)
			assert.equal(row.RollOffMinDistance, expected.minDist)
			assert.equal(row.RollOffMaxDistance, expected.maxDist)
			assert.near(row.FadeIn, 0)
			assert.near(row.FadeOut, expected.fadeOut)
			assert.near(row.MaxDuration, expected.maxDuration)
			assert.equal(row.Enabled, true)
		end
		local common = SoundTableLoader.resolve(catalog, "Common")
		assert.truthy(common ~= nil)
		assert.equal((common :: any).Id, 99)
	end)

	t.test("shouldPreemptCallout blocks low-priority G01 banners over climax, part-break, and timeout", function()
		assert.truthy(BossGymComedyRules.shouldPreemptCallout(nil, "BossG01Protein"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout(nil, "BossG01Drink"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout(nil, "BossG01Rage"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout(nil, "BossG01Exhausted"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout("BossG01Protein", "BossG01Interrupt"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout("BossG01Drink", "BossPartBreak"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout("BossEyeLock", "BossG01Protein"))

		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossClimaxCombo", "BossG01Protein"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossClimaxCombo", "BossG01Drink"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossClimaxCombo", "BossG01Rage"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossClimaxCombo", "BossG01Exhausted"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossPartBreak", "BossG01Protein"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossPartBreak", "BossG01Drink"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossPartBreak", "BossG01Rage"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossPartBreak", "BossG01Exhausted"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossTimerExpired", "BossG01Protein"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossTimerExpired", "BossG01Drink"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossTimerExpired", "BossG01Rage"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossTimerExpired", "BossG01Exhausted"))

		assert.truthy(BossGymComedyRules.shouldPreemptCallout("BossClimaxCombo", "BossG01Interrupt"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout("BossPartBreak", "BossG01Interrupt"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout("BossTimerExpired", "BossG01Interrupt"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout("BossG01Protein", "BossG01Protein"))
	end)

	t.test("resolveProteinVfxCounts returns full and reduced spit/gulp/dust budgets", function()
		local full = BossGymComedyRules.resolveProteinVfxCounts(false)
		assert.equal(full.spitDroplets, 10)
		assert.equal(full.gulpSplashes, 4)
		assert.equal(full.chaseDustPuffs, 5)

		local defaulted = BossGymComedyRules.resolveProteinVfxCounts(nil)
		assert.equal(defaulted.spitDroplets, 10)
		assert.equal(defaulted.gulpSplashes, 4)
		assert.equal(defaulted.chaseDustPuffs, 5)

		local reduced = BossGymComedyRules.resolveProteinVfxCounts(true)
		assert.equal(reduced.spitDroplets, 5)
		assert.equal(reduced.gulpSplashes, 2)
		assert.equal(reduced.chaseDustPuffs, 2)
	end)

	t.test("SoundDataSheet contains G04 cues BossKettlebellDrop/Swing/Slip/Bounce/Topple at Id 105..109", function()
		local catalog = SoundTableLoader.build(CsvParser.parseRows(fs.readFile(SOUND_PATH) :: string))
		local expectedG04 = {
			{
				id = 105,
				key = "BossKettlebellDrop",
				spatial = "World3D",
				assetId = "rbxassetid://9114863539",
				volume = 0.86,
				speedMin = 0.72,
				speedMax = 0.82,
				cooldown = 0.2,
				maxConcurrent = 2,
				priority = 86,
				minDist = 18,
				maxDist = 160,
				fadeOut = 0.12,
				maxDuration = 1.6,
			},
			{
				id = 106,
				key = "BossKettlebellSwing",
				spatial = "World3D",
				assetId = "rbxassetid://9119144736",
				volume = 0.72,
				speedMin = 0.86,
				speedMax = 1.12,
				cooldown = 0.15,
				maxConcurrent = 2,
				priority = 80,
				minDist = 16,
				maxDist = 150,
				fadeOut = 0.08,
				maxDuration = 1.0,
			},
			{
				id = 107,
				key = "BossKettlebellSlip",
				spatial = "Global2D",
				assetId = "rbxassetid://9119902088",
				volume = 0.90,
				speedMin = 1.28,
				speedMax = 1.38,
				cooldown = 0.15,
				maxConcurrent = 2,
				priority = 90,
				minDist = 0,
				maxDist = 0,
				fadeOut = 0.12,
				maxDuration = 1.6,
			},
			{
				id = 108,
				key = "BossKettlebellBounce",
				spatial = "World3D",
				assetId = "rbxassetid://9114863539",
				volume = 0.92,
				speedMin = 0.88,
				speedMax = 1.02,
				cooldown = 0.12,
				maxConcurrent = 3,
				priority = 88,
				minDist = 18,
				maxDist = 170,
				fadeOut = 0.12,
				maxDuration = 1.8,
			},
			{
				id = 109,
				key = "BossKettlebellTopple",
				spatial = "Global2D",
				assetId = "rbxassetid://9114863539",
				volume = 0.96,
				speedMin = 1.06,
				speedMax = 1.16,
				cooldown = 0.15,
				maxConcurrent = 2,
				priority = 92,
				minDist = 0,
				maxDist = 0,
				fadeOut = 0.15,
				maxDuration = 2.2,
			},
		}
		for _, expected in expectedG04 do
			local row = SoundTableLoader.resolve(catalog, expected.key)
			if row == nil then
				error("missing sound key " .. expected.key)
			end
			assert.equal(row.Id, expected.id)
			assert.equal(row.SoundKey, expected.key)
			assert.equal(row.Category, "Combat")
			assert.equal(row.SpatialMode, expected.spatial)
			assert.equal(row.AssetId, expected.assetId)
			assert.near(row.Volume, expected.volume)
			assert.near(row.PlaybackSpeedMin, expected.speedMin)
			assert.near(row.PlaybackSpeedMax, expected.speedMax)
			assert.equal(row.Looped, false)
			assert.near(row.Cooldown, expected.cooldown)
			assert.equal(row.MaxConcurrent, expected.maxConcurrent)
			assert.equal(row.Priority, expected.priority)
			assert.equal(row.RollOffMinDistance, expected.minDist)
			assert.equal(row.RollOffMaxDistance, expected.maxDist)
			assert.near(row.FadeIn, 0)
			assert.near(row.FadeOut, expected.fadeOut)
			assert.near(row.MaxDuration, expected.maxDuration)
			assert.equal(row.Enabled, true)
		end
	end)

	t.test("shouldPreemptCallout blocks low-priority G04 banners over climax, part-break, and timeout", function()
		assert.truthy(BossGymComedyRules.shouldPreemptCallout(nil, "BossG04Spawn"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout(nil, "BossG04Slip"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout(nil, "BossG04OffBalance"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout(nil, "BossG04Recovered"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout("BossG04Spawn", "BossG04Topple"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout("BossG04Slip", "BossPartBreak"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout("BossEyeLock", "BossG04Spawn"))

		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossClimaxCombo", "BossG04Spawn"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossClimaxCombo", "BossG04Slip"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossClimaxCombo", "BossG04OffBalance"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossClimaxCombo", "BossG04Recovered"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossPartBreak", "BossG04Spawn"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossPartBreak", "BossG04Slip"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossPartBreak", "BossG04OffBalance"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossPartBreak", "BossG04Recovered"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossTimerExpired", "BossG04Spawn"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossTimerExpired", "BossG04Slip"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossTimerExpired", "BossG04OffBalance"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossTimerExpired", "BossG04Recovered"))

		assert.truthy(BossGymComedyRules.shouldPreemptCallout("BossClimaxCombo", "BossG04Topple"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout("BossPartBreak", "BossG04Topple"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout("BossTimerExpired", "BossG04Topple"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout("BossG04Spawn", "BossG04Spawn"))
	end)

	t.test("resolveKettlebellVfxCounts returns full and reduced spark/debris/sweat budgets", function()
		local full = BossGymComedyRules.resolveKettlebellVfxCounts(false)
		assert.equal(full.slipSparks, 8)
		assert.equal(full.bounceDebris, 10)
		assert.equal(full.swingSweat, 4)

		local defaulted = BossGymComedyRules.resolveKettlebellVfxCounts(nil)
		assert.equal(defaulted.slipSparks, 8)
		assert.equal(defaulted.bounceDebris, 10)
		assert.equal(defaulted.swingSweat, 4)

		local reduced = BossGymComedyRules.resolveKettlebellVfxCounts(true)
		assert.equal(reduced.slipSparks, 4)
		assert.equal(reduced.bounceDebris, 5)
		assert.equal(reduced.swingSweat, 2)
	end)

	t.test(
		"SoundDataSheet contains G06 cues BossTreadmillDrop/ButtonBeep/Overdrive/Launch/WallCrash at Id 110..114",
		function()
			local catalog = SoundTableLoader.build(CsvParser.parseRows(fs.readFile(SOUND_PATH) :: string))
			local expectedG06 = {
				{
					id = 110,
					key = "BossTreadmillDrop",
					spatial = "World3D",
					assetId = "rbxassetid://9114863539",
					volume = 0.86,
					speedMin = 0.76,
					speedMax = 0.86,
					cooldown = 0.2,
					maxConcurrent = 2,
					priority = 86,
					minDist = 18,
					maxDist = 160,
					fadeOut = 0.12,
					maxDuration = 1.6,
				},
				{
					id = 111,
					key = "BossTreadmillButtonBeep",
					spatial = "World3D",
					assetId = "rbxassetid://9119902088",
					volume = 0.88,
					speedMin = 1.05,
					speedMax = 1.45,
					cooldown = 0.1,
					maxConcurrent = 3,
					priority = 88,
					minDist = 18,
					maxDist = 160,
					fadeOut = 0.08,
					maxDuration = 1.0,
				},
				{
					id = 112,
					key = "BossTreadmillOverdrive",
					spatial = "Global2D",
					assetId = "rbxassetid://9119902088",
					volume = 0.94,
					speedMin = 1.45,
					speedMax = 1.60,
					cooldown = 0.15,
					maxConcurrent = 2,
					priority = 92,
					minDist = 0,
					maxDist = 0,
					fadeOut = 0.12,
					maxDuration = 1.8,
				},
				{
					id = 113,
					key = "BossTreadmillLaunch",
					spatial = "Global2D",
					assetId = "rbxassetid://9119144736",
					volume = 0.90,
					speedMin = 1.20,
					speedMax = 1.35,
					cooldown = 0.15,
					maxConcurrent = 2,
					priority = 90,
					minDist = 0,
					maxDist = 0,
					fadeOut = 0.12,
					maxDuration = 1.4,
				},
				{
					id = 114,
					key = "BossTreadmillWallCrash",
					spatial = "Global2D",
					assetId = "rbxassetid://9114863539",
					volume = 0.98,
					speedMin = 0.86,
					speedMax = 0.96,
					cooldown = 0.15,
					maxConcurrent = 2,
					priority = 94,
					minDist = 0,
					maxDist = 0,
					fadeOut = 0.15,
					maxDuration = 2.2,
				},
			}
			for _, expected in expectedG06 do
				local row = SoundTableLoader.resolve(catalog, expected.key)
				if row == nil then
					error("missing sound key " .. expected.key)
				end
				assert.equal(row.Id, expected.id)
				assert.equal(row.SoundKey, expected.key)
				assert.equal(row.Category, "Combat")
				assert.equal(row.SpatialMode, expected.spatial)
				assert.equal(row.AssetId, expected.assetId)
				assert.near(row.Volume, expected.volume)
				assert.near(row.PlaybackSpeedMin, expected.speedMin)
				assert.near(row.PlaybackSpeedMax, expected.speedMax)
				assert.equal(row.Looped, false)
				assert.near(row.Cooldown, expected.cooldown)
				assert.equal(row.MaxConcurrent, expected.maxConcurrent)
				assert.equal(row.Priority, expected.priority)
				assert.equal(row.RollOffMinDistance, expected.minDist)
				assert.equal(row.RollOffMaxDistance, expected.maxDist)
				assert.near(row.FadeIn, 0)
				assert.near(row.FadeOut, expected.fadeOut)
				assert.near(row.MaxDuration, expected.maxDuration)
				assert.equal(row.Enabled, true)
			end
		end
	)

	t.test("shouldPreemptCallout blocks low-priority G06 banners over climax, part-break, and timeout", function()
		assert.truthy(BossGymComedyRules.shouldPreemptCallout(nil, "BossG06Spawn"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout(nil, "BossG06SpeedUp"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout(nil, "BossG06Overdrive"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout(nil, "BossG06Finished"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout("BossG06Spawn", "BossG06WallCrash"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout("BossG06SpeedUp", "BossPartBreak"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout("BossEyeLock", "BossG06Spawn"))

		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossClimaxCombo", "BossG06Spawn"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossClimaxCombo", "BossG06SpeedUp"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossClimaxCombo", "BossG06Overdrive"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossClimaxCombo", "BossG06Finished"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossPartBreak", "BossG06Spawn"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossPartBreak", "BossG06SpeedUp"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossPartBreak", "BossG06Overdrive"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossPartBreak", "BossG06Finished"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossTimerExpired", "BossG06Spawn"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossTimerExpired", "BossG06SpeedUp"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossTimerExpired", "BossG06Overdrive"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossTimerExpired", "BossG06Finished"))

		assert.truthy(BossGymComedyRules.shouldPreemptCallout("BossClimaxCombo", "BossG06WallCrash"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout("BossPartBreak", "BossG06WallCrash"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout("BossTimerExpired", "BossG06WallCrash"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout("BossG06Spawn", "BossG06Spawn"))
	end)

	t.test("resolveTreadmillVfxCounts returns full and reduced spark/debris budgets", function()
		local full = BossGymComedyRules.resolveTreadmillVfxCounts(false)
		assert.equal(full.buttonSparks, 6)
		assert.equal(full.launchSparks, 10)
		assert.equal(full.wallDebris, 12)

		local defaulted = BossGymComedyRules.resolveTreadmillVfxCounts(nil)
		assert.equal(defaulted.buttonSparks, 6)
		assert.equal(defaulted.launchSparks, 10)
		assert.equal(defaulted.wallDebris, 12)

		local reduced = BossGymComedyRules.resolveTreadmillVfxCounts(true)
		assert.equal(reduced.buttonSparks, 3)
		assert.equal(reduced.launchSparks, 5)
		assert.equal(reduced.wallDebris, 6)
	end)

	t.test(
		"SoundDataSheet contains G05 cues BossPushUpMatDrop/Shockwave/PlateClang/Crush/FinisherPulse at Id 115..119",
		function()
			local catalog = SoundTableLoader.build(CsvParser.parseRows(fs.readFile(SOUND_PATH) :: string))
			local expectedG05 = {
				{
					id = 115,
					key = "BossPushUpMatDrop",
					spatial = "World3D",
					assetId = "rbxassetid://9114863539",
					volume = 0.82,
					speedMin = 0.82,
					speedMax = 0.92,
					cooldown = 0.2,
					maxConcurrent = 2,
					priority = 84,
					minDist = 18,
					maxDist = 160,
					fadeOut = 0.12,
					maxDuration = 1.4,
				},
				{
					id = 116,
					key = "BossPushUpShockwave",
					spatial = "World3D",
					assetId = "rbxassetid://9114863539",
					volume = 0.90,
					speedMin = 0.95,
					speedMax = 1.15,
					cooldown = 0.12,
					maxConcurrent = 3,
					priority = 88,
					minDist = 20,
					maxDist = 180,
					fadeOut = 0.10,
					maxDuration = 1.5,
				},
				{
					id = 117,
					key = "BossPushUpPlateClang",
					spatial = "Global2D",
					assetId = "rbxassetid://9119902088",
					volume = 0.88,
					speedMin = 1.00,
					speedMax = 1.28,
					cooldown = 0.12,
					maxConcurrent = 3,
					priority = 90,
					minDist = 0,
					maxDist = 0,
					fadeOut = 0.08,
					maxDuration = 1.2,
				},
				{
					id = 118,
					key = "BossPushUpCrush",
					spatial = "Global2D",
					assetId = "rbxassetid://9114863539",
					volume = 0.98,
					speedMin = 0.78,
					speedMax = 0.88,
					cooldown = 0.15,
					maxConcurrent = 2,
					priority = 94,
					minDist = 0,
					maxDist = 0,
					fadeOut = 0.15,
					maxDuration = 2.2,
				},
				{
					id = 119,
					key = "BossPushUpFinisherPulse",
					spatial = "Global2D",
					assetId = "rbxassetid://9119144736",
					volume = 0.92,
					speedMin = 0.88,
					speedMax = 0.98,
					cooldown = 0.15,
					maxConcurrent = 2,
					priority = 90,
					minDist = 0,
					maxDist = 0,
					fadeOut = 0.12,
					maxDuration = 1.8,
				},
			}
			for _, expected in expectedG05 do
				local row = SoundTableLoader.resolve(catalog, expected.key)
				if row == nil then
					error("missing sound key " .. expected.key)
				end
				assert.equal(row.Id, expected.id)
				assert.equal(row.SoundKey, expected.key)
				assert.equal(row.Category, "Combat")
				assert.equal(row.SpatialMode, expected.spatial)
				assert.equal(row.AssetId, expected.assetId)
				assert.near(row.Volume, expected.volume)
				assert.near(row.PlaybackSpeedMin, expected.speedMin)
				assert.near(row.PlaybackSpeedMax, expected.speedMax)
				assert.equal(row.Looped, false)
				assert.near(row.Cooldown, expected.cooldown)
				assert.equal(row.MaxConcurrent, expected.maxConcurrent)
				assert.equal(row.Priority, expected.priority)
				assert.equal(row.RollOffMinDistance, expected.minDist)
				assert.equal(row.RollOffMaxDistance, expected.maxDist)
				assert.near(row.FadeIn, 0)
				assert.near(row.FadeOut, expected.fadeOut)
				assert.near(row.MaxDuration, expected.maxDuration)
				assert.equal(row.Enabled, true)
			end
		end
	)

	t.test("shouldPreemptCallout blocks low-priority G05 banners over climax, part-break, and timeout", function()
		assert.truthy(BossGymComedyRules.shouldPreemptCallout(nil, "BossG05Spawn"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout(nil, "BossG05BackPlate"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout(nil, "BossG05Finisher"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout(nil, "BossG05Completed"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout("BossG05Spawn", "BossG05Crush"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout("BossG05BackPlate", "BossPartBreak"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout("BossEyeLock", "BossG05Spawn"))

		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossClimaxCombo", "BossG05Spawn"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossClimaxCombo", "BossG05BackPlate"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossClimaxCombo", "BossG05Finisher"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossClimaxCombo", "BossG05Completed"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossPartBreak", "BossG05Spawn"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossPartBreak", "BossG05BackPlate"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossPartBreak", "BossG05Finisher"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossPartBreak", "BossG05Completed"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossTimerExpired", "BossG05Spawn"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossTimerExpired", "BossG05BackPlate"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossTimerExpired", "BossG05Finisher"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossTimerExpired", "BossG05Completed"))

		assert.truthy(BossGymComedyRules.shouldPreemptCallout("BossClimaxCombo", "BossG05Crush"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout("BossPartBreak", "BossG05Crush"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout("BossTimerExpired", "BossG05Crush"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout("BossG05Spawn", "BossG05Spawn"))
	end)

	t.test("resolvePushUpVfxCounts returns full and reduced lane/plate/crush budgets", function()
		local full = BossGymComedyRules.resolvePushUpVfxCounts(false)
		assert.equal(full.laneSparks, 8)
		assert.equal(full.plateSparks, 6)
		assert.equal(full.crushDebris, 12)

		local defaulted = BossGymComedyRules.resolvePushUpVfxCounts(nil)
		assert.equal(defaulted.laneSparks, 8)
		assert.equal(defaulted.plateSparks, 6)
		assert.equal(defaulted.crushDebris, 12)

		local reduced = BossGymComedyRules.resolvePushUpVfxCounts(true)
		assert.equal(reduced.laneSparks, 4)
		assert.equal(reduced.plateSparks, 3)
		assert.equal(reduced.crushDebris, 6)
	end)

	t.test(
		"SoundDataSheet contains G07 cues BossCheatDaySpawn/PlayerEat/BossEat/BellySlam/Tantrum at Id 120..124",
		function()
			local catalog = SoundTableLoader.build(CsvParser.parseRows(fs.readFile(SOUND_PATH) :: string))
			local expectedG07 = {
				{
					id = 120,
					key = "BossCheatDaySpawn",
					spatial = "Global2D",
					assetId = "rbxassetid://9119902088",
					volume = 0.86,
					speedMin = 1.10,
					speedMax = 1.22,
					cooldown = 0.2,
					maxConcurrent = 2,
					priority = 86,
					minDist = 0,
					maxDist = 0,
					fadeOut = 0.10,
					maxDuration = 1.4,
				},
				{
					id = 121,
					key = "BossCheatDayPlayerEat",
					spatial = "Global2D",
					assetId = "rbxassetid://9119144736",
					volume = 0.90,
					speedMin = 1.18,
					speedMax = 1.32,
					cooldown = 0.1,
					maxConcurrent = 3,
					priority = 90,
					minDist = 0,
					maxDist = 0,
					fadeOut = 0.08,
					maxDuration = 1.2,
				},
				{
					id = 122,
					key = "BossCheatDayBossEat",
					spatial = "World3D",
					assetId = "rbxassetid://9114863539",
					volume = 0.86,
					speedMin = 0.92,
					speedMax = 1.04,
					cooldown = 0.15,
					maxConcurrent = 2,
					priority = 88,
					minDist = 18,
					maxDist = 160,
					fadeOut = 0.10,
					maxDuration = 1.3,
				},
				{
					id = 123,
					key = "BossCheatDayBellySlam",
					spatial = "World3D",
					assetId = "rbxassetid://9114863539",
					volume = 0.98,
					speedMin = 0.74,
					speedMax = 0.84,
					cooldown = 0.15,
					maxConcurrent = 2,
					priority = 94,
					minDist = 22,
					maxDist = 190,
					fadeOut = 0.15,
					maxDuration = 2.0,
				},
				{
					id = 124,
					key = "BossCheatDayTantrum",
					spatial = "Global2D",
					assetId = "rbxassetid://9119902088",
					volume = 0.94,
					speedMin = 1.35,
					speedMax = 1.50,
					cooldown = 0.15,
					maxConcurrent = 2,
					priority = 94,
					minDist = 0,
					maxDist = 0,
					fadeOut = 0.12,
					maxDuration = 1.8,
				},
			}
			for _, expected in expectedG07 do
				local row = SoundTableLoader.resolve(catalog, expected.key)
				if row == nil then
					error("missing sound key " .. expected.key)
				end
				assert.equal(row.Id, expected.id)
				assert.equal(row.SoundKey, expected.key)
				assert.equal(row.Category, "Combat")
				assert.equal(row.SpatialMode, expected.spatial)
				assert.equal(row.AssetId, expected.assetId)
				assert.near(row.Volume, expected.volume)
				assert.near(row.PlaybackSpeedMin, expected.speedMin)
				assert.near(row.PlaybackSpeedMax, expected.speedMax)
				assert.equal(row.Looped, false)
				assert.near(row.Cooldown, expected.cooldown)
				assert.equal(row.MaxConcurrent, expected.maxConcurrent)
				assert.equal(row.Priority, expected.priority)
				assert.equal(row.RollOffMinDistance, expected.minDist)
				assert.equal(row.RollOffMaxDistance, expected.maxDist)
				assert.near(row.FadeIn, 0)
				assert.near(row.FadeOut, expected.fadeOut)
				assert.near(row.MaxDuration, expected.maxDuration)
				assert.equal(row.Enabled, true)
			end
		end
	)

	t.test("shouldPreemptCallout blocks low-priority G07 banners over climax, part-break, and timeout", function()
		assert.truthy(BossGymComedyRules.shouldPreemptCallout(nil, "BossG07Spawn"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout(nil, "BossG07PlayerClaim"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout(nil, "BossG07BellySlam"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout(nil, "BossG07Fed"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout("BossG07Spawn", "BossG07Tantrum"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout("BossG07PlayerClaim", "BossPartBreak"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout("BossEyeLock", "BossG07Spawn"))

		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossClimaxCombo", "BossG07Spawn"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossClimaxCombo", "BossG07PlayerClaim"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossClimaxCombo", "BossG07BellySlam"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossClimaxCombo", "BossG07Fed"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossPartBreak", "BossG07Spawn"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossPartBreak", "BossG07PlayerClaim"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossPartBreak", "BossG07BellySlam"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossPartBreak", "BossG07Fed"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossTimerExpired", "BossG07Spawn"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossTimerExpired", "BossG07PlayerClaim"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossTimerExpired", "BossG07BellySlam"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossTimerExpired", "BossG07Fed"))

		assert.truthy(BossGymComedyRules.shouldPreemptCallout("BossClimaxCombo", "BossG07Tantrum"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout("BossPartBreak", "BossG07Tantrum"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout("BossTimerExpired", "BossG07Tantrum"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout("BossG07Spawn", "BossG07Spawn"))
	end)

	t.test("resolveCheatDayVfxCounts returns full and reduced claim/slam/tantrum budgets", function()
		local full = BossGymComedyRules.resolveCheatDayVfxCounts(false)
		assert.equal(full.claimSparks, 8)
		assert.equal(full.bellySlamDebris, 10)
		assert.equal(full.tantrumSparks, 12)

		local defaulted = BossGymComedyRules.resolveCheatDayVfxCounts(nil)
		assert.equal(defaulted.claimSparks, 8)
		assert.equal(defaulted.bellySlamDebris, 10)
		assert.equal(defaulted.tantrumSparks, 12)

		local reduced = BossGymComedyRules.resolveCheatDayVfxCounts(true)
		assert.equal(reduced.claimSparks, 4)
		assert.equal(reduced.bellySlamDebris, 5)
		assert.equal(reduced.tantrumSparks, 6)
	end)

	t.test(
		"SoundDataSheet contains G08 cues BossFlexBattleSpawn/Window/Counter/Shockwave/Collapse at Id 125..129",
		function()
			local catalog = SoundTableLoader.build(CsvParser.parseRows(fs.readFile(SOUND_PATH) :: string))
			local expectedG08 = {
				{
					id = 125,
					key = "BossFlexBattleSpawn",
					spatial = "Global2D",
					assetId = "rbxassetid://9119902088",
					volume = 0.88,
					speedMin = 1.04,
					speedMax = 1.14,
					cooldown = 0.2,
					maxConcurrent = 2,
					priority = 86,
					minDist = 0,
					maxDist = 0,
					fadeOut = 0.10,
					maxDuration = 1.5,
				},
				{
					id = 126,
					key = "BossFlexBattleWindow",
					spatial = "Global2D",
					assetId = "rbxassetid://9119144736",
					volume = 0.92,
					speedMin = 1.28,
					speedMax = 1.38,
					cooldown = 0.1,
					maxConcurrent = 2,
					priority = 92,
					minDist = 0,
					maxDist = 0,
					fadeOut = 0.06,
					maxDuration = 0.9,
				},
				{
					id = 127,
					key = "BossFlexBattleCounter",
					spatial = "Global2D",
					assetId = "rbxassetid://9119144736",
					volume = 0.94,
					speedMin = 1.12,
					speedMax = 1.24,
					cooldown = 0.1,
					maxConcurrent = 2,
					priority = 92,
					minDist = 0,
					maxDist = 0,
					fadeOut = 0.08,
					maxDuration = 1.2,
				},
				{
					id = 128,
					key = "BossFlexBattleShockwave",
					spatial = "World3D",
					assetId = "rbxassetid://9114863539",
					volume = 0.96,
					speedMin = 0.78,
					speedMax = 0.88,
					cooldown = 0.15,
					maxConcurrent = 2,
					priority = 94,
					minDist = 20,
					maxDist = 180,
					fadeOut = 0.14,
					maxDuration = 1.9,
				},
				{
					id = 129,
					key = "BossFlexBattleCollapse",
					spatial = "Global2D",
					assetId = "rbxassetid://9119902088",
					volume = 0.94,
					speedMin = 0.82,
					speedMax = 0.92,
					cooldown = 0.15,
					maxConcurrent = 2,
					priority = 94,
					minDist = 0,
					maxDist = 0,
					fadeOut = 0.14,
					maxDuration = 1.9,
				},
			}
			for _, expected in expectedG08 do
				local row = SoundTableLoader.resolve(catalog, expected.key)
				if row == nil then
					error("missing sound key " .. expected.key)
				end
				assert.equal(row.Id, expected.id)
				assert.equal(row.SoundKey, expected.key)
				assert.equal(row.Category, "Combat")
				assert.equal(row.SpatialMode, expected.spatial)
				assert.equal(row.AssetId, expected.assetId)
				assert.near(row.Volume, expected.volume)
				assert.near(row.PlaybackSpeedMin, expected.speedMin)
				assert.near(row.PlaybackSpeedMax, expected.speedMax)
				assert.equal(row.Looped, false)
				assert.near(row.Cooldown, expected.cooldown)
				assert.equal(row.MaxConcurrent, expected.maxConcurrent)
				assert.equal(row.Priority, expected.priority)
				assert.equal(row.RollOffMinDistance, expected.minDist)
				assert.equal(row.RollOffMaxDistance, expected.maxDist)
				assert.near(row.FadeIn, 0)
				assert.near(row.FadeOut, expected.fadeOut)
				assert.near(row.MaxDuration, expected.maxDuration)
				assert.equal(row.Enabled, true)
			end
		end
	)

	t.test("shouldPreemptCallout blocks low-priority G08 banners over climax, part-break, and timeout", function()
		assert.truthy(BossGymComedyRules.shouldPreemptCallout(nil, "BossG08Spawn"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout(nil, "BossG08Window"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout(nil, "BossG08EarlyMiss"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout(nil, "BossG08PlayerRound"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout(nil, "BossG08BossRound"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout(nil, "BossG08BossWin"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout("BossG08Spawn", "BossG08PlayerWin"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout("BossG08Window", "BossPartBreak"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout("BossEyeLock", "BossG08Spawn"))

		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossClimaxCombo", "BossG08Spawn"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossClimaxCombo", "BossG08Window"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossClimaxCombo", "BossG08EarlyMiss"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossClimaxCombo", "BossG08PlayerRound"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossClimaxCombo", "BossG08BossRound"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossClimaxCombo", "BossG08BossWin"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossPartBreak", "BossG08Spawn"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossPartBreak", "BossG08Window"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossPartBreak", "BossG08EarlyMiss"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossPartBreak", "BossG08PlayerRound"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossPartBreak", "BossG08BossRound"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossPartBreak", "BossG08BossWin"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossTimerExpired", "BossG08Spawn"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossTimerExpired", "BossG08Window"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossTimerExpired", "BossG08EarlyMiss"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossTimerExpired", "BossG08PlayerRound"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossTimerExpired", "BossG08BossRound"))
		assert.falsy(BossGymComedyRules.shouldPreemptCallout("BossTimerExpired", "BossG08BossWin"))

		assert.truthy(BossGymComedyRules.shouldPreemptCallout("BossClimaxCombo", "BossG08PlayerWin"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout("BossPartBreak", "BossG08PlayerWin"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout("BossTimerExpired", "BossG08PlayerWin"))
		assert.truthy(BossGymComedyRules.shouldPreemptCallout("BossG08Spawn", "BossG08Spawn"))
	end)

	t.test("resolveFlexBattleVfxCounts returns full and reduced counter/shockwave/collapse budgets", function()
		local full = BossGymComedyRules.resolveFlexBattleVfxCounts(false)
		assert.equal(full.counterSparks, 10)
		assert.equal(full.shockwaveDebris, 10)
		assert.equal(full.collapseSparks, 12)

		local defaulted = BossGymComedyRules.resolveFlexBattleVfxCounts(nil)
		assert.equal(defaulted.counterSparks, 10)
		assert.equal(defaulted.shockwaveDebris, 10)
		assert.equal(defaulted.collapseSparks, 12)

		local reduced = BossGymComedyRules.resolveFlexBattleVfxCounts(true)
		assert.equal(reduced.counterSparks, 5)
		assert.equal(reduced.shockwaveDebris, 5)
		assert.equal(reduced.collapseSparks, 6)
	end)

	t.test("SoundDataSheet contains unified BossPropSpawnPop and BossEmote cues at Id 130..135", function()
		local catalog = SoundTableLoader.build(CsvParser.parseRows(fs.readFile(SOUND_PATH) :: string))
		local expectedEmoteSfx = {
			{
				id = 130,
				key = "BossPropSpawnPop",
				spatial = "World3D",
				assetId = "rbxassetid://9119902088",
				volume = 0.86,
				speedMin = 1.12,
				speedMax = 1.24,
				cooldown = 0.10,
				maxConcurrent = 4,
				priority = 86,
				minDist = 18,
				maxDist = 170,
				fadeOut = 0.08,
				maxDuration = 1.1,
			},
			{
				id = 131,
				key = "BossEmoteSurprised",
				spatial = "Global2D",
				assetId = "rbxassetid://9119144736",
				volume = 0.88,
				speedMin = 1.26,
				speedMax = 1.36,
				cooldown = 0.10,
				maxConcurrent = 2,
				priority = 90,
				minDist = 0,
				maxDist = 0,
				fadeOut = 0.06,
				maxDuration = 0.8,
			},
			{
				id = 132,
				key = "BossEmoteHappy",
				spatial = "Global2D",
				assetId = "rbxassetid://9119902088",
				volume = 0.88,
				speedMin = 1.18,
				speedMax = 1.28,
				cooldown = 0.10,
				maxConcurrent = 2,
				priority = 90,
				minDist = 0,
				maxDist = 0,
				fadeOut = 0.08,
				maxDuration = 1.0,
			},
			{
				id = 133,
				key = "BossEmoteExcited",
				spatial = "Global2D",
				assetId = "rbxassetid://9119144736",
				volume = 0.90,
				speedMin = 1.08,
				speedMax = 1.18,
				cooldown = 0.10,
				maxConcurrent = 2,
				priority = 90,
				minDist = 0,
				maxDist = 0,
				fadeOut = 0.08,
				maxDuration = 1.0,
			},
			{
				id = 134,
				key = "BossEmoteFiredUp",
				spatial = "Global2D",
				assetId = "rbxassetid://9114863539",
				volume = 0.88,
				speedMin = 1.16,
				speedMax = 1.26,
				cooldown = 0.10,
				maxConcurrent = 2,
				priority = 90,
				minDist = 0,
				maxDist = 0,
				fadeOut = 0.08,
				maxDuration = 1.0,
			},
			{
				id = 135,
				key = "BossEmoteSmug",
				spatial = "Global2D",
				assetId = "rbxassetid://9119902088",
				volume = 0.90,
				speedMin = 0.96,
				speedMax = 1.06,
				cooldown = 0.10,
				maxConcurrent = 2,
				priority = 90,
				minDist = 0,
				maxDist = 0,
				fadeOut = 0.08,
				maxDuration = 1.1,
			},
		}
		for _, expected in expectedEmoteSfx do
			local row = SoundTableLoader.resolve(catalog, expected.key)
			if row == nil then
				error("missing sound key " .. expected.key)
			end
			assert.equal(row.Id, expected.id)
			assert.equal(row.SoundKey, expected.key)
			assert.equal(row.Category, "Combat")
			assert.equal(row.SpatialMode, expected.spatial)
			assert.equal(row.AssetId, expected.assetId)
			assert.near(row.Volume, expected.volume)
			assert.near(row.PlaybackSpeedMin, expected.speedMin)
			assert.near(row.PlaybackSpeedMax, expected.speedMax)
			assert.equal(row.Looped, false)
			assert.near(row.Cooldown, expected.cooldown)
			assert.equal(row.MaxConcurrent, expected.maxConcurrent)
			assert.equal(row.Priority, expected.priority)
			assert.equal(row.RollOffMinDistance, expected.minDist)
			assert.equal(row.RollOffMaxDistance, expected.maxDist)
			assert.near(row.FadeIn, 0)
			assert.near(row.FadeOut, expected.fadeOut)
			assert.near(row.MaxDuration, expected.maxDuration)
			assert.equal(row.Enabled, true)
		end
	end)

	t.test("getPatternEmoteProfile SFX cues exist in SoundDataSheet for G01..G08", function()
		local catalog = SoundTableLoader.build(CsvParser.parseRows(fs.readFile(SOUND_PATH) :: string))
		local patternIds = { "G01", "G02", "G03", "G04", "G05", "G06", "G07", "G08" }
		for _, patternId in patternIds do
			local profile = BossGymComedyRules.getPatternEmoteProfile(patternId :: any)
			local row = SoundTableLoader.resolve(catalog, profile.sfxCue)
			if row == nil then
				error("missing emote sfx cue " .. tostring(profile.sfxCue) .. " for " .. patternId)
			end
			assert.equal(row.SoundKey, profile.sfxCue)
			assert.equal(row.Enabled, true)
		end
		assert.truthy(SoundTableLoader.resolve(catalog, "BossEmoteSurprised") ~= nil)
		assert.truthy(SoundTableLoader.resolve(catalog, "BossPropSpawnPop") ~= nil)
	end)

	t.test("BossEmotesSlots covers IDs 1..6 and PRESENTATION_SCALE_MULT is 1.5", function()
		for id = 1, 6 do
			assert.equal(type(BossEmotesSlots.Slots[id]), "number")
		end
		assert.equal(BossEmotesSlots.Slots[1], 0)
		assert.equal(BossEmotesSlots.Slots[6], 5)
		assert.near(BossGymComedyRules.PRESENTATION_SCALE_MULT, 1.5)
		local scaledW, scaledH = BossGymComedyRules.scalePresentationSize(3.6, 3.6)
		assert.near(scaledW, 5.4)
		assert.near(scaledH, 5.4)
	end)
end
