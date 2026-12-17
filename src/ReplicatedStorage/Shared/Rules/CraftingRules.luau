--!strict
-- Material crafting for weapons and 8-part armor. Grade is rolled on craft.
-- Failed crafts do not spend currency, materials, or the injected RNG.
-- Successful crafts return a new wallet and do not mutate the caller's tables.

local loadModule = require :: any
local BigNumberRules = if script then require((script.Parent :: any).BigNumberRules) else loadModule("./BigNumberRules")
local WeightedRollRules = if script
	then require((script.Parent :: any).WeightedRollRules)
	else loadModule("./WeightedRollRules")
local EquipmentAffixRules = if script
	then require((script.Parent :: any).EquipmentAffixRules)
	else loadModule("./EquipmentAffixRules")

local CraftingRules = {}

export type WeaponType = "Greatsword" | "Hammer" | "DualBlades" | "Staff"
export type ArmorSlot = "Head" | "Shoulder" | "Torso" | "Bracers" | "Hands" | "Belt" | "Legs" | "Feet"

export type MaterialCost = {
	itemId: number,
	count: number,
}

export type CraftWalletState = {
	hunterLevel: number,
	gold: number,
	materials: { [number]: number },
}

export type WeaponRecipe = {
	id: number,
	weaponType: WeaponType,
	tier: number?,
	fixedBaseOverrides: { [EquipmentAffixRules.ContinuousStatKey]: number }?,
	craftHunterLv: number,
	craftGold: number,
	craftMats: { MaterialCost },
	craftGradeWeights: { WeightedRollRules.WeightedEntry },
	canCraft: boolean?,
	isStarter: boolean?,
}

export type ArmorRecipe = {
	id: number,
	slot: ArmorSlot,
	setId: number,
	tier: number?,
	fixedBaseOverrides: { [EquipmentAffixRules.ContinuousStatKey]: number }?,
	unlockHunterLv: number,
	craftGold: number,
	craftMats: { MaterialCost },
	craftGradeWeights: { WeightedRollRules.WeightedEntry },
}

export type WeaponInstance = {
	uid: string,
	templateId: number,
	weaponType: WeaponType,
	gradeId: number,
	affixes: { EquipmentAffixRules.AffixEntry }?,
}

export type ArmorInstance = {
	uid: string,
	templateId: number,
	slot: ArmorSlot,
	setId: number,
	gradeId: number,
	affixes: { EquipmentAffixRules.AffixEntry }?,
}

local function trimSegment(segment: string): string
	local trimmed = string.match(segment, "^%s*(.-)%s*$")
	return trimmed or ""
end

function CraftingRules.parseMaterialList(raw: string): { MaterialCost }
	if type(raw) ~= "string" then
		error("malformed material token", 2)
	end
	if string.match(raw, "^%s*$") ~= nil then
		return {}
	end

	local costs: { MaterialCost } = {}
	local length = #raw
	local cursor = 1
	while cursor <= length do
		local semicolon = string.find(raw, ";", cursor, true)
		local stop = if semicolon then semicolon - 1 else length
		if stop >= cursor then
			local segment = trimSegment(string.sub(raw, cursor, stop))
			if segment ~= "" then
				local idText, countText = string.match(segment, "^(%d+):(%d+)$")
				if idText == nil or countText == nil then
					error("malformed material token: " .. segment, 2)
				end
				local itemId = tonumber(idText)
				local count = tonumber(countText)
				if itemId == nil or count == nil or itemId <= 0 or count <= 0 then
					error("non-positive itemId or count", 2)
				end
				table.insert(costs, {
					itemId = itemId,
					count = count,
				})
			end
		end
		if semicolon == nil then
			break
		end
		cursor = semicolon + 1
	end
	return costs
end

function CraftingRules.canCraft(
	wallet: CraftWalletState,
	requiredHunterLv: number,
	craftGold: number,
	craftMats: { MaterialCost }
): (boolean, string?)
	if wallet.hunterLevel < requiredHunterLv then
		return false, "HunterLevelTooLow"
	end
	if wallet.gold < craftGold then
		return false, "InsufficientGold"
	end
	for _, cost in craftMats do
		local have = wallet.materials[cost.itemId] or 0
		if have < cost.count then
			return false, "InsufficientMaterials"
		end
	end
	return true, nil
