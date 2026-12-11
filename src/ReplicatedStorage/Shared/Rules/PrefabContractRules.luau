--!strict
-- Pure prefab contract: Zone 1 manifest, deterministic prefab-name resolvers, client-mirror policy,
-- and snapshot validation (docs/ASSET_SPEC.md). No Roblox globals; adapters build the snapshots.

local PrefabContractRules = {}

export type PrefabCategory =
	"Weapon"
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
	Boss = true,
}

local CATEGORY_PREFIXES: { { prefix: string, category: PrefabCategory } } = {
	{ prefix = "Weapon_", category = "Weapon" },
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
	FieldMob = { "VFX_Origin", "UI_Overhead" },
	Boss = { "VFX_Origin", "UI_Overhead" },
	Landmark = { "VFX_Origin" },
}

local NON_COLLIDING_CATEGORIES: { [string]: boolean } = {
	Weapon = true,
	CaptureCage = true,
	FieldMob = true,
	Boss = true,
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

local function sanitizeLevel(level: number): number
	if not isFinite(level) or level < 1 then
		return 1
	end
	return math.floor(level)
end

local function tierFromLevel(level: number): number
	return math.clamp(math.floor((sanitizeLevel(level) - 1) / 2) + 1, 1, 5)
end

function PrefabContractRules.defaultZone1Manifest(): { ManifestEntry }
	local manifest: { ManifestEntry } = {}
	local function add(prefabName: string, category: PrefabCategory)
		table.insert(manifest, {
			prefabName = prefabName,
			category = category,
			clientVisible = PrefabContractRules.shouldMirrorToClient(category),
		})
	end

	for _, weaponType in ipairs({ "Greatsword", "Hammer", "DualBlades", "Staff" }) do
		add(WEAPON_PREFABS[weaponType], "Weapon")
	end
	for tier = 1, 5 do
		add("TrainingDummy_Lv" .. tier, "TrainingDummy")
	end
	for tier = 1, 5 do
		add("PenFence_Lv" .. tier, "PenFence")
	end
	for grade = 1, 5 do
		add("CaptureCage_G" .. grade, "CaptureCage")
	end
	add("Mob_MossSlime", "FieldMob")
	add("Mob_FangBoar", "FieldMob")
	add("Mob_CaveStalker", "FieldMob")
	add("Boss_AshWyvern", "Boss")
	add("Prop_DungeonWarpGate", "Landmark")
	add("Prop_BossEntranceGate", "Landmark")
	add("Prop_BossArenaBarrier", "Landmark")
	return manifest
end

function PrefabContractRules.inferCategory(prefabName: string): PrefabCategory?
	if type(prefabName) ~= "string" then
		return nil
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

function PrefabContractRules.resolveDummyPrefabName(dummyLevel: number): string
	return "TrainingDummy_Lv" .. tierFromLevel(dummyLevel)
end

function PrefabContractRules.resolvePenFencePrefabName(penLevel: number, explicitPrefabName: string?): string
	local explicit = trimmed(explicitPrefabName)
	if explicit ~= nil then
		return explicit
	end
	return "PenFence_Lv" .. tierFromLevel(penLevel)
end

function PrefabContractRules.resolveCagePrefabName(gradeId: number): string
	local grade = if isFinite(gradeId) and gradeId >= 1 then math.clamp(math.floor(gradeId), 1, 5) else 1
	return "CaptureCage_G" .. grade
end

local function validateBossParts(parts: { PartSnapshot }, errors: { string }, warnings: { string })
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
		end
	end
	if not hasBreakPart then
		table.insert(warnings, "Boss has no part with BreakPartId")
	elseif not hasBreakable and not hasInvalidRatio then
		table.insert(errors, "Boss has BreakPartId parts but none with BreakThresholdRatio > 0")
	end
	if not hasWeakZone then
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
	if (category == "FieldMob" or category == "Boss") and snapshot.primaryPartName ~= "HumanoidRootPart" then
		table.insert(errors, "PrimaryPart must be HumanoidRootPart")
	end
	if category == "Boss" then
		validateBossParts(snapshot.parts, errors, warnings)
	end

	local required = REQUIRED_ATTACHMENTS[category]
	if required ~= nil then
		for _, attachmentName in ipairs(required) do
			if snapshot.attachmentNames[attachmentName] ~= true then
				table.insert(warnings, "Missing Attachment '" .. attachmentName .. "'")
			end
		end
	end

	if NON_COLLIDING_CATEGORIES[category] then
		for _, part in ipairs(snapshot.parts) do
			if part.name ~= "HumanoidRootPart" and part.canCollide then
				table.insert(warnings, string.format("Visual part '%s' has CanCollide = true", part.name))
			end
		end
	end

	return { valid = #errors == 0, warnings = warnings, errors = errors }
end

return PrefabContractRules
