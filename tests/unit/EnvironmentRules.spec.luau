--!strict

local EnvironmentRules = require("../../src/ReplicatedStorage/Shared/Rules/EnvironmentRules")

local NAN = 0 / 0

return function(t: any)
	local assert = t.assert

	t.test("lighting tiers repeat across all floors and default safely", function()
		local tier = EnvironmentRules.resolveLightingTier
		assert.equal(tier(nil), 1)
		for _, f in { 0, -1, NAN, math.huge, -math.huge } do
			assert.equal(tier(f), 1)
		end
		for f = 1, 15 do
			assert.equal(tier(f + 0.5), (f - 1) % 3 + 1)
			assert.equal(tier(f), (f - 1) % 3 + 1)
		end
	end)

	t.test("tier adjustments clamp and isolate all preset colors", function()
		local base = EnvironmentRules.getAtmospherePreset(1)
		local apply = EnvironmentRules.applyLightingTier
		for _, tier in { 1, NAN, -10, math.huge } do
			local copy = apply(base, tier)
			assert.truthy(copy ~= base)
			for key, value in base :: any do
				local other = (copy :: any)[key]
				if type(value) == "table" then
					assert.truthy(other ~= value)
					for channel, v in value do
						assert.equal(other[channel], v)
					end
				else
					assert.equal(other, value)
				end
			end
		end
		local mid = apply(base, 2.9)
		local deep = apply(base, 99)
		assert.equal(mid.clockTime, base.clockTime + 1.1)
		assert.equal(mid.brightness, base.brightness * 0.92)
		assert.equal(mid.density, base.density + 0.04)
		assert.equal(mid.haze, base.haze + 0.2)
		assert.equal(mid.glare, base.glare)
		assert.equal(deep.clockTime, base.clockTime + 2)
		assert.equal(deep.brightness, base.brightness * 0.84)
		assert.equal(deep.density, base.density + 0.08)
		assert.equal(deep.haze, base.haze + 0.4)
		assert.equal(deep.glare, base.glare + 0.1)
		deep.color.r = -1
		assert.truthy(base.color.r >= 0)
		assert.equal(apply(EnvironmentRules.getAtmospherePreset(15), 3).clockTime, 22)
	end)

	t.test("keeps telegraph and lobby floor layers ordered and sized", function()
		local layers = EnvironmentRules.DUNGEON_FLOOR_LAYERS
		assert.truthy(layers.telegraphFillTopOffset > layers.telegraphBaseTopOffset)
		assert.truthy(layers.telegraphBaseTopOffset > 0)
		assert.equal(layers.telegraphBaseTopOffset, 0.12)
		assert.equal(layers.telegraphFillTopOffset, 0.18)
		assert.equal(layers.telegraphBaseThickness, 0.18)
		assert.equal(layers.telegraphFillThickness, 0.18)

		local lobby = EnvironmentRules.LOBBY_FLOOR_LAYERS
		assert.truthy(lobby.plazaTopOffset < lobby.plotGroundTopOffset)
		assert.equal(lobby.plazaTopOffset, -0.04)
		assert.equal(lobby.plazaThickness, 1.0)
		assert.equal(lobby.plotGroundTopOffset, 0.0)
		assert.equal(lobby.plotGroundThickness, 1.0)
		assert.equal(EnvironmentRules.DEFAULT_WORLD_SIZE, 500)
	end)

	t.test("computes slab centers from top offsets and guards non-finite or negative thickness", function()
		assert.near(EnvironmentRules.computeSlabCenterY(0, -0.04, 1.0), -0.54)
		assert.near(EnvironmentRules.computeSlabCenterY(-500, 0.0, 2.0), -501)
		assert.near(EnvironmentRules.computeSlabCenterY(-500, 0.18, 0.06), -499.85)
		assert.near(EnvironmentRules.computeSlabCenterY(NAN, 0.04, 0.04), 0.02)
		assert.near(EnvironmentRules.computeSlabCenterY(10, NAN, 2), 9)
		assert.near(EnvironmentRules.computeSlabCenterY(0, 0.1, NAN), 0.1)
		assert.near(EnvironmentRules.computeSlabCenterY(0, 0.1, -4), 0.1)
		assert.near(EnvironmentRules.computeSlabCenterY(math.huge, 0, 2), -1)
		assert.near(EnvironmentRules.computeSlabCenterY(-math.huge, 0.2, 1), -0.3)
		assert.near(EnvironmentRules.computeSlabCenterY(5, math.huge, 1), 4.5)
		assert.near(EnvironmentRules.computeSlabCenterY(5, -math.huge, 1), 4.5)
		assert.near(EnvironmentRules.computeSlabCenterY(5, 0.2, math.huge), 5.2)
		assert.near(EnvironmentRules.computeSlabCenterY(5, 0.2, -math.huge), 5.2)
	end)

	t.test("keeps a telegraph raycast only when it is near the floor", function()
		assert.equal(EnvironmentRules.resolveTelegraphSurfaceY(-500, nil), -500)
		assert.equal(EnvironmentRules.resolveTelegraphSurfaceY(-500, NAN), -500)
		assert.equal(EnvironmentRules.resolveTelegraphSurfaceY(-500, math.huge), -500)
		assert.equal(EnvironmentRules.resolveTelegraphSurfaceY(-500, -math.huge), -500)
		assert.equal(EnvironmentRules.resolveTelegraphSurfaceY(NAN, nil), 0)
		assert.equal(EnvironmentRules.resolveTelegraphSurfaceY(math.huge, 1), 1)
		assert.equal(EnvironmentRules.resolveTelegraphSurfaceY(-math.huge, nil), 0)
		assert.equal(EnvironmentRules.resolveTelegraphSurfaceY(-500, -498), -498)
		assert.equal(EnvironmentRules.resolveTelegraphSurfaceY(-500, -500), -500)
		assert.equal(EnvironmentRules.resolveTelegraphSurfaceY(-500, -502), -502)
		assert.equal(EnvironmentRules.resolveTelegraphSurfaceY(-500, -494), -494)
		assert.equal(EnvironmentRules.resolveTelegraphSurfaceY(-500, -503), -500)
		assert.equal(EnvironmentRules.resolveTelegraphSurfaceY(-500, -490), -500)
		assert.equal(EnvironmentRules.resolveTelegraphSurfaceY(0, 1.8), 1.8)
	end)

	t.test("resolves biome ids from lobby and dungeon floors", function()
		assert.equal(EnvironmentRules.resolveBiomeId(nil), "Lobby")
		assert.equal(EnvironmentRules.resolveBiomeId(0), "Lobby")
		assert.equal(EnvironmentRules.resolveBiomeId(-1), "Lobby")
		assert.equal(EnvironmentRules.resolveBiomeId(NAN), "Lobby")
		assert.equal(EnvironmentRules.resolveBiomeId(1), "ForestCavern")
		assert.equal(EnvironmentRules.resolveBiomeId(3), "ForestCavern")
		assert.equal(EnvironmentRules.resolveBiomeId(4), "MossyMire")
		assert.equal(EnvironmentRules.resolveBiomeId(6), "MossyMire")
		assert.equal(EnvironmentRules.resolveBiomeId(7), "SunlitCanyon")
		assert.equal(EnvironmentRules.resolveBiomeId(9), "SunlitCanyon")
		assert.equal(EnvironmentRules.resolveBiomeId(10), "VolcanicDepths")
		assert.equal(EnvironmentRules.resolveBiomeId(12), "VolcanicDepths")
		assert.equal(EnvironmentRules.resolveBiomeId(13), "FrostAbyss")
		assert.equal(EnvironmentRules.resolveBiomeId(15), "FrostAbyss")
	end)

	t.test("returns defensive atmosphere copies", function()
		local lobby = EnvironmentRules.getAtmospherePreset(nil)
		assert.equal(lobby.biomeId, "Lobby")
		assert.equal(lobby.clockTime, 14.2)
		assert.equal(lobby.brightness, 2.6)
		assert.equal(lobby.ambient.r, 112)
		assert.equal(lobby.ambient.g, 126)
		assert.equal(lobby.ambient.b, 148)
		assert.equal(lobby.outdoorAmbient.r, 138)
		assert.equal(lobby.outdoorAmbient.g, 154)
		assert.equal(lobby.outdoorAmbient.b, 174)
		assert.equal(lobby.color.r, 184)
		assert.equal(lobby.color.g, 218)
		assert.equal(lobby.color.b, 248)
		assert.equal(lobby.decay.r, 112)
		assert.equal(lobby.decay.g, 152)
		assert.equal(lobby.decay.b, 206)
		assert.equal(lobby.density, 0.24)
		assert.equal(lobby.offset, 0.15)
		assert.equal(lobby.glare, 0.35)
		assert.equal(lobby.haze, 1.6)
		assert.equal(lobby.sunRaysIntensity, 0.08)
		assert.equal(lobby.sunRaysSpread, 0.85)

		for floor = 1, 15 do
			local preset = EnvironmentRules.getAtmospherePreset(floor)
			assert.equal(preset.biomeId, EnvironmentRules.resolveBiomeId(floor))
		end

		local forest = EnvironmentRules.getAtmospherePreset(2)
		assert.equal(forest.biomeId, "ForestCavern")
		assert.equal(forest.clockTime, 13.5)
		assert.equal(forest.ambient.r, 92)

		local mire = EnvironmentRules.getAtmospherePreset(5)
		assert.equal(mire.biomeId, "MossyMire")
		assert.equal(mire.density, 0.36)
		assert.equal(mire.haze, 2.1)

		local canyon = EnvironmentRules.getAtmospherePreset(8)
		assert.equal(canyon.biomeId, "SunlitCanyon")
		assert.equal(canyon.clockTime, 16.8)
		assert.equal(canyon.brightness, 2.3)

		for floor = 4, 9 do
			local preset = EnvironmentRules.getAtmospherePreset(floor)
			assert.truthy(EnvironmentRules.applyLightingTier(preset, 3).clockTime <= 16.8)
		end
		local volcanic = EnvironmentRules.getAtmospherePreset(11)
		assert.equal(volcanic.biomeId, "VolcanicDepths")
		for tier = 1, 3 do
			local day = EnvironmentRules.applyLightingTier(volcanic, tier)
			assert.equal(day.clockTime, 12)
			assert.truthy(day.brightness >= 2 and day.ambient.g >= 110 and day.density <= 0.34)
		end

		local deep = EnvironmentRules.getAtmospherePreset(15)
		assert.equal(deep.biomeId, "FrostAbyss")
		assert.equal(deep.clockTime, 20.5)
		assert.equal(deep.brightness, 1.85)

		local mutated = EnvironmentRules.getAtmospherePreset(nil)
		mutated.clockTime = 0
		mutated.ambient.r = 1
		mutated.outdoorAmbient.g = 2
		mutated.color.b = 3
		mutated.decay.r = 4
		local again = EnvironmentRules.getAtmospherePreset(nil)
		assert.equal(again.clockTime, 14.2)
		assert.equal(again.ambient.r, 112)
		assert.equal(again.outdoorAmbient.g, 154)
		assert.equal(again.color.b, 248)
		assert.equal(again.decay.r, 112)
		assert.truthy(mutated ~= again)
		assert.truthy(mutated.ambient ~= again.ambient)
		assert.truthy(mutated.outdoorAmbient ~= again.outdoorAmbient)
		assert.truthy(mutated.color ~= again.color)
		assert.truthy(mutated.decay ~= again.decay)
	end)

	local function colorGap(a: any, b: any): number
		return math.sqrt((a.r - b.r) ^ 2 + (a.g - b.g) ^ 2 + (a.b - b.b) ^ 2)
	end

	t.test("floor 8 arena uses a temple palette distinct from floor 7", function()
		local b7 = EnvironmentRules.resolveArenaFloorPalette(7)
		local b8 = EnvironmentRules.resolveArenaFloorPalette(8)
		assert.falsy(b7.isOverride)
		assert.truthy(b8.isOverride)
		assert.truthy(colorGap(b7.floorColor, b8.floorColor) >= 30)
		assert.truthy(b7.material ~= b8.material)
		-- Warmer gold and less red than the canyon floor.
		assert.truthy(b8.floorColor.g - b8.floorColor.b > b7.floorColor.g - b7.floorColor.b)
		assert.truthy(b8.floorColor.r - b8.floorColor.g < b7.floorColor.r - b7.floorColor.g)
		b8.floorColor.r = 0
		assert.truthy(EnvironmentRules.resolveArenaFloorPalette(8).floorColor.r > 0)
	end)

	t.test("floor 8 arena keeps contrast against telegraphs", function()
		local Telegraph = require("../../src/ReplicatedStorage/Shared/Rules/TelegraphVisualRules")
		local floor = EnvironmentRules.resolveArenaFloorPalette(8).floorColor
		for _, code in { "N01", "N08", "N09" } do
			assert.truthy(colorGap(floor, Telegraph.resolveThreatPalette(code).fillRgb) >= 100)
		end
	end)

	t.test("other and invalid floors keep their authored arena floor", function()
		for floor = 1, 15 do
			assert.equal(EnvironmentRules.resolveArenaFloorPalette(floor).isOverride, floor == 8)
		end
		assert.falsy(EnvironmentRules.resolveArenaFloorPalette(nil).isOverride)
		assert.falsy(EnvironmentRules.resolveArenaFloorPalette(NAN).isOverride)
		assert.falsy(EnvironmentRules.resolveArenaFloorPalette(math.huge).isOverride)
	end)
end