end

local function spendWallet(wallet: CraftWalletState, craftGold: number, craftMats: { MaterialCost }): CraftWalletState
	local materials = table.clone(wallet.materials)
	for _, cost in craftMats do
		local have = materials[cost.itemId] or 0
		materials[cost.itemId] = have - cost.count
	end
	return {
		hunterLevel = wallet.hunterLevel,
		gold = BigNumberRules.sub(wallet.gold, craftGold),
		materials = materials,
	}
end

local function rollGrade(
	recipeWeights: { WeightedRollRules.WeightedEntry },
	defaultGradeWeights: { WeightedRollRules.WeightedEntry },
	rng: () -> number,
	mythicDoubleActive: boolean?
): number
	local weights = recipeWeights
	if weights == nil or #weights == 0 then
		weights = defaultGradeWeights
	end
	return WeightedRollRules.roll(EquipmentAffixRules.applyMythicDoubleWeights(weights, mythicDoubleActive), rng)
end

local function rollGearAffixes(
	slot: EquipmentAffixRules.RollSlotKey,
	gradeId: number,
	tier: number?,
	fixedBaseOverrides: { [EquipmentAffixRules.ContinuousStatKey]: number }?,
	gradeStatMultById: { [number]: number }?,
	rng: () -> number
): { EquipmentAffixRules.AffixEntry }
	return EquipmentAffixRules.rollAffixes({
		slot = slot,
		gradeId = gradeId,
		tier = tier or 1,
		gradeStatMultById = gradeStatMultById,
		fixedBaseOverrides = fixedBaseOverrides,
	}, rng)
end

function CraftingRules.craftWeapon(
	wallet: CraftWalletState,
	recipe: WeaponRecipe,
	defaultGradeWeights: { WeightedRollRules.WeightedEntry },
	uid: string,
	rng: () -> number,
	gradeStatMultById: { [number]: number }?,
	mythicDoubleActive: boolean?
): (boolean, CraftWalletState | string, WeaponInstance?)
	if recipe.canCraft == false or recipe.isStarter == true then
		return false, "NotCraftable", nil
	end
	local affordable, reason = CraftingRules.canCraft(wallet, recipe.craftHunterLv, recipe.craftGold, recipe.craftMats)
	if not affordable then
		return false, reason or "InsufficientMaterials", nil
	end

	local gradeId = rollGrade(recipe.craftGradeWeights, defaultGradeWeights, rng, mythicDoubleActive)
	local nextWallet = spendWallet(wallet, recipe.craftGold, recipe.craftMats)
	return true,
		nextWallet,
		{
			uid = uid,
			templateId = recipe.id,
			weaponType = recipe.weaponType,
			gradeId = gradeId,
			affixes = rollGearAffixes(
				"Weapon",
				gradeId,
				recipe.tier,
				recipe.fixedBaseOverrides,
				gradeStatMultById,
				rng
			),
		}
end

function CraftingRules.craftArmor(
	wallet: CraftWalletState,
	recipe: ArmorRecipe,
	defaultGradeWeights: { WeightedRollRules.WeightedEntry },
	uid: string,
	rng: () -> number,
	gradeStatMultById: { [number]: number }?,
	mythicDoubleActive: boolean?
): (boolean, CraftWalletState | string, ArmorInstance?)
	local affordable, reason = CraftingRules.canCraft(wallet, recipe.unlockHunterLv, recipe.craftGold, recipe.craftMats)
	if not affordable then
		return false, reason or "InsufficientMaterials", nil
	end

	local gradeId = rollGrade(recipe.craftGradeWeights, defaultGradeWeights, rng, mythicDoubleActive)
	local nextWallet = spendWallet(wallet, recipe.craftGold, recipe.craftMats)
	return true,
		nextWallet,
		{
			uid = uid,
			templateId = recipe.id,
			slot = recipe.slot,
			setId = recipe.setId,
			gradeId = gradeId,
			affixes = rollGearAffixes(
				recipe.slot,
				gradeId,
				recipe.tier,
				recipe.fixedBaseOverrides,
				gradeStatMultById,
				rng
			),
		}
end

return CraftingRules
