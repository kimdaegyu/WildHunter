--!strict

local ResponsiveUiRules = require("../../src/ReplicatedStorage/Shared/Rules/ResponsiveUiRules")

return function(t: any)
	local assert = t.assert

	local DEVICES = {
		{ name = "iPhone SE Landscape", w = 667, h = 375, expectedClass = "Wide", compact = true },
		{ name = "iPhone 15 Landscape", w = 844, h = 390, expectedClass = "Ultrawide", compact = true },
		{ name = "Android 20:9 Landscape", w = 915, h = 412, expectedClass = "Ultrawide", compact = true },
		{ name = "iPad 4:3 Landscape", w = 1024, h = 768, expectedClass = "Standard", compact = false },
		{ name = "PC Windowed 960x540", w = 960, h = 540, expectedClass = "Wide", compact = false },
		{ name = "PC Narrow Window 800x600", w = 800, h = 600, expectedClass = "Standard", compact = false },
		{ name = "PC Square Window 700x700", w = 700, h = 700, expectedClass = "Portrait", compact = false },
		{ name = "PC 1080p", w = 1920, h = 1080, expectedClass = "Wide", compact = false },
		{ name = "PC 1440p", w = 2560, h = 1440, expectedClass = "Wide", compact = false },
		{ name = "PC 4K", w = 3840, h = 2160, expectedClass = "Wide", compact = false },
	}

	t.test("maintains identical 1920x1080 minimum virtual bounds across Mobile, Tablet, Windowed, and 4K PC", function()
		for _, device in DEVICES do
			local m = ResponsiveUiRules.computeCanvas(device.w, device.h)
			assert.equal(m.aspectClass, device.expectedClass, device.name)
			assert.equal(m.isCompact, device.compact, device.name)
			-- Virtual canvas is mathematically guaranteed >= 1920x1080 so edge-anchored UIs never collide.
			assert.truthy(m.virtualWidth >= 1920 - 1e-4, device.name .. " virtualWidth")
			assert.truthy(m.virtualHeight >= 1080 - 1e-4, device.name .. " virtualHeight")
			-- Rendered pixel size after UIScale matches safe viewport exactly.
			assert.near(m.virtualWidth * m.scale, device.w, 1e-3, device.name .. " rendered W")
			assert.near(m.virtualHeight * m.scale, device.h, 1e-3, device.name .. " rendered H")
		end
	end)

	t.test("keeps exact proportional height across 1080p, 1440p, 4K, and mobile landscape", function()
		local fhd = ResponsiveUiRules.computeCanvas(1920, 1080)
		local qhd = ResponsiveUiRules.computeCanvas(2560, 1440)
		local uhd = ResponsiveUiRules.computeCanvas(3840, 2160)
		local iphone = ResponsiveUiRules.computeCanvas(844, 390)

		assert.near(fhd.scale, 1.0, 1e-4)
		assert.near(qhd.scale, 2560 / 1920, 1e-4)
		assert.near(uhd.scale, 2.0, 1e-4)
		assert.near(iphone.scale, 390 / 1080, 1e-4)

		-- A 52-design-px offline banner occupies the exact same percentage of screen height on all four.
		local barDesignH = ResponsiveUiRules.LOBBY_HUD.offlineBannerHeight
		assert.near((barDesignH * fhd.scale) / fhd.safeHeight, barDesignH / 1080, 1e-4)
		assert.near((barDesignH * qhd.scale) / qhd.safeHeight, barDesignH / 1080, 1e-4)
		assert.near((barDesignH * uhd.scale) / uhd.safeHeight, barDesignH / 1080, 1e-4)
		assert.near((barDesignH * iphone.scale) / iphone.safeHeight, barDesignH / 1080, 1e-4)
	end)

	t.test("keeps all 1F Lobby HUD panels inside bounds with zero overlap across every device", function()
		for _, device in DEVICES do
			local m = ResponsiveUiRules.computeCanvas(device.w, device.h)
			local layout = ResponsiveUiRules.computeLobbyHudLayout(m)
			local rects = {
				{ name = "topStatus", rect = layout.topStatus },
				{ name = "offlineBanner", rect = layout.offlineBanner },
				{ name = "dummyAutoBanner", rect = layout.dummyAutoBanner },
				{ name = "bottomLeftGold", rect = layout.bottomLeftGold },
				{ name = "rightActionRail", rect = layout.rightActionRail },
				{ name = "mobileJumpZone", rect = layout.mobileJumpZone },
			}

			for _, entry in rects do
				assert.truthy(
					ResponsiveUiRules.rectInsideCanvas(entry.rect, m.virtualWidth, m.virtualHeight),
					device.name .. " inside: " .. entry.name
				)
			end

			for i = 1, #rects do
				for j = i + 1, #rects do
					assert.falsy(
						ResponsiveUiRules.rectsOverlap(rects[i].rect, rects[j].rect),
						device.name .. " overlap: " .. rects[i].name .. " vs " .. rects[j].name
					)
				end
			end
		end
	end)

	t.test("keeps the carry bar in its shared dummy slot and clear of persistent HUD on every device", function()
		for _, device in DEVICES do
			local m = ResponsiveUiRules.computeCanvas(device.w, device.h)
			local lobby = ResponsiveUiRules.computeLobbyHudLayout(m)
			local combat = ResponsiveUiRules.computeCombatHudLayout(m)
			local dungeon = ResponsiveUiRules.computeDungeonHudLayout(m)
			local equipment = ResponsiveUiRules.computeEquipmentHudLayout(m)
			local pen = ResponsiveUiRules.computePenRosterHudLayout(m)
			local settings = ResponsiveUiRules.computeSettingsHudLayout(m)
			local carry = lobby.carryBar
			assert.near(carry.x + carry.w / 2, m.virtualWidth / 2, 1e-4, device.name)
			assert.equal(carry.y, 76, device.name)
			assert.equal(carry.y, lobby.dummyAutoBanner.y, device.name)
			assert.equal(carry.w, 720, device.name)
			assert.equal(carry.h, 62, device.name)
			assert.truthy(ResponsiveUiRules.rectInsideCanvas(carry, m.virtualWidth, m.virtualHeight), device.name)
			local reserved = {
				topStatus = lobby.topStatus,
				offlineBanner = lobby.offlineBanner,
				bottomLeftGold = lobby.bottomLeftGold,
				rightActionRail = lobby.rightActionRail,
				mobileJumpZone = lobby.mobileJumpZone,
				bottomHotbar = combat.bottomHotbar,
				touchPad = combat.touchPad,
				topLeftAction = dungeon.topLeftAction,
				leftMenuRail = equipment.leftMenuRail,
				penOpenButton = pen.openButton,
				settingsOpenButton = settings.openButton,
			}
			for name, rect in reserved do
				assert.falsy(ResponsiveUiRules.rectsOverlap(carry, rect), device.name .. " overlap: " .. name)
			end
		end
	end)

	t.test("keeps the combat HUD inside the canvas and clear of lobby status, gold, and the action rail", function()
		local function rectInside(inner: ResponsiveUiRules.Rect, outer: ResponsiveUiRules.Rect): boolean
			local eps = 1e-4
			return inner.x >= outer.x - eps
				and inner.y >= outer.y - eps
				and inner.x + inner.w <= outer.x + outer.w + eps
				and inner.y + inner.h <= outer.y + outer.h + eps
		end

		assert.equal(ResponsiveUiRules.COMBAT_HUD.bottomMargin, 14)
		assert.equal(ResponsiveUiRules.COMBAT_HUD.hotbarWidth, 664)
		assert.equal(ResponsiveUiRules.COMBAT_HUD.hotbarHeight, 144)
		assert.equal(ResponsiveUiRules.COMBAT_HUD.pcBarWidth, 664)
		assert.equal(ResponsiveUiRules.COMBAT_HUD.pcBarHeight, 144)
		assert.equal(ResponsiveUiRules.COMBAT_HUD.touchBarWidth, 540)
		assert.equal(ResponsiveUiRules.COMBAT_HUD.touchBarHeight, 132)
		assert.equal(ResponsiveUiRules.EQUIPMENT_HUD.leftRailWidth, 204)
		assert.equal(ResponsiveUiRules.EQUIPMENT_HUD.leftRailHeight, 208)
		assert.equal(ResponsiveUiRules.EQUIPMENT_HUD.leftRailAnchorY, 0.40)
		assert.truthy(ResponsiveUiRules.COMBAT_HUD.pcBarWidth <= 664)
		assert.truthy(ResponsiveUiRules.COMBAT_HUD.pcBarHeight <= 146)
		assert.truthy(ResponsiveUiRules.COMBAT_HUD.touchBarWidth <= 540)
		assert.truthy(ResponsiveUiRules.COMBAT_HUD.touchBarHeight <= 138)

		for _, device in DEVICES do
			local m = ResponsiveUiRules.computeCanvas(device.w, device.h)
			local lobby = ResponsiveUiRules.computeLobbyHudLayout(m)
			local combat = ResponsiveUiRules.computeCombatHudLayout(m)
			local combatRects = {
				{ name = "bottomHotbar", rect = combat.bottomHotbar },
				{ name = "touchPad", rect = combat.touchPad },
			}
			local lobbyRects = {
				{ name = "TopStatusStrip", rect = lobby.topStatus },
				{ name = "BottomLeftGold", rect = lobby.bottomLeftGold },
				{ name = "RightActionRail", rect = lobby.rightActionRail },
			}

			for _, entry in combatRects do
				assert.truthy(
					ResponsiveUiRules.rectInsideCanvas(entry.rect, m.virtualWidth, m.virtualHeight),
					device.name .. " inside: " .. entry.name
				)
			end
			for _, combatEntry in combatRects do
				for _, lobbyEntry in lobbyRects do
					assert.falsy(
						ResponsiveUiRules.rectsOverlap(combatEntry.rect, lobbyEntry.rect),
						device.name .. " overlap: " .. combatEntry.name .. " vs " .. lobbyEntry.name
					)
				end
			end

			assert.truthy(rectInside(combat.touchPad, lobby.mobileJumpZone), device.name .. " touch pad in jump zone")
			assert.truthy(combat.touchPad.y / m.virtualHeight >= 0.66 - 1e-4, device.name .. " touch pad Y")
			assert.falsy(
				ResponsiveUiRules.rectsOverlap(combat.bottomHotbar, combat.touchPad),
				device.name .. " hotbar vs touch pad"
			)
		end
	end)

	t.test("keeps the dungeon HUD inside the canvas and clear of lobby and combat clusters", function()
		assert.truthy(ResponsiveUiRules.DUNGEON_HUD.floorModalWidth <= 1280)
		assert.truthy(ResponsiveUiRules.DUNGEON_HUD.floorModalHeight <= 860)

		for _, device in DEVICES do
			local m = ResponsiveUiRules.computeCanvas(device.w, device.h)
			local lobby = ResponsiveUiRules.computeLobbyHudLayout(m)
			local combat = ResponsiveUiRules.computeCombatHudLayout(m)
			local dungeon = ResponsiveUiRules.computeDungeonHudLayout(m)
			local dungeonRects = {
				{ name = "topLeftAction", rect = dungeon.topLeftAction },
				{ name = "bossHud", rect = dungeon.bossHud },
				{ name = "bossMeta", rect = dungeon.bossMeta },
				{ name = "bossCallout", rect = dungeon.bossCallout },
				{ name = "floorModal", rect = dungeon.floorModal },
			}
			local reserved = {
				{ name = "topStatus", rect = lobby.topStatus },
				{ name = "bottomLeftGold", rect = lobby.bottomLeftGold },
				{ name = "rightActionRail", rect = lobby.rightActionRail },
				{ name = "mobileJumpZone", rect = lobby.mobileJumpZone },
				{ name = "bottomHotbar", rect = combat.bottomHotbar },
				{ name = "touchPad", rect = combat.touchPad },
			}

			for _, entry in dungeonRects do
				assert.truthy(
					ResponsiveUiRules.rectInsideCanvas(entry.rect, m.virtualWidth, m.virtualHeight),
					device.name .. " inside: " .. entry.name
				)
			end
			assert.truthy(dungeon.floorModal.w <= 1280, device.name .. " floor modal width")
			assert.truthy(dungeon.floorModal.h <= 860, device.name .. " floor modal height")

			for _, hudName in { "topLeftAction", "bossHud", "bossMeta", "bossCallout" } do
				local hudRect = if hudName == "topLeftAction"
					then dungeon.topLeftAction
					elseif hudName == "bossMeta" then dungeon.bossMeta
					elseif hudName == "bossCallout" then dungeon.bossCallout
					else dungeon.bossHud
				for _, reservedEntry in reserved do
					assert.falsy(
						ResponsiveUiRules.rectsOverlap(hudRect, reservedEntry.rect),
						device.name .. " overlap: " .. hudName .. " vs " .. reservedEntry.name
					)
				end
			end
			assert.falsy(
				ResponsiveUiRules.rectsOverlap(dungeon.bossHud, dungeon.bossMeta),
				device.name .. " overlap: bossHud vs bossMeta"
			)
			assert.near(
				dungeon.bossMeta.x + dungeon.bossMeta.w,
				m.virtualWidth - ResponsiveUiRules.DUNGEON_HUD.bossMetaMarginX,
				1e-4,
				device.name .. " bossMeta anchored top-right"
			)
		end
	end)

	t.test("keeps the equipment HUD inside the canvas, above the thumbstick, and clear of other clusters", function()
		assert.truthy(ResponsiveUiRules.EQUIPMENT_HUD.modalWidth <= 1280)
		assert.truthy(ResponsiveUiRules.EQUIPMENT_HUD.modalHeight <= 860)

		for _, device in DEVICES do
			local m = ResponsiveUiRules.computeCanvas(device.w, device.h)
			local lobby = ResponsiveUiRules.computeLobbyHudLayout(m)
			local combat = ResponsiveUiRules.computeCombatHudLayout(m)
			local dungeon = ResponsiveUiRules.computeDungeonHudLayout(m)
			local equipment = ResponsiveUiRules.computeEquipmentHudLayout(m)
			local reserved = {
				{ name = "topStatus", rect = lobby.topStatus },
				{ name = "bottomLeftGold", rect = lobby.bottomLeftGold },
				{ name = "rightActionRail", rect = lobby.rightActionRail },
				{ name = "mobileJumpZone", rect = lobby.mobileJumpZone },
				{ name = "bottomHotbar", rect = combat.bottomHotbar },
				{ name = "touchPad", rect = combat.touchPad },
				{ name = "topLeftAction", rect = dungeon.topLeftAction },
				{ name = "bossHud", rect = dungeon.bossHud },
				{ name = "bossCallout", rect = dungeon.bossCallout },
			}

			assert.truthy(
				ResponsiveUiRules.rectInsideCanvas(equipment.leftMenuRail, m.virtualWidth, m.virtualHeight),
				device.name .. " inside: leftMenuRail"
			)
			assert.truthy(
				ResponsiveUiRules.rectInsideCanvas(equipment.equipmentModal, m.virtualWidth, m.virtualHeight),
				device.name .. " inside: equipmentModal"
			)
			assert.truthy(equipment.equipmentModal.w <= 1280, device.name .. " equipment modal width")
			assert.truthy(equipment.equipmentModal.h <= 860, device.name .. " equipment modal height")
			assert.truthy(
				(equipment.leftMenuRail.y + equipment.leftMenuRail.h) / m.virtualHeight < 0.66,
				device.name .. " thumbstick clearance"
			)

			for _, reservedEntry in reserved do
				assert.falsy(
					ResponsiveUiRules.rectsOverlap(equipment.leftMenuRail, reservedEntry.rect),
					device.name .. " overlap: leftMenuRail vs " .. reservedEntry.name
				)
			end
		end
	end)

	t.test("places the pen roster button at mid-right and centers the roster modal", function()
		assert.equal(ResponsiveUiRules.PEN_ROSTER_HUD.edgeMargin, 24)
		assert.equal(ResponsiveUiRules.PEN_ROSTER_HUD.anchorScaleY, 0.4)
		assert.equal(ResponsiveUiRules.PEN_ROSTER_HUD.buttonSize, 88)
		assert.equal(ResponsiveUiRules.PEN_ROSTER_HUD.topLeftMarginX, 24)
		assert.equal(ResponsiveUiRules.PEN_ROSTER_HUD.topLeftMarginY, 82)
		assert.equal(ResponsiveUiRules.PEN_ROSTER_HUD.topLeftWidth, 220)
		assert.equal(ResponsiveUiRules.PEN_ROSTER_HUD.topLeftHeight, 56)
		assert.equal(ResponsiveUiRules.PEN_ROSTER_HUD.modalWidth, 1240)
		assert.equal(ResponsiveUiRules.PEN_ROSTER_HUD.modalHeight, 820)
		assert.truthy(ResponsiveUiRules.PEN_ROSTER_HUD.modalWidth <= 1280)
		assert.truthy(ResponsiveUiRules.PEN_ROSTER_HUD.modalHeight <= 860)

		local m = ResponsiveUiRules.computeCanvas(1920, 1080)
		local dungeon = ResponsiveUiRules.computeDungeonHudLayout(m)
		local pen = ResponsiveUiRules.computePenRosterHudLayout(m)
		assert.near(pen.openButton.x, 1920 - 24 - 88, 1e-4)
		assert.near(pen.openButton.y, 1080 * 0.4 - 44, 1e-4)
		assert.near(pen.openButton.w, 88, 1e-4)
		assert.near(pen.openButton.h, 88, 1e-4)
		assert.truthy(pen.openButton.y + pen.openButton.h < 1080 * 0.66)
		assert.falsy(ResponsiveUiRules.rectsOverlap(pen.openButton, dungeon.topLeftAction))
		assert.near(pen.rosterModal.w, 1240, 1e-4)
		assert.near(pen.rosterModal.h, 820, 1e-4)
		assert.near(pen.rosterModal.x, (1920 - 1240) / 2, 1e-4)
		assert.near(pen.rosterModal.y, (1080 - 820) / 2, 1e-4)
	end)

	t.test("keeps the pen roster HUD inside the canvas, above the thumbstick, and clear of other clusters", function()
		for _, device in DEVICES do
			local m = ResponsiveUiRules.computeCanvas(device.w, device.h)
			local lobby = ResponsiveUiRules.computeLobbyHudLayout(m)
			local combat = ResponsiveUiRules.computeCombatHudLayout(m)
			local dungeon = ResponsiveUiRules.computeDungeonHudLayout(m)
			local equipment = ResponsiveUiRules.computeEquipmentHudLayout(m)
			local pen = ResponsiveUiRules.computePenRosterHudLayout(m)
			local buttonReserved = {
				{ name = "topStatus", rect = lobby.topStatus },
				{ name = "bottomLeftGold", rect = lobby.bottomLeftGold },
				{ name = "mobileJumpZone", rect = lobby.mobileJumpZone },
				{ name = "bottomHotbar", rect = combat.bottomHotbar },
				{ name = "touchPad", rect = combat.touchPad },
				{ name = "topLeftAction", rect = dungeon.topLeftAction },
				{ name = "bossHud", rect = dungeon.bossHud },
				{ name = "bossCallout", rect = dungeon.bossCallout },
				{ name = "floorModal", rect = dungeon.floorModal },
				{ name = "leftMenuRail", rect = equipment.leftMenuRail },
				{ name = "equipmentModal", rect = equipment.equipmentModal },
			}
			-- Centered roster modal overlays the reserved Bottom-Right jump/combat zone.
			local modalReserved = {
				{ name = "topStatus", rect = lobby.topStatus },
				{ name = "bottomLeftGold", rect = lobby.bottomLeftGold },
				{ name = "rightActionRail", rect = lobby.rightActionRail },
				{ name = "topLeftAction", rect = dungeon.topLeftAction },
				{ name = "leftMenuRail", rect = equipment.leftMenuRail },
				{ name = "openButton", rect = pen.openButton },
			}

			assert.truthy(
				ResponsiveUiRules.rectInsideCanvas(pen.openButton, m.virtualWidth, m.virtualHeight),
				device.name .. " inside: openButton"
			)
			assert.truthy(
				ResponsiveUiRules.rectInsideCanvas(pen.rosterModal, m.virtualWidth, m.virtualHeight),
				device.name .. " inside: rosterModal"
			)
			assert.truthy(pen.rosterModal.w <= 1280, device.name .. " roster modal width")
			assert.truthy(pen.rosterModal.h <= 860, device.name .. " roster modal height")
			assert.truthy(
				(pen.openButton.y + pen.openButton.h) / m.virtualHeight <= 0.68,
				device.name .. " thumbstick clearance"
			)
			assert.truthy(
				pen.openButton.y >= dungeon.topLeftAction.y + dungeon.topLeftAction.h,
				device.name .. " below dungeon button"
			)

			for _, reservedEntry in buttonReserved do
				assert.falsy(
					ResponsiveUiRules.rectsOverlap(pen.openButton, reservedEntry.rect),
					device.name .. " overlap: openButton vs " .. reservedEntry.name
				)
			end
			for _, reservedEntry in modalReserved do
				assert.falsy(
					ResponsiveUiRules.rectsOverlap(pen.rosterModal, reservedEntry.rect),
					device.name .. " overlap: rosterModal vs " .. reservedEntry.name
				)
			end
		end
	end)

	t.test("places the settings gear at the top-left and centers the settings modal", function()
		assert.equal(ResponsiveUiRules.SETTINGS_HUD.topLeftReserveWidth, 220)
		assert.equal(ResponsiveUiRules.SETTINGS_HUD.topLeftMarginY, 10)
		assert.equal(ResponsiveUiRules.SETTINGS_HUD.buttonSize, 56)
		assert.equal(ResponsiveUiRules.SETTINGS_HUD.topRightMarginX, 24)
		assert.equal(ResponsiveUiRules.SETTINGS_HUD.topRightMarginY, 14)
		assert.equal(ResponsiveUiRules.SETTINGS_HUD.topRightWidth, 220)
		assert.equal(ResponsiveUiRules.SETTINGS_HUD.topRightHeight, 56)
		assert.equal(ResponsiveUiRules.SETTINGS_HUD.modalWidth, 760)
		assert.equal(ResponsiveUiRules.SETTINGS_HUD.modalHeight, 680)
		assert.truthy(ResponsiveUiRules.SETTINGS_HUD.modalWidth <= 1280)
		assert.truthy(ResponsiveUiRules.SETTINGS_HUD.modalHeight <= 860)

		local m = ResponsiveUiRules.computeCanvas(1920, 1080)
		local dungeon = ResponsiveUiRules.computeDungeonHudLayout(m)
		local lobby = ResponsiveUiRules.computeLobbyHudLayout(m)
		local settings = ResponsiveUiRules.computeSettingsHudLayout(m)
		assert.near(settings.openButton.x, 220, 1e-4)
		assert.near(settings.openButton.y, 10, 1e-4)
		assert.near(settings.openButton.w, 56, 1e-4)
		assert.near(settings.openButton.h, 56, 1e-4)
		assert.truthy(settings.openButton.y + settings.openButton.h <= dungeon.topLeftAction.y)
		assert.falsy(ResponsiveUiRules.rectsOverlap(settings.openButton, dungeon.topLeftAction))
		assert.truthy(settings.openButton.y + settings.openButton.h <= lobby.rightActionRail.y)
		assert.near(settings.settingsModal.w, 760, 1e-4)
		assert.near(settings.settingsModal.h, 680, 1e-4)
		assert.near(settings.settingsModal.x, (1920 - 760) / 2, 1e-4)
		assert.near(settings.settingsModal.y, (1080 - 680) / 2, 1e-4)
	end)

	t.test("keeps the settings HUD inside the canvas and clear of every other HUD cluster", function()
		for _, device in DEVICES do
			local m = ResponsiveUiRules.computeCanvas(device.w, device.h)
			local lobby = ResponsiveUiRules.computeLobbyHudLayout(m)
			local combat = ResponsiveUiRules.computeCombatHudLayout(m)
			local dungeon = ResponsiveUiRules.computeDungeonHudLayout(m)
			local equipment = ResponsiveUiRules.computeEquipmentHudLayout(m)
			local pen = ResponsiveUiRules.computePenRosterHudLayout(m)
			local settings = ResponsiveUiRules.computeSettingsHudLayout(m)
			local buttonReserved = {
				{ name = "topStatus", rect = lobby.topStatus },
				{ name = "bottomLeftGold", rect = lobby.bottomLeftGold },
				{ name = "rightActionRail", rect = lobby.rightActionRail },
				{ name = "mobileJumpZone", rect = lobby.mobileJumpZone },
				{ name = "bottomHotbar", rect = combat.bottomHotbar },
				{ name = "touchPad", rect = combat.touchPad },
				{ name = "topLeftAction", rect = dungeon.topLeftAction },
				{ name = "bossHud", rect = dungeon.bossHud },
				{ name = "bossCallout", rect = dungeon.bossCallout },
				{ name = "floorModal", rect = dungeon.floorModal },
				{ name = "leftMenuRail", rect = equipment.leftMenuRail },
				{ name = "equipmentModal", rect = equipment.equipmentModal },
				{ name = "penOpenButton", rect = pen.openButton },
				{ name = "rosterModal", rect = pen.rosterModal },
			}
			-- Centered modals and the boss gauge share the safe center band and are not shown together.
			local modalReserved = {
				{ name = "topStatus", rect = lobby.topStatus },
				{ name = "bottomLeftGold", rect = lobby.bottomLeftGold },
				{ name = "rightActionRail", rect = lobby.rightActionRail },
				{ name = "mobileJumpZone", rect = lobby.mobileJumpZone },
				{ name = "bottomHotbar", rect = combat.bottomHotbar },
				{ name = "touchPad", rect = combat.touchPad },
				{ name = "topLeftAction", rect = dungeon.topLeftAction },
				{ name = "leftMenuRail", rect = equipment.leftMenuRail },
				{ name = "penOpenButton", rect = pen.openButton },
				{ name = "openButton", rect = settings.openButton },
			}

			assert.truthy(
				ResponsiveUiRules.rectInsideCanvas(settings.openButton, m.virtualWidth, m.virtualHeight),
				device.name .. " inside: openButton"
			)
			assert.truthy(
				ResponsiveUiRules.rectInsideCanvas(settings.settingsModal, m.virtualWidth, m.virtualHeight),
				device.name .. " inside: settingsModal"
			)
			assert.truthy(settings.settingsModal.w <= 1280, device.name .. " settings modal width")
			assert.truthy(settings.settingsModal.h <= 860, device.name .. " settings modal height")
			assert.truthy(
				(settings.openButton.y + settings.openButton.h) / m.virtualHeight <= 0.68,
				device.name .. " thumbstick clearance"
			)
			assert.truthy(
				settings.openButton.y + settings.openButton.h <= lobby.rightActionRail.y,
				device.name .. " above action rail"
			)

			for _, reservedEntry in buttonReserved do
				assert.falsy(
					ResponsiveUiRules.rectsOverlap(settings.openButton, reservedEntry.rect),
					device.name .. " overlap: openButton vs " .. reservedEntry.name
				)
			end
			for _, reservedEntry in modalReserved do
				assert.falsy(
					ResponsiveUiRules.rectsOverlap(settings.settingsModal, reservedEntry.rect),
					device.name .. " overlap: settingsModal vs " .. reservedEntry.name
				)
			end
		end
	end)

	t.test("keeps the boss callout inside the canvas and clear of every HUD cluster", function()
		assert.equal(ResponsiveUiRules.DUNGEON_HUD.bossHudOffsetY, 14)
		assert.equal(ResponsiveUiRules.DUNGEON_HUD.bossHudHeight, 45)
		assert.equal(ResponsiveUiRules.DUNGEON_HUD.bossCalloutOffsetY, 69)
		assert.equal(ResponsiveUiRules.DUNGEON_HUD.bossCalloutWidth, 460)
		assert.equal(ResponsiveUiRules.DUNGEON_HUD.bossCalloutHeight, 46)

		for _, device in DEVICES do
			local m = ResponsiveUiRules.computeCanvas(device.w, device.h)
			local lobby = ResponsiveUiRules.computeLobbyHudLayout(m)
			local combat = ResponsiveUiRules.computeCombatHudLayout(m)
			local dungeon = ResponsiveUiRules.computeDungeonHudLayout(m)
			local equipment = ResponsiveUiRules.computeEquipmentHudLayout(m)
			local pen = ResponsiveUiRules.computePenRosterHudLayout(m)
			local settings = ResponsiveUiRules.computeSettingsHudLayout(m)
			local clusters = {
				{ name = "topStatus", rect = lobby.topStatus },
				{ name = "bottomLeftGold", rect = lobby.bottomLeftGold },
				{ name = "rightActionRail", rect = lobby.rightActionRail },
				{ name = "mobileJumpZone", rect = lobby.mobileJumpZone },
				{ name = "bottomHotbar", rect = combat.bottomHotbar },
				{ name = "touchPad", rect = combat.touchPad },
				{ name = "topLeftAction", rect = dungeon.topLeftAction },
				{ name = "bossHud", rect = dungeon.bossHud },
				{ name = "leftMenuRail", rect = equipment.leftMenuRail },
				{ name = "penOpenButton", rect = pen.openButton },
				{ name = "settingsOpenButton", rect = settings.openButton },
			}

			assert.truthy(
				ResponsiveUiRules.rectInsideCanvas(dungeon.bossCallout, m.virtualWidth, m.virtualHeight),
				device.name .. " inside: bossCallout"
			)
			assert.near(dungeon.bossCallout.y, dungeon.bossHud.y + dungeon.bossHud.h + 10, 1e-4)
			assert.near(dungeon.bossCallout.w, 460, 1e-4)
			assert.near(dungeon.bossCallout.h, 46, 1e-4)
			for _, entry in clusters do
				assert.falsy(
					ResponsiveUiRules.rectsOverlap(dungeon.bossCallout, entry.rect),
					device.name .. " overlap: bossCallout vs " .. entry.name
				)
			end
		end
	end)

	t.test("keeps the 7-button mobile touch arc inside the jump zone with 12px clearance on every device", function()
		local function strictlyInside(inner: ResponsiveUiRules.Rect, outer: ResponsiveUiRules.Rect): boolean
			return inner.x > outer.x
				and inner.y > outer.y
				and inner.x + inner.w < outer.x + outer.w
				and inner.y + inner.h < outer.y + outer.h
		end

		local function buttonClearance(a: ResponsiveUiRules.Rect, b: ResponsiveUiRules.Rect): number
			if ResponsiveUiRules.rectsOverlap(a, b) then
				return 0
			end
			local dx = 0
			if a.x + a.w < b.x then
				dx = b.x - (a.x + a.w)
			elseif b.x + b.w < a.x then
				dx = a.x - (b.x + b.w)
			end
			local dy = 0
			if a.y + a.h < b.y then
				dy = b.y - (a.y + a.h)
			elseif b.y + b.h < a.y then
				dy = a.y - (b.y + b.h)
			end
			if dx > 0 and dy > 0 then
				return math.sqrt(dx * dx + dy * dy)
			end
			return math.max(dx, dy)
		end

		assert.equal(ResponsiveUiRules.LOBBY_HUD.mobileJumpWidth, 440)
		assert.equal(ResponsiveUiRules.LOBBY_HUD.mobileJumpHeight, 356)
		assert.equal(ResponsiveUiRules.COMBAT_HUD.touchPadWidth, 400)
		assert.equal(ResponsiveUiRules.COMBAT_HUD.touchPadHeight, 330)
		assert.equal(ResponsiveUiRules.COMBAT_HUD.touchPadMarginX, 20)
		assert.equal(ResponsiveUiRules.COMBAT_HUD.touchPadMarginY, 18)

		local originPad = { x = 0, y = 0, w = 400, h = 330 }
		local originButtons = ResponsiveUiRules.computeMobileTouchButtons(originPad)
		assert.equal(originButtons.attack.x, 272)
		assert.equal(originButtons.attack.y, 202)
		assert.equal(originButtons.attack.w, 116)
		assert.equal(originButtons.attack.h, 116)
		assert.equal(originButtons.jump.x, 300)
		assert.equal(originButtons.jump.y, 100)
		assert.equal(originButtons.jump.w, 86)
		assert.equal(originButtons.jump.h, 86)
		assert.equal(originButtons.special.x, 300)
		assert.equal(originButtons.special.y, 6)
		assert.equal(originButtons.special.w, 82)
		assert.equal(originButtons.special.h, 82)
		assert.equal(originButtons.dodge.x, 170)
		assert.equal(originButtons.dodge.y, 230)
		assert.equal(originButtons.dodge.w, 86)
		assert.equal(originButtons.dodge.h, 86)
		assert.equal(originButtons.skill1.x, 184)
		assert.equal(originButtons.skill1.y, 132)
		assert.equal(originButtons.skill1.w, 76)
		assert.equal(originButtons.skill1.h, 76)
		assert.equal(originButtons.skill2.x, 206)
		assert.equal(originButtons.skill2.y, 36)
		assert.equal(originButtons.skill2.w, 76)
		assert.equal(originButtons.skill2.h, 76)
		assert.equal(originButtons.tackle, nil)

		for _, device in DEVICES do
			local m = ResponsiveUiRules.computeCanvas(device.w, device.h)
			local lobby = ResponsiveUiRules.computeLobbyHudLayout(m)
			local combat = ResponsiveUiRules.computeCombatHudLayout(m)
			local dungeon = ResponsiveUiRules.computeDungeonHudLayout(m)
			local equipment = ResponsiveUiRules.computeEquipmentHudLayout(m)
			local pen = ResponsiveUiRules.computePenRosterHudLayout(m)
			local settings = ResponsiveUiRules.computeSettingsHudLayout(m)
			local buttons = ResponsiveUiRules.computeMobileTouchButtons(combat.touchPad)
			local buttonList = {
				{ name = "attack", rect = buttons.attack },
				{ name = "jump", rect = buttons.jump },
				{ name = "dodge", rect = buttons.dodge },
				{ name = "skill1", rect = buttons.skill1 },
				{ name = "skill2", rect = buttons.skill2 },
				{ name = "special", rect = buttons.special },
			}
			local reserved = {
				{ name = "topStatus", rect = lobby.topStatus },
				{ name = "offlineBanner", rect = lobby.offlineBanner },
				{ name = "dummyAutoBanner", rect = lobby.dummyAutoBanner },
				{ name = "carryBar", rect = lobby.carryBar },
				{ name = "bottomLeftGold", rect = lobby.bottomLeftGold },
				{ name = "rightActionRail", rect = lobby.rightActionRail },
				{ name = "bottomHotbar", rect = combat.bottomHotbar },
				{ name = "topLeftAction", rect = dungeon.topLeftAction },
				{ name = "bossHud", rect = dungeon.bossHud },
				{ name = "bossCallout", rect = dungeon.bossCallout },
				{ name = "leftMenuRail", rect = equipment.leftMenuRail },
				{ name = "penOpenButton", rect = pen.openButton },
				{ name = "settingsOpenButton", rect = settings.openButton },
			}

			assert.truthy(
				ResponsiveUiRules.rectInsideCanvas(lobby.mobileJumpZone, m.virtualWidth, m.virtualHeight),
				device.name .. " jump zone inside canvas"
			)
			assert.truthy(
				ResponsiveUiRules.rectInsideCanvas(combat.touchPad, m.virtualWidth, m.virtualHeight),
				device.name .. " touch pad inside canvas"
			)
			assert.truthy(
				strictlyInside(combat.touchPad, lobby.mobileJumpZone),
				device.name .. " touch pad in jump zone"
			)
			assert.truthy(lobby.mobileJumpZone.y / m.virtualHeight >= 0.66 - 1e-4, device.name .. " jump zone Y")
			assert.truthy(combat.touchPad.y / m.virtualHeight >= 0.66 - 1e-4, device.name .. " touch pad Y")

			for _, reservedEntry in reserved do
				assert.falsy(
					ResponsiveUiRules.rectsOverlap(lobby.mobileJumpZone, reservedEntry.rect),
					device.name .. " overlap: mobileJumpZone vs " .. reservedEntry.name
				)
				assert.falsy(
					ResponsiveUiRules.rectsOverlap(combat.touchPad, reservedEntry.rect),
					device.name .. " overlap: touchPad vs " .. reservedEntry.name
				)
			end

			for _, button in buttonList do
				assert.truthy(
					strictlyInside(button.rect, combat.touchPad),
					device.name .. " inside pad: " .. button.name
				)
				assert.truthy(
					strictlyInside(button.rect, lobby.mobileJumpZone),
					device.name .. " inside jump zone: " .. button.name
				)
				assert.truthy(
					ResponsiveUiRules.rectInsideCanvas(button.rect, m.virtualWidth, m.virtualHeight),
					device.name .. " inside canvas: " .. button.name
				)
				for _, reservedEntry in reserved do
					assert.falsy(
						ResponsiveUiRules.rectsOverlap(button.rect, reservedEntry.rect),
						device.name .. " overlap: " .. button.name .. " vs " .. reservedEntry.name
					)
				end
			end

			for i = 1, #buttonList do
				for j = i + 1, #buttonList do
					local clearance = buttonClearance(buttonList[i].rect, buttonList[j].rect)
					assert.truthy(
						clearance >= 12 - 1e-4,
						device.name
							.. " clearance "
							.. buttonList[i].name
							.. " vs "
							.. buttonList[j].name
							.. " = "
							.. tostring(clearance)
					)
				end
			end
		end
	end)

	t.test("keeps Keyboard and Touch Option B HUD rects inside the canvas with zero overlap", function()
		assert.equal(ResponsiveUiRules.DUNGEON_HUD.topLeftMarginX, 24)
		assert.equal(ResponsiveUiRules.DUNGEON_HUD.topLeftMarginY, 78)
		assert.equal(ResponsiveUiRules.DUNGEON_HUD.topLeftWidth, 220)
		assert.equal(ResponsiveUiRules.DUNGEON_HUD.topLeftHeight, 56)
		assert.equal(ResponsiveUiRules.MOBILE_THUMBSTICK.width, 200)
		assert.equal(ResponsiveUiRules.MOBILE_THUMBSTICK.height, 200)
		assert.equal(ResponsiveUiRules.LOBBY_HUD.cageBagGap, 8)

		local function assertSeparated(
			deviceName: string,
			label: string,
			rects: { { name: string, rect: ResponsiveUiRules.Rect } },
			canvasW: number,
			canvasH: number
		)
			for _, entry in rects do
				assert.truthy(
					ResponsiveUiRules.rectInsideCanvas(entry.rect, canvasW, canvasH),
					deviceName .. " " .. label .. " inside: " .. entry.name
				)
			end
			for i = 1, #rects do
				for j = i + 1, #rects do
					local leftName = rects[i].name
					local rightName = rects[j].name
					local statsAndThumbstick = (leftName == "bottomLeftStats" and rightName == "thumbstick")
						or (leftName == "thumbstick" and rightName == "bottomLeftStats")
					if not statsAndThumbstick then
						assert.falsy(
							ResponsiveUiRules.rectsOverlap(rects[i].rect, rects[j].rect),
							deviceName .. " " .. label .. " overlap: " .. leftName .. " vs " .. rightName
						)
					end
				end
			end
		end

		for _, device in DEVICES do
			local m = ResponsiveUiRules.computeCanvas(device.w, device.h)
			local lobby = ResponsiveUiRules.computeLobbyHudLayout(m)
			local dungeon = ResponsiveUiRules.computeDungeonHudLayout(m)
			local equipment = ResponsiveUiRules.computeEquipmentHudLayout(m)
			local pen = ResponsiveUiRules.computePenRosterHudLayout(m)
			local settings = ResponsiveUiRules.computeSettingsHudLayout(m)
			local thumbstick = {
				x = 0,
				y = m.virtualHeight - ResponsiveUiRules.MOBILE_THUMBSTICK.height,
				w = ResponsiveUiRules.MOBILE_THUMBSTICK.width,
				h = ResponsiveUiRules.MOBILE_THUMBSTICK.height,
			}

			assert.near(settings.openButton.x, 220, 1e-4, device.name)
			assert.near(settings.openButton.y, 10, 1e-4, device.name)
			assert.near(settings.openButton.w, 56, 1e-4, device.name)
			assert.near(settings.openButton.h, 56, 1e-4, device.name)
			assert.near(dungeon.topLeftAction.y, 78, 1e-4, device.name)
			assert.near(pen.openButton.x, m.virtualWidth - 24 - 88, 1e-4, device.name)
			assert.near(pen.openButton.y, m.virtualHeight * 0.4 - 44, 1e-4, device.name)
			assert.truthy(pen.openButton.y + pen.openButton.h < m.virtualHeight * 0.66, device.name .. " beasts")
			assert.near(lobby.rightActionRail.x, pen.openButton.x, 1e-4, device.name .. " unified rail")
			assert.near(lobby.rightActionRail.y, pen.openButton.y, 1e-4, device.name .. " unified rail")
			assert.near(lobby.rightActionRail.w, pen.openButton.w, 1e-4, device.name .. " unified rail")
			assert.near(lobby.rightActionRail.h, pen.openButton.h, 1e-4, device.name .. " unified rail")
			assert.truthy(
				lobby.rightActionRail.y + lobby.rightActionRail.h < m.virtualHeight * 0.66,
				device.name .. " unified beasts"
			)
			assert.near(lobby.offlineBanner.y, 14, 1e-4, device.name)
			assert.near(lobby.carryBar.y, 76, 1e-4, device.name)
			assert.near(lobby.dummyAutoBanner.y, 76, 1e-4, device.name)
			assert.equal(lobby.topStatus.w, 0, device.name)
			assert.equal(lobby.topStatus.h, 0, device.name)

			for _, modeName in { "Keyboard", "Touch" } do
				local touch = modeName == "Touch"
				local combat = if touch
					then ResponsiveUiRules.computeCombatHudLayout(m, "Touch")
					else ResponsiveUiRules.computeCombatHudLayout(m, "Keyboard")
				local stats = ResponsiveUiRules.computeBottomLeftStatsRect(m, touch)
				local expectedW = if touch
					then ResponsiveUiRules.COMBAT_HUD.touchBarWidth
					else ResponsiveUiRules.COMBAT_HUD.pcBarWidth
				local expectedH = if touch
					then ResponsiveUiRules.COMBAT_HUD.touchBarHeight
					else ResponsiveUiRules.COMBAT_HUD.pcBarHeight
				assert.near(combat.bottomHotbar.w, expectedW, 1e-4, device.name .. " " .. modeName)
				assert.near(combat.bottomHotbar.h, expectedH, 1e-4, device.name .. " " .. modeName)
				assert.near(
					combat.bottomHotbar.y + combat.bottomHotbar.h,
					m.virtualHeight - ResponsiveUiRules.COMBAT_HUD.bottomMargin,
					1e-4,
					device.name .. " " .. modeName
				)
				assert.near(stats.x, ResponsiveUiRules.LOBBY_HUD.edgeMargin, 1e-4, device.name .. " " .. modeName)
				assert.falsy(
					ResponsiveUiRules.rectsOverlap(stats, equipment.leftMenuRail),
					device.name .. " " .. modeName .. " stats vs left rail"
				)
				if touch then
					local orbSize = 124
					local bar = combat.bottomHotbar
					local hpOrb = {
						x = bar.x,
						y = bar.y + (bar.h - orbSize) * 0.5,
						w = orbSize,
						h = orbSize,
					}
					assert.truthy(
						ResponsiveUiRules.rectInsideCanvas(hpOrb, m.virtualWidth, m.virtualHeight),
						device.name .. " hp orb inside"
					)
					assert.falsy(
						ResponsiveUiRules.rectsOverlap(stats, hpOrb),
						device.name .. " stats vs compact hp orb"
					)
				end
				assert.near(stats.w, ResponsiveUiRules.LOBBY_HUD.goldCardWidth, 1e-4, device.name)
				assert.near(stats.h, ResponsiveUiRules.LOBBY_HUD.goldCardHeight, 1e-4, device.name)

				local persistent = {
					{ name = "bottomHotbar", rect = combat.bottomHotbar },
					{ name = "settings", rect = settings.openButton },
					{ name = "beasts", rect = pen.openButton },
					{ name = "bottomLeftStats", rect = stats },
					{ name = "dungeonTopLeft", rect = dungeon.topLeftAction },
					{ name = "leftMenuRail", rect = equipment.leftMenuRail },
					{ name = "mobileJumpZone", rect = lobby.mobileJumpZone },
				}
				if touch then
					table.insert(persistent, { name = "thumbstick", rect = thumbstick })
				end
				assertSeparated(device.name, modeName, persistent, m.virtualWidth, m.virtualHeight)

				if touch then
					local buttons = ResponsiveUiRules.computeMobileTouchButtons(combat.touchPad)
					local siblings = {
						{ name = "touchPad", rect = combat.touchPad },
						{ name = "bottomHotbar", rect = combat.bottomHotbar },
						{ name = "settings", rect = settings.openButton },
						{ name = "beasts", rect = pen.openButton },
						{ name = "bottomLeftStats", rect = stats },
						{ name = "thumbstick", rect = thumbstick },
						{ name = "dungeonTopLeft", rect = dungeon.topLeftAction },
						{ name = "leftMenuRail", rect = equipment.leftMenuRail },
					}
					assertSeparated(device.name, "TouchPad", siblings, m.virtualWidth, m.virtualHeight)
					local buttonList = {
						{ name = "attack", rect = buttons.attack },
						{ name = "jump", rect = buttons.jump },
						{ name = "dodge", rect = buttons.dodge },
						{ name = "skill1", rect = buttons.skill1 },
						{ name = "skill2", rect = buttons.skill2 },
						{ name = "special", rect = buttons.special },
					}
					for _, button in buttonList do
						assert.truthy(
							ResponsiveUiRules.rectInsideCanvas(button.rect, m.virtualWidth, m.virtualHeight),
							device.name .. " inside: " .. button.name
						)
						for _, zone in siblings do
							if zone.name ~= "touchPad" then
								assert.falsy(
									ResponsiveUiRules.rectsOverlap(button.rect, zone.rect),
									device.name .. " overlap: " .. button.name .. " vs " .. zone.name
								)
							end
						end
					end
				end
			end
		end
	end)

	t.test("handles invalid or zero viewport dimensions safely", function()
		local zero = ResponsiveUiRules.computeCanvas(0, 0)
		assert.equal(zero.scale, 1)
		assert.equal(zero.virtualWidth, 1920)
		assert.equal(zero.virtualHeight, 1080)

		local nanVal = 0 / 0
		local bad = ResponsiveUiRules.computeCanvas(nanVal, -100)
		assert.equal(bad.scale, 1)
		assert.equal(bad.virtualWidth, 1920)
		assert.equal(bad.virtualHeight, 1080)
	end)

	t.test("locks full-safe equipment columns and expands the bag across phone, tablet, and desktop", function()
		local function fits(layout)
			local gaps = 14 * 2 + 14 * 2
			assert.truthy(
				layout.leftColWidth + layout.centerColWidth + layout.rightColWidth + gaps <= layout.modalWidth + 1e-4
			)
			assert.equal(layout.headerHeight, 84)
			assert.equal(layout.scrollBarThickness, 0)
			assert.truthy(layout.modalTop >= 84)
			assert.truthy(layout.bagColumns >= 3 and layout.bagColumns <= 6)
			assert.truthy(layout.bagTileSize >= 100)
			assert.truthy(layout.leftColWidth >= 540 and layout.leftColWidth <= 640)
			assert.truthy(layout.centerColWidth >= 460 and layout.centerColWidth <= 530)
			assert.truthy(layout.rightColWidth >= 380)
			local used = layout.bagColumns * layout.bagTileSize + (layout.bagColumns - 1) * 12
			assert.truthy(used <= layout.rightColWidth - 24 + 1e-4)
		end

		local desktop = ResponsiveUiRules.computeFullSafeModalLayout(1920, 1080, false)
		fits(desktop)
		assert.equal(desktop.modalTop, 84)
		assert.equal(desktop.modalWidth, 1888)
		assert.equal(desktop.modalHeight, 980)
		assert.equal(desktop.modalTop + desktop.modalHeight, 1080 - 16)
		assert.equal(desktop.leftColWidth, 588)
		assert.equal(desktop.centerColWidth, 490)
		assert.equal(desktop.rightColWidth, 754)
		assert.equal(desktop.bagColumns, 5)
		assert.equal(desktop.bagTileSize, 136)
		assert.equal(desktop.stagedRowHeight, 74)
		assert.equal(desktop.stagedTitleSize, 24)
		assert.equal(desktop.stagedDescSize, 20)

		local touchDesktop = ResponsiveUiRules.computeFullSafeModalLayout(1920, 1080, true)
		fits(touchDesktop)
		assert.equal(touchDesktop.modalTop, 84)
		assert.equal(touchDesktop.modalTop + touchDesktop.modalHeight, 1080 - 20)
		assert.equal(touchDesktop.bagColumns, 4)
		assert.equal(touchDesktop.stagedRowHeight, 104)
		assert.equal(touchDesktop.stagedTitleSize, 28)
		assert.equal(touchDesktop.stagedDescSize, 24)
		assert.truthy(touchDesktop.stagedTitleSize >= 24)
		assert.truthy(touchDesktop.stagedDescSize >= 24)

		local wideMobile = ResponsiveUiRules.computeFullSafeModalLayout(2337, 1080, true)
		local widerMobile = ResponsiveUiRules.computeFullSafeModalLayout(2450, 1080, true)
		fits(wideMobile)
		fits(widerMobile)
		assert.truthy(wideMobile.bagColumns >= 5)
		assert.truthy(widerMobile.bagColumns >= 5)
		assert.equal(wideMobile.leftColWidth, touchDesktop.leftColWidth)
		assert.equal(wideMobile.centerColWidth, touchDesktop.centerColWidth)
		assert.truthy(wideMobile.rightColWidth > desktop.rightColWidth)
		assert.truthy(widerMobile.rightColWidth > wideMobile.rightColWidth)

		local tablet = ResponsiveUiRules.computeFullSafeModalLayout(1920, 1440, false)
		local tabletTouch = ResponsiveUiRules.computeFullSafeModalLayout(1920, 1440, true)
		fits(tablet)
		fits(tabletTouch)
		assert.truthy(tablet.bagColumns == 3 or tablet.bagColumns == 4)
		assert.truthy(tabletTouch.bagColumns == 3 or tabletTouch.bagColumns == 4)
		assert.equal(tablet.leftColWidth, 640)
		assert.equal(tablet.centerColWidth, 530)
		assert.equal(tablet.modalTop, 84)
		assert.equal(tablet.modalTop + tablet.modalHeight, 1440 - 16)
		assert.equal(tabletTouch.modalTop + tabletTouch.modalHeight, 1440 - 20)

		local devices = {
			{ name = "Phone 844", w = 844, h = 390, touch = true, wide = true },
			{ name = "Phone 874", w = 874, h = 402, touch = true, wide = true },
			{ name = "Tablet", w = 1024, h = 768, touch = true, wide = false },
			{ name = "Windowed", w = 960, h = 540, touch = false, wide = false },
			{ name = "1080p", w = 1920, h = 1080, touch = false, wide = false },
			{ name = "1440p", w = 2560, h = 1440, touch = false, wide = false },
			{ name = "4K", w = 3840, h = 2160, touch = false, wide = false },
		}
		for _, device in devices do
			local canvas = ResponsiveUiRules.computeCanvas(device.w, device.h)
			local layout =
				ResponsiveUiRules.computeFullSafeModalLayout(canvas.virtualWidth, canvas.virtualHeight, device.touch)
			fits(layout)
			local bottomMargin = if device.touch then 20 else 16
			assert.truthy(layout.modalTop >= 84, device.name)
			assert.truthy(
				layout.modalTop + layout.modalHeight <= canvas.virtualHeight - bottomMargin + 1e-6,
				device.name
			)
			if device.wide then
				assert.truthy(layout.bagColumns >= 5, device.name)
				assert.truthy(layout.stagedTitleSize >= 24, device.name)
				assert.truthy(layout.stagedDescSize >= 24, device.name)
				assert.equal(layout.stagedRowHeight, 104)
			end
			if device.name == "Tablet" then
				assert.truthy(layout.bagColumns == 3 or layout.bagColumns == 4, device.name)
			end
			if device.name == "1080p" or device.name == "Windowed" or device.name == "1440p" or device.name == "4K" then
				assert.equal(layout.bagColumns, 5)
				assert.deepEqual(layout, desktop)
			end
		end

		local rawDevices = {
			{ name = "Phone 844", w = 844, h = 390, touch = true },
			{ name = "Phone 874", w = 874, h = 402, touch = true },
			{ name = "Tablet", w = 1024, h = 768, touch = true },
			{ name = "Windowed", w = 960, h = 540, touch = false },
			{ name = "1080p", w = 1920, h = 1080, touch = false },
			{ name = "4K", w = 3840, h = 2160, touch = false },
		}
		for _, device in rawDevices do
			local layout = ResponsiveUiRules.computeFullSafeModalLayout(device.w, device.h, device.touch)
			local bottomMargin = if device.touch then 20 else 16
			assert.truthy(layout.modalTop >= 84, device.name)
			assert.truthy(layout.modalTop + layout.modalHeight <= device.h - bottomMargin + 1e-6, device.name)
		end

		local raised = ResponsiveUiRules.computeFullSafeModalLayout(1920, 1080, false, 100)
		assert.equal(raised.modalTop, 112)
		assert.equal(raised.modalTop + raised.modalHeight, 1080 - 16)
		assert.truthy(raised.modalHeight < desktop.modalHeight)
		local ignoredInset = ResponsiveUiRules.computeFullSafeModalLayout(1920, 1080, false, 10)
		assert.equal(ignoredInset.modalTop, 84)
		assert.deepEqual(ignoredInset, desktop)

		local invalid = ResponsiveUiRules.computeFullSafeModalLayout(0, 0, nil)
		assert.deepEqual(invalid, desktop)
	end)

	t.test("places the training dummy exit button under the ring and above the Diablo HUD", function()
		local hud = ResponsiveUiRules.COMBAT_HUD

		local function assertClearOfHud(
			rect: ResponsiveUiRules.Rect,
			metrics: ResponsiveUiRules.CanvasMetrics,
			touch: boolean
		)
			local barHeight = if touch then hud.touchBarHeight else hud.pcBarHeight
			assert.truthy(rect.x >= 0)
			assert.truthy(rect.y >= 120)
			assert.truthy(rect.x + rect.w <= metrics.virtualWidth + 1e-4)
			assert.truthy(rect.y + rect.h <= metrics.virtualHeight + 1e-4)
			assert.near(rect.x + rect.w * 0.5, metrics.virtualWidth * 0.5, 0.51)
			assert.truthy(rect.y + rect.h <= metrics.virtualHeight - hud.bottomMargin - barHeight - 80)
		end

		local pc = ResponsiveUiRules.computeCanvas(1920, 1080)
		local pcRect = ResponsiveUiRules.computeDummyExitButtonRect(pc, false)
		assert.equal(pcRect.w, 236)
		assert.equal(pcRect.h, 68)
		assert.equal(pcRect.x, math.floor((1920 - 236) * 0.5))
		assert.equal(pcRect.y, 1080 - hud.bottomMargin - hud.pcBarHeight - 104 - 68)
		assert.truthy(pcRect.y + pcRect.h <= 1080 - 16 - 140 - 80)
		assertClearOfHud(pcRect, pc, false)

		local touch = ResponsiveUiRules.computeCanvas(2305, 976)
		local touchRect = ResponsiveUiRules.computeDummyExitButtonRect(touch, true)
		assert.equal(touchRect.w, 216)
		assert.equal(touchRect.h, 64)
		assertClearOfHud(touchRect, touch, true)

		local windowed = ResponsiveUiRules.computeCanvas(1280, 720)
		local windowedRect = ResponsiveUiRules.computeDummyExitButtonRect(windowed, false)
		assert.equal(windowedRect.w, 236)
		assert.equal(windowedRect.h, 68)
		assertClearOfHud(windowedRect, windowed, false)
	end)

	t.test("places topbar icon slots beside Settings without overlap in compact and fallback modes", function()
		for slot = 0, 2 do
			local compact = ResponsiveUiRules.computeTopbarIconPlacement(slot, 58, 0, 36)
			assert.equal(compact.size, 44)
			assert.equal(compact.anchorY, 1)
			assert.equal(compact.y, -2)
			assert.equal(compact.x, 8 + slot * 52)
		end
		local compact0 = ResponsiveUiRules.computeTopbarIconPlacement(0, 96, 12, 40)
		local compact1 = ResponsiveUiRules.computeTopbarIconPlacement(1, 96, 12, 40)
		local compact2 = ResponsiveUiRules.computeTopbarIconPlacement(2, 96, 12, 40)
		assert.equal(compact1.x, compact0.x + 52)
		assert.equal(compact2.x, compact1.x + 52)

		for slot = 0, 2 do
			local fallback = ResponsiveUiRules.computeTopbarIconPlacement(slot, 200, 0, 58)
			assert.equal(fallback.size, 44)
			assert.equal(fallback.anchorY, 0)
			assert.equal(fallback.y, 58 - 44 - 2)
			assert.equal(fallback.x, math.max(0, 168) + 8 + slot * 52)
		end
		local fallbackInset = ResponsiveUiRules.computeTopbarIconPlacement(0, 180, 220, 20)
		assert.equal(fallbackInset.x, 220 + 8)
		assert.equal(fallbackInset.y, 58 - 44 - 2)
		local fallback1 = ResponsiveUiRules.computeTopbarIconPlacement(1, 180, 220, 72)
		local fallback0 = ResponsiveUiRules.computeTopbarIconPlacement(0, 180, 220, 72)
		local fallback2 = ResponsiveUiRules.computeTopbarIconPlacement(2, 180, 220, 72)
		assert.equal(fallback1.x, fallback0.x + 52)
		assert.equal(fallback2.x, fallback1.x + 52)
		assert.equal(fallback0.y, 72 - 44 - 2)

		local nanSlot = ResponsiveUiRules.computeTopbarIconPlacement(0 / 0, 0 / 0, 0 / 0, 0 / 0)
		assert.equal(nanSlot.x, 8)
		assert.equal(nanSlot.y, -2)
		assert.equal(nanSlot.anchorY, 1)
		local negSlot = ResponsiveUiRules.computeTopbarIconPlacement(-3, 58, 0, 36)
		assert.equal(negSlot.x, 8)
		local infSlot = ResponsiveUiRules.computeTopbarIconPlacement(math.huge, 58, 0, 36)
		assert.equal(infSlot.x, 8)
	end)

	t.test("computes a behind-back camera pose and falls back to dungeon north", function()
		local function assertBehind(
			pose: ResponsiveUiRules.BehindCameraPose,
			rootX: number,
			rootY: number,
			rootZ: number,
			lookX: number,
			lookZ: number
		)
			local mag = math.sqrt(lookX * lookX + lookZ * lookZ)
			local lx = lookX / mag
			local lz = lookZ / mag
			local eyeDot = (pose.eyeX - rootX) * lx + (pose.eyeZ - rootZ) * lz
			local targetDot = (pose.targetX - rootX) * lx + (pose.targetZ - rootZ) * lz
			assert.truthy(eyeDot < 0, "eye should sit behind the facing vector")
			assert.truthy(targetDot > 0, "target should sit ahead of the facing vector")
			assert.near(pose.eyeY, rootY + 2.5 + 6, 1e-6)
			assert.near(pose.targetY, rootY + 2.5, 1e-6)
		end

		local north = ResponsiveUiRules.computeBehindCameraPose(10, 4, 20, 0, -1)
		assert.near(north.eyeX, 10, 1e-6)
		assert.near(north.eyeZ, 20 + 14, 1e-6)
		assert.near(north.targetZ, 20 - 16, 1e-6)
		assertBehind(north, 10, 4, 20, 0, -1)

		local east = ResponsiveUiRules.computeBehindCameraPose(0, 0, 0, 1, 0)
		assert.near(east.eyeX, -14, 1e-6)
		assert.near(east.targetX, 16, 1e-6)
		assertBehind(east, 0, 0, 0, 1, 0)

		local diagonal = ResponsiveUiRules.computeBehindCameraPose(5, 1, -3, 1, -1)
		assertBehind(diagonal, 5, 1, -3, 1, -1)

		local zero = ResponsiveUiRules.computeBehindCameraPose(2, 3, 4, 0, 0)
		assert.near(zero.eyeZ, 4 + 14, 1e-6)
		assert.near(zero.targetZ, 4 - 16, 1e-6)
		assertBehind(zero, 2, 3, 4, 0, -1)

		local nanLook = ResponsiveUiRules.computeBehindCameraPose(0, 0, 0, 0 / 0, math.huge)
		assert.near(nanLook.eyeZ, 14, 1e-6)
		assert.near(nanLook.targetZ, -16, 1e-6)
		local nanRoot = ResponsiveUiRules.computeBehindCameraPose(0 / 0, math.huge, -math.huge, 0, -1)
		assert.near(nanRoot.eyeX, 0, 1e-6)
		assert.near(nanRoot.eyeY, 8.5, 1e-6)
		local custom = ResponsiveUiRules.computeBehindCameraPose(0, 0, 0, 0, -1, 0 / 0, math.huge)
		assert.near(custom.eyeZ, 14, 1e-6)
		assert.near(custom.eyeY, 8.5, 1e-6)
	end)

	t.test("keeps 4-button Left-Rail BM menu inside Y < 0.66 and non-overlapping across all devices", function()
		local devices = {
			{ name = "PhoneSE", w = 667, h = 375 },
			{ name = "Phone14", w = 844, h = 390 },
			{ name = "PhonePixel", w = 915, h = 412 },
			{ name = "Tablet", w = 1024, h = 768 },
			{ name = "Windowed800", w = 800, h = 600 },
			{ name = "WindowedSquare", w = 700, h = 700 },
			{ name = "Desktop1080", w = 1920, h = 1080 },
			{ name = "Desktop1440", w = 2560, h = 1440 },
			{ name = "Desktop4K", w = 3840, h = 2160 },
		}
		for _, dev in ipairs(devices) do
			local metrics = ResponsiveUiRules.computeCanvas(dev.w, dev.h)
			local equip = ResponsiveUiRules.computeEquipmentHudLayout(metrics)
			local lobby = ResponsiveUiRules.computeLobbyHudLayout(metrics)
			local dungeon = ResponsiveUiRules.computeDungeonHudLayout(metrics)
			local rail = equip.leftMenuRail
			assert.truthy(
				ResponsiveUiRules.rectInsideCanvas(rail, metrics.virtualWidth, metrics.virtualHeight),
				dev.name .. " rail inside canvas"
			)
			assert.truthy((rail.y + rail.h) / metrics.virtualHeight < 0.66, dev.name .. " rail bottom above Y < 0.66")
			assert.falsy(
				ResponsiveUiRules.rectsOverlap(rail, lobby.bottomLeftStats),
				dev.name .. " rail vs bottomLeftStats"
			)
			assert.falsy(
				ResponsiveUiRules.rectsOverlap(rail, dungeon.topLeftAction),
				dev.name .. " rail vs topLeftAction"
			)
			assert.falsy(
				ResponsiveUiRules.rectsOverlap(rail, lobby.mobileJumpZone),
				dev.name .. " rail vs mobileJumpZone"
			)
		end
	end)

	t.test("clamps dungeon loading progress and treats empty totals as zero", function()
		assert.equal(ResponsiveUiRules.loadingProgress(0, 0), 0)
		assert.equal(ResponsiveUiRules.loadingProgress(4, 0), 0)
		assert.equal(ResponsiveUiRules.loadingProgress(4, -2), 0)
		assert.equal(ResponsiveUiRules.loadingProgress(0 / 0, 10), 0)
		assert.equal(ResponsiveUiRules.loadingProgress(3, 0 / 0), 0)
		assert.equal(ResponsiveUiRules.loadingProgress(math.huge, 10), 0)
		assert.equal(ResponsiveUiRules.loadingProgress(3, math.huge), 0)
		assert.equal(ResponsiveUiRules.loadingProgress(-math.huge, 10), 0)
		assert.equal(ResponsiveUiRules.loadingProgress(-4, 10), 0)
		assert.equal(ResponsiveUiRules.loadingProgress(0, 10), 0)
		assert.near(ResponsiveUiRules.loadingProgress(3, 10), 0.3, 1e-6)
		assert.equal(ResponsiveUiRules.loadingProgress(10, 10), 1)
		assert.equal(ResponsiveUiRules.loadingProgress(15, 10), 1)
	end)

	t.test("keeps dungeon loading panels inside the canvas and clear of combat HUD", function()
		assert.equal(ResponsiveUiRules.DUNGEON_LOADING.lobbyPanelWidth, 720)
		assert.equal(ResponsiveUiRules.DUNGEON_LOADING.lobbyPanelHeight, 280)
		assert.equal(ResponsiveUiRules.DUNGEON_LOADING.combatStripWidth, 640)
		assert.equal(ResponsiveUiRules.DUNGEON_LOADING.combatStripHeight, 88)
		assert.truthy(ResponsiveUiRules.DUNGEON_LOADING.lobbyPanelWidth <= 1280)
		assert.truthy(ResponsiveUiRules.DUNGEON_LOADING.lobbyPanelHeight <= 860)

		for _, device in DEVICES do
			local m = ResponsiveUiRules.computeCanvas(device.w, device.h)
			local loading = ResponsiveUiRules.computeDungeonLoadingLayout(m)
			local lobby = ResponsiveUiRules.computeLobbyHudLayout(m)
			local combat = ResponsiveUiRules.computeCombatHudLayout(m, "Touch")
			local combatPc = ResponsiveUiRules.computeCombatHudLayout(m, "Keyboard")
			local dungeon = ResponsiveUiRules.computeDungeonHudLayout(m)
			local equipment = ResponsiveUiRules.computeEquipmentHudLayout(m)
			local pen = ResponsiveUiRules.computePenRosterHudLayout(m)
			local rects = {
				{ name = "lobbyPanel", rect = loading.lobbyPanel },
				{ name = "combatStrip", rect = loading.combatStrip },
				{ name = "lobbyFailure", rect = loading.lobbyFailure },
				{ name = "combatFailure", rect = loading.combatFailure },
			}
			local reserved = {
				{ name = "bottomLeftGold", rect = lobby.bottomLeftGold },
				{ name = "rightActionRail", rect = lobby.rightActionRail },
				{ name = "mobileJumpZone", rect = lobby.mobileJumpZone },
				{ name = "bottomHotbarTouch", rect = combat.bottomHotbar },
				{ name = "bottomHotbarPc", rect = combatPc.bottomHotbar },
				{ name = "touchPad", rect = combat.touchPad },
				{ name = "topLeftAction", rect = dungeon.topLeftAction },
				{ name = "bossHud", rect = dungeon.bossHud },
				{ name = "bossMeta", rect = dungeon.bossMeta },
				{ name = "bossCallout", rect = dungeon.bossCallout },
				{ name = "leftMenuRail", rect = equipment.leftMenuRail },
				{ name = "penOpenButton", rect = pen.openButton },
			}

			assert.near(loading.lobbyPanel.x + loading.lobbyPanel.w / 2, m.virtualWidth / 2, 1e-4, device.name)
			assert.near(loading.lobbyPanel.y + loading.lobbyPanel.h / 2, m.virtualHeight / 2, 1e-4, device.name)
			assert.near(loading.combatStrip.x + loading.combatStrip.w / 2, m.virtualWidth / 2, 1e-4, device.name)
			assert.near(
				loading.combatStrip.y,
				dungeon.bossCallout.y + dungeon.bossCallout.h + ResponsiveUiRules.DUNGEON_LOADING.combatStripGap,
				1e-4,
				device.name
			)
			assert.truthy(loading.combatStrip.y + loading.combatStrip.h < m.virtualHeight * 0.66, device.name)

			for _, entry in rects do
				assert.truthy(
					ResponsiveUiRules.rectInsideCanvas(entry.rect, m.virtualWidth, m.virtualHeight),
					device.name .. " inside: " .. entry.name
				)
				for _, reservedEntry in reserved do
					assert.falsy(
						ResponsiveUiRules.rectsOverlap(entry.rect, reservedEntry.rect),
						device.name .. " overlap: " .. entry.name .. " vs " .. reservedEntry.name
					)
				end
			end
		end
	end)
end
