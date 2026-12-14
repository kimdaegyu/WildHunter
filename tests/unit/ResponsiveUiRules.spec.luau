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

		-- A 74-design-px top bar occupies the exact same percentage of screen height on all four!
		local barDesignH = ResponsiveUiRules.LOBBY_HUD.topStatusHeight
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
			assert.equal(carry.y, 160, device.name)
			assert.equal(carry.y, lobby.dummyAutoBanner.y, device.name)
			assert.equal(carry.w, 680, device.name)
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

		assert.truthy(ResponsiveUiRules.COMBAT_HUD.hotbarWidth <= 680)
		assert.truthy(ResponsiveUiRules.COMBAT_HUD.hotbarHeight <= 116)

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

			for _, hudName in { "topLeftAction", "bossHud", "bossCallout" } do
				local hudRect = if hudName == "topLeftAction"
					then dungeon.topLeftAction
					elseif hudName == "bossCallout" then dungeon.bossCallout
					else dungeon.bossHud
				for _, reservedEntry in reserved do
					assert.falsy(
						ResponsiveUiRules.rectsOverlap(hudRect, reservedEntry.rect),
						device.name .. " overlap: " .. hudName .. " vs " .. reservedEntry.name
					)
				end
			end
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
				(equipment.leftMenuRail.y + equipment.leftMenuRail.h) / m.virtualHeight <= 0.68,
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

	t.test("places the pen roster button under Dungeons and centers the roster modal", function()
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
		assert.near(pen.openButton.x, 24, 1e-4)
		assert.near(pen.openButton.y, 82, 1e-4)
		assert.near(pen.openButton.w, 220, 1e-4)
		assert.near(pen.openButton.h, 56, 1e-4)
		assert.near(pen.openButton.y, dungeon.topLeftAction.y + dungeon.topLeftAction.h + 12, 1e-4)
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

	t.test("places the settings button at the top-right and centers the settings modal", function()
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
		assert.near(settings.openButton.x, 1920 - 24 - 220, 1e-4)
		assert.near(settings.openButton.y, 14, 1e-4)
		assert.near(settings.openButton.w, 220, 1e-4)
		assert.near(settings.openButton.h, 56, 1e-4)
		assert.near(settings.openButton.y, dungeon.topLeftAction.y, 1e-4)
		assert.near(settings.openButton.h, dungeon.topLeftAction.h, 1e-4)
		assert.near(settings.openButton.x + settings.openButton.w, 1920 - dungeon.topLeftAction.x, 1e-4)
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
		assert.equal(ResponsiveUiRules.DUNGEON_HUD.bossCalloutOffsetY, 242)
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
		assert.equal(originButtons.tackle.x, 82)
		assert.equal(originButtons.tackle.y, 242)
		assert.equal(originButtons.tackle.w, 72)
		assert.equal(originButtons.tackle.h, 72)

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
				{ name = "tackle", rect = buttons.tackle },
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
end
