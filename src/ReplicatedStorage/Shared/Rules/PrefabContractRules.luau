--!strict
-- Pure prefab contract: Zone 1 manifest, deterministic prefab-name resolvers, client-mirror policy,
-- and snapshot validation (docs/ASSET_SPEC.md). No Roblox globals; adapters build the snapshots.

local PrefabContractRules = {}

export type PrefabCategory =
	"Weapon"
	| "MobWeapon"
	| "TrainingDummy"
	| "PenFence"
	| "CaptureCage"
	| "FieldMob"
	| "Boss"
	| "Landmark"
	| "PlayerPlot"

export type ManifestEntry = {
	prefabName: string,
	category: PrefabCategory,
	clientVisible: boolean,
}

export type PartSnapshot = {
	name: string,
	canCollide: boolean,
	canQuery: boolean,
	hitZone: string?,
	hitZoneMult: number?,
	breakPartId: string?,
	breakThresholdRatio: number?,
}

export type PrefabSnapshot = {
	prefabName: string,
	hasPrimaryPart: boolean,
	primaryPartName: string?,
	attachmentNames: { [string]: boolean },
	parts: { PartSnapshot },
	hasHumanoidRigDescription: boolean?,
	hasAnimationController: boolean?,
	hasHumanoid: boolean?,
}

export type ValidationResult = {
	valid: boolean,
	warnings: { string },
	errors: { string },
}

local WEAPON_PREFABS: { [string]: string } = {
	Greatsword = "Weapon_Greatsword_01",
	Hammer = "Weapon_Hammer_01",
	DualBlades = "Weapon_DualBlades_01",
	Staff = "Weapon_Staff_01",
}
local DEFAULT_WEAPON_PREFAB = "Weapon_Greatsword_01"

local MIRRORED_CATEGORIES: { [string]: boolean } = {
	FieldMob = true,
	CaptureCage = true,
	Weapon = true,
	MobWeapon = true,
	Boss = true,
}

local CATEGORY_PREFIXES: { { prefix: string, category: PrefabCategory } } = {
	{ prefix = "Weapon_", category = "Weapon" },
	{ prefix = "MobWeapon_", category = "MobWeapon" },
	{ prefix = "TrainingDummy_", category = "TrainingDummy" },
	{ prefix = "PenFence_", category = "PenFence" },
	{ prefix = "CaptureCage_", category = "CaptureCage" },
	{ prefix = "Mob_", category = "FieldMob" },
	{ prefix = "Boss_", category = "Boss" },
	{ prefix = "Prop_", category = "Landmark" },
	{ prefix = "PlayerPlotTemplate", category = "PlayerPlot" },
}

local REQUIRED_ATTACHMENTS: { [string]: { string } } = {
	Weapon = { "WeaponGrip", "HitboxStart", "HitboxEnd", "VFX_Origin" },
	TrainingDummy = { "VFX_Origin", "UI_Overhead" },
	CaptureCage = { "CarryGrip", "VFX_Origin", "UI_Overhead" },
	Landmark = { "VFX_Origin" },
}

local NON_COLLIDING_CATEGORIES: { [string]: boolean } = {
	Weapon = true,
	MobWeapon = true,
	CaptureCage = true,
	FieldMob = true,
	Boss = true,
}

local COLLISION_WARN_CATEGORIES: { [string]: boolean } = {
	Weapon = true,
	MobWeapon = true,
	CaptureCage = true,
}

local VALID_HIT_ZONES: { [string]: boolean } = {
	Weak = true,
	Normal = true,
	Armored = true,
}

local function isFinite(value: number?): boolean
	return value ~= nil and value == value and value ~= math.huge and value ~= -math.huge
end

local function trimmed(value: string?): string?
	if type(value) ~= "string" then
		return nil
	end
	local text = string.match(value, "^%s*(.-)%s*$")
	if text == nil or text == "" then
		return nil
	end
	return text
end

function PrefabContractRules.expectedManifest(): { ManifestEntry }
	local manifest: { ManifestEntry } = {}
	local function add(prefabName: string, category: PrefabCategory)
		table.insert(manifest, {
			prefabName = prefabName,
			category = category,
			clientVisible = PrefabContractRules.shouldMirrorToClient(category),
		})
	end

	for _, weaponType in ipairs({ "Greatsword", "Hammer", "DualBlades", "Staff" }) do
		add("UserWeapon/" .. WEAPON_PREFABS[weaponType], "Weapon")
	end
	add("MonsterWeapon/Sword1", "MobWeapon")
	add("MonsterWeapon/DumbbellHammer", "MobWeapon")
	add("MonsterWeapon/ProteinWand", "MobWeapon")
	add("MonsterWeapon/Kettlebell", "MobWeapon")
	add("MonsterWeapon/BarbellSpear", "MobWeapon")
	add("MonsterWeapon/WristCrossbow", "MobWeapon")
	for level = 1, 30 do
		add("TrainingDummy_Lv" .. level, "TrainingDummy")
	end
	for tier = 1, 15 do
		add("PenFence_Lv" .. tier, "PenFence")
	end
	for grade = 1, 5 do
		add("CaptureCage_G" .. grade, "CaptureCage")
	end
	for stage = 1, 15 do
		add("Stage" .. stage .. "/Normal1", "FieldMob")
		add("Stage" .. stage .. "/Normal2", "FieldMob")
		add("Stage" .. stage .. "/Normal3", "FieldMob")
	end
	add("Tutorial/Boss", "Boss")
	for stage = 1, 15 do
		add("Stage" .. stage .. "/Boss", "Boss")
	end
	add("Prop_DungeonWarpGate", "Landmark")
	add("Prop_BossEntranceGate", "Landmark")
	add("Prop_BossArenaBarrier", "Landmark")
	return manifest
