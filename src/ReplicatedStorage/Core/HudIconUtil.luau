--!strict
-- HudIcons atlas registry (128x128 cells, 8x8) plus stable icon ids.

local AtlasUtil = require(script.Parent.AtlasUtil)
local Slots = require(script.Parent.Atlases.HudIconsSlots)
local Pages = require(script.Parent.Atlases.HudIconsPages)

local registry = AtlasUtil.createRegistry(Slots, Pages)

local function hasAtlas(entityId: number): boolean
	local info = registry.get(entityId)
	return info ~= nil and info.HasAtlas
end

local HudIconUtil = {
	Ids = table.freeze({
		Settings = 9001,
		Equipment = 9002,
		Craft = 9003,
		Skills = 9004,
		Beasts = 9005,
		FriendBonus = 9006,
		Mastery = 9007,
		Gold = 9008,
		SkillSpecial = 9009,
		Skill1 = 9010,
		Skill2 = 9011,
		SkillDodge = 9012,
		Pvp = 9013,
		Attack = 9014,
		Jump = 9015,
		OrbHealth = 9016,
		OrbGreatsword = 9017,
		OrbHammer = 9018,
		OrbDualBlades = 9019,
		OrbStaff = 9020,
		OrbGlassOverlay = 9021,
		SlotEmptyWeapon = 9022,
		SlotEmptyHead = 9023,
		SlotEmptyShoulder = 9024,
		SlotEmptyTorso = 9025,
		SlotEmptyBracers = 9026,
		SlotEmptyHands = 9027,
		SlotEmptyBelt = 9028,
		SlotEmptyLegs = 9029,
		SlotEmptyFeet = 9030,
		SlotEmptyNecklace = 9031,
		SlotEmptyEarring = 9032,
		SlotEmptyRing = 9033,
		SlotEmptyCharm = 9034,
		StatAttackPower = 9035,
		StatCritRate = 9036,
		StatMaxHP = 9037,
		StatDefense = 9038,
		StatFocus = 9039,
		StatMoveSpeed = 9040,
		StatEvadeDistance = 9041,
		StatEnergyGain = 9042,
		StatSkillHealBonus = 9043,
		StatEnclosureGoldRate = 9044,
		StatDummyMasteryRate = 9045,
		StatMythicDropDouble = 9046,
		UiBag = 9047,
		UiLock = 9048,
		UiUnlock = 9049,
		UiCloseX = 9050,
		CageG1 = 9051,
		CageG2 = 9052,
		CageG3 = 9053,
		CageG4 = 9054,
		CageG5 = 9055,
		UiCageTab = 9056,
	}),
	-- Capture Cage grade 1..5 -> HudIcons sprite. Index 0 is unused.
	CageIconByGrade = table.freeze({
		[1] = 9051,
		[2] = 9052,
		[3] = 9053,
		[4] = 9054,
		[5] = 9055,
	} :: { [number]: number }),
	-- Equipment slot id -> faded empty-slot silhouette (RingL / RingR share the Ring silhouette).
	EmptySlotBySlot = table.freeze({
		Weapon = 9022,
		Head = 9023,
		Shoulder = 9024,
		Torso = 9025,
		Bracers = 9026,
		Hands = 9027,
		Belt = 9028,
		Legs = 9029,
		Feet = 9030,
		Necklace = 9031,
		Earring = 9032,
		Ring = 9033,
		RingL = 9033,
		RingR = 9033,
		Charm = 9034,
	} :: { [string]: number }),
	-- Stat key (STAT_NAME_KEYS in the equipment HUD) -> stat icon id.
	StatIconByKey = table.freeze({
		AttackPower = 9035,
		CritRate = 9036,
		MaxHP = 9037,
		Defense = 9038,
		Focus = 9039,
		MoveSpeed = 9040,
		EvadeDistance = 9041,
		EnergyGain = 9042,
		SkillHealBonus = 9043,
		EnclosureGoldRate = 9044,
		DummyMasteryRate = 9045,
		MythicDropDouble = 9046,
	} :: { [string]: number }),
	get = registry.get,
	apply = registry.apply,
	clear = registry.clear,
	getAtlasAssetIds = registry.getAtlasAssetIds,
	setAtlasImageId = registry.setAtlasImageId,
	getCell = registry.get,
	hasAtlas = hasAtlas,
	applyIcon = registry.apply,
	applyToImage = registry.apply,
}

return HudIconUtil
