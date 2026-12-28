--!strict
-- Tunable Roblox Marketplace IDs & pricing for WildHunter Dual Monetization.
-- Placeholder IDs (0) return "ProductNotConfigured" until configured in Creator Hub.

export type StepUpTierConfig = {
	tier: number,
	totalMult: number,
	priceRobux: number,
	gamePassId: number,
}

local MonetizationConfig = {
	-- 5-tier Permanent Step-Up EXP Gamepass (2x -> 4x -> 8x -> 16x -> 32x)
	StepUpTiers = {
		{ tier = 1, totalMult = 2, priceRobux = 3, gamePassId = 0 },
		{ tier = 2, totalMult = 4, priceRobux = 19, gamePassId = 0 },
		{ tier = 3, totalMult = 8, priceRobux = 79, gamePassId = 0 },
		{ tier = 4, totalMult = 16, priceRobux = 249, gamePassId = 0 },
		{ tier = 5, totalMult = 32, priceRobux = 599, gamePassId = 0 },
	} :: { StepUpTierConfig },

	-- 30-Day Personal Monthly Boost DevProduct (299 R$: 2x EXP + 2x Elite/Boss gear & mat drops; Capture Cage stays 1)
	MonthlyBoost = {
		devProductId = 0,
		priceRobux = 299,
		durationDays = 30,
		expMultiplier = 2,
		eliteBossDropMultiplier = 2,
	},

	-- Maximum idempotent receipt entries persisted per player profile.
	ReceiptLedgerMaxEntries = 100,
}

return MonetizationConfig