end

function PrefabContractRules.defaultZone1Manifest(): { ManifestEntry }
	return PrefabContractRules.expectedManifest()
end

function PrefabContractRules.inferCategory(prefabName: string): PrefabCategory?
	if type(prefabName) ~= "string" then
		return nil
	end
	if string.match(prefabName, "^UserWeapon/") ~= nil then
		return "Weapon"
	end
	if string.match(prefabName, "^MonsterWeapon/") ~= nil then
		return "MobWeapon"
	end
	if string.match(prefabName, "^Stage%d+/Boss") ~= nil or string.match(prefabName, "^Tutorial/Boss") ~= nil then
		return "Boss"
	end
	if string.match(prefabName, "^Stage%d+/Normal") ~= nil or string.match(prefabName, "^Stage%d+/Mob_") ~= nil then
		return "FieldMob"
	end
	for _, entry in ipairs(CATEGORY_PREFIXES) do
		if string.sub(prefabName, 1, #entry.prefix) == entry.prefix then
			return entry.category
		end
	end
	return nil
end

function PrefabContractRules.shouldMirrorToClient(category: PrefabCategory): boolean
	return MIRRORED_CATEGORIES[category] == true
end

function PrefabContractRules.resolveWeaponPrefabName(weaponType: string, explicitModelAssetId: string?): string
	local explicit = trimmed(explicitModelAssetId)
	if explicit ~= nil then
		return explicit
	end
	return WEAPON_PREFABS[weaponType] or DEFAULT_WEAPON_PREFAB
end

-- Resolves player weapon path under UserWeapon/. Already-prefixed paths stay unchanged.
function PrefabContractRules.resolveWeaponPrefabPath(weaponType: string, explicitModelAssetId: string?): string
	local name = PrefabContractRules.resolveWeaponPrefabName(weaponType, explicitModelAssetId)
	if string.find(name, "/", 1, true) ~= nil then
		return name
	end
	return "UserWeapon/" .. name
end

function PrefabContractRules.resolveDummyPrefabName(dummyLevel: number): string
	local level = if isFinite(dummyLevel) and dummyLevel >= 1 then math.clamp(math.floor(dummyLevel), 1, 30) else 1
	return "TrainingDummy_Lv" .. level
end

function PrefabContractRules.resolvePenFencePrefabName(penLevel: number, explicitPrefabName: string?): string
	local explicit = trimmed(explicitPrefabName)
	if explicit ~= nil then
		return explicit
	end
	local level = if isFinite(penLevel) then math.clamp(math.floor(penLevel), 1, 15) else 1
	return "PenFence_Lv" .. tostring(level)
end

function PrefabContractRules.resolveCagePrefabName(gradeId: number): string
	local grade = if isFinite(gradeId) and gradeId >= 1 then math.clamp(math.floor(gradeId), 1, 5) else 1
	return "CaptureCage_G" .. grade
end

-- Maps combat categories to Temp/<Name> while useTempPrefabs == true:
--   Boss      -> ("Temp/Boss1", true)
--   FieldMob  -> ("Temp/Normal1", true)
--   MobWeapon -> ("Temp/Sword1", true)
-- When useTempPrefabs ~= true:
--   empty name -> ("", false)
--   Weapon without "/" -> ("UserWeapon/" .. name, false)
--   MobWeapon without "/" -> ("MonsterWeapon/" .. name, false)
--   otherwise (Stage paths or already-prefixed names) -> (name, false)
function PrefabContractRules.resolveCombatPrefabPath(
	category: PrefabCategory,
	prefabName: string,
	useTempPrefabs: boolean?
): (string, boolean)
	local name = trimmed(prefabName) or ""
	if useTempPrefabs == true then
		if category == "Boss" then
			return "Temp/Boss1", true
		end
		if category == "FieldMob" then
			return "Temp/Normal1", true
		end
		if category == "MobWeapon" then
			return "Temp/Sword1", true
		end
		return name, false
	end
	if name == "" then
		return "", false
	end
	if string.find(name, "/", 1, true) == nil then
		if category == "Weapon" then
			return "UserWeapon/" .. name, false
		end
		if category == "MobWeapon" then
			return "MonsterWeapon/" .. name, false
		end
	end
	return name, false
end

-- Root mirror cleanup must never destroy Stage/UserWeapon/MonsterWeapon folders when only
-- checking root Model/BasePart names. Folders are destroyed only when mirroredFolders is provided.
function PrefabContractRules.shouldDestroyStaleMirror(
	isFolder: boolean,
	hasMirrorAttribute: boolean,
	childName: string,
	mirroredNames: { [string]: boolean },
	mirroredFolders: { [string]: boolean }?
): boolean
	if hasMirrorAttribute ~= true then
		return false
	end
	if isFolder then
		if mirroredFolders == nil then
			return false
		end
		return mirroredFolders[childName] ~= true
	end
	return mirroredNames[childName] ~= true
end

-- For "Stage<N>/Normal<K>" where K ~= "1", returns "Stage<N>/Normal1"; otherwise returns nil.
function PrefabContractRules.resolveStageFallbackPath(prefabPath: string?): string?
	if type(prefabPath) ~= "string" or prefabPath == "" then
		return nil
	end
	local stageFolder, index = string.match(prefabPath, "^(Stage%d+)/Normal(%d+)$")
	if stageFolder == nil or index == nil or index == "1" then
		return nil
	end
	return stageFolder .. "/Normal1"
end

local function validateBossParts(
	parts: { PartSnapshot },
	errors: { string },
	warnings: { string },
	skipWeakZoneWarning: boolean
)
	local hasBreakPart = false
	local hasBreakable = false
	local hasInvalidRatio = false
	local hasWeakZone = false
	for _, part in ipairs(parts) do
		if part.hitZone == "Weak" then
			hasWeakZone = true
		end
		if part.hitZone ~= nil and not VALID_HIT_ZONES[part.hitZone] then
			table.insert(errors, string.format("Part '%s' has invalid HitZone '%s'", part.name, part.hitZone))
		end
		if part.hitZoneMult ~= nil and (not isFinite(part.hitZoneMult) or (part.hitZoneMult :: number) <= 0) then
			table.insert(errors, string.format("Part '%s' has invalid HitZoneMult", part.name))
		end
		if part.breakPartId ~= nil then
			hasBreakPart = true
			local ratio = part.breakThresholdRatio
			-- ratio == 0 marks a non-breakable hitbox (e.g. Leg); negative, > 1, NaN, or missing still fail.
			if ratio == nil or not isFinite(ratio) or ratio < 0 or ratio > 1 then
				hasInvalidRatio = true
				table.insert(
					errors,
					string.format(
						"Part '%s' (BreakPartId '%s') has invalid BreakThresholdRatio",
						part.name,
						part.breakPartId
					)
				)
			elseif ratio > 0 then
				hasBreakable = true
			end
		elseif skipWeakZoneWarning == true then
			local lowerName = string.lower(part.name)
			if lowerName == "tail" or lowerName == "part_tail" then
				hasBreakPart = true
				hasBreakable = true
			end
		end
	end
	if not hasBreakPart then
		table.insert(warnings, "Boss has no part with BreakPartId")
	elseif not hasBreakable and not hasInvalidRatio then
		table.insert(errors, "Boss has BreakPartId parts but none with BreakThresholdRatio > 0")
	end
	if not hasWeakZone and not skipWeakZoneWarning then
		table.insert(warnings, "Boss has no part with HitZone 'Weak'")
	end
end

function PrefabContractRules.validatePrefabSnapshot(
	category: PrefabCategory,
	snapshot: PrefabSnapshot
): ValidationResult
	local errors: { string } = {}
	local warnings: { string } = {}

	if not snapshot.hasPrimaryPart then
		table.insert(errors, "Missing PrimaryPart")
	end
	local humanoidRigBoss = category == "Boss" and snapshot.hasHumanoidRigDescription == true
	if
		(category == "FieldMob" or category == "Boss")
		and snapshot.primaryPartName ~= "HumanoidRootPart"
		and not (humanoidRigBoss and snapshot.hasPrimaryPart)
	then
		table.insert(errors, "PrimaryPart must be HumanoidRootPart")
	end
	if category == "Boss" then
		validateBossParts(snapshot.parts, errors, warnings, humanoidRigBoss)
	end
	if category == "FieldMob" and snapshot.hasHumanoid == true then
		table.insert(warnings, "FieldMob should not contain Humanoid (use AnimationController R15)")
	end

	local skipGymPropVfx = category == "Landmark" and string.sub(snapshot.prefabName, 1, 8) == "Prop_Gym"
	local required = REQUIRED_ATTACHMENTS[category]
	if required ~= nil and not skipGymPropVfx then
		for _, attachmentName in ipairs(required) do
			if snapshot.attachmentNames[attachmentName] ~= true then
				table.insert(warnings, "Missing Attachment '" .. attachmentName .. "'")
			end
		end
	end

	if COLLISION_WARN_CATEGORIES[category] and NON_COLLIDING_CATEGORIES[category] then
		for _, part in ipairs(snapshot.parts) do
			if part.name ~= "HumanoidRootPart" and part.canCollide then
				table.insert(warnings, string.format("Visual part '%s' has CanCollide = true", part.name))
			end
		end
	end

	return { valid = #errors == 0, warnings = warnings, errors = errors }
end

return PrefabContractRules
