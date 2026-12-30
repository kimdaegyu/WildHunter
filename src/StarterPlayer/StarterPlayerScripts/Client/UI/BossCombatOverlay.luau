--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ResponsiveCanvas = require(ReplicatedStorage.Core.ResponsiveCanvas)
local Localization = require(ReplicatedStorage.Core.Localization)
local Keys = require(ReplicatedStorage.Core.LocalizationKeys)
local Tokens = require(ReplicatedStorage.Shared.Config.UIThemeTokens)
local Rules = require(ReplicatedStorage.Shared.Rules.BossGimmickRules)
local BossCombatFSM = require(ReplicatedStorage.Shared.Rules.BossCombatFSM)
local Theme = require(script.Parent.UITheme)
local colors = Tokens.COLORS
local white = Theme.color(colors.TextPrimary)
local cyan = Theme.color(colors.AccentCyan)
local gold = Theme.color(colors.AccentGold)
local green = Theme.color(colors.AccentEmerald)
local cfg = require(ReplicatedStorage.Shared.Rules.TelegraphVisualRules).OVERLAY
local Overlay = {}

local function frame(parent: Instance, name: string, color: Color3, size: UDim2, pos: UDim2): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.Size = size
	f.Position = pos
	f.BorderSizePixel = 0
	f.BackgroundColor3 = color
	f.Parent = parent
	return f
end

function Overlay.create(gui: PlayerGui)
	local canvas = ResponsiveCanvas.create(gui, "BossCombatOverlay", { displayOrder = 9 })
	local frost, edges = {}, {}
	-- The lower two corners end at the mobile combat cut-off.
	for _, side in { 0, 1 } do
		local edge =
			frame(canvas.root, "Pulse", cyan, UDim2.fromScale(0.065, cfg.edgeBottom), UDim2.fromScale(side * 0.935, 0))
		local fade = Instance.new("UIGradient")
		fade.Rotation = side * 180
		fade.Transparency = NumberSequence.new(0, 1)
		fade.Parent = edge
		table.insert(edges, edge)
		for _, row in { 0, 1 } do
			local corner = frame(
				canvas.root,
				"Rime",
				white,
				UDim2.fromScale(0.145, 0.19),
				UDim2.fromScale(side * 0.855, row * (cfg.edgeBottom - 0.19))
			)
			local ice = Instance.new("UIGradient")
			ice.Rotation = if row == 0 then 45 + 90 * side else -45 - 90 * side
			ice.Color = ColorSequence.new(white, cyan)
			ice.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0),
				NumberSequenceKeypoint.new(0.5, 1),
				NumberSequenceKeypoint.new(1, 1),
			})
			ice.Parent = corner
			table.insert(frost, corner)
		end
	end
	local badge = frame(
		canvas.root,
		"BossStatus",
		Theme.color(colors.SurfacePanel),
		UDim2.fromOffset(cfg.width, cfg.height),
		UDim2.new(1, cfg.gap, 0, 0)
	)
	Theme.applyCorner(badge, Tokens.CORNERS.badge)
	local outline = Theme.applyStroke(badge, gold, 2, 0)
	local bar = frame(badge, "Remaining", gold, UDim2.fromScale(1, 0.1), UDim2.fromScale(0, 0.9))
	local shield = frame(badge, "BrokenShield", gold, UDim2.fromOffset(22, 19), UDim2.fromOffset(12, 9))
	Theme.applyCorner(shield, 5)
	frame(shield, "Tip", gold, UDim2.fromOffset(14, 14), UDim2.fromOffset(4, 8)).Rotation = 45
	for i = 0, 2 do
		frame(shield, "Crack", badge.BackgroundColor3, UDim2.fromOffset(4, 11), UDim2.fromOffset(9, i * 8 - 1)).Rotation = if i
				== 1
			then -35
			else 35
	end
	local label = Instance.new("TextLabel")
	label.AutoLocalize = false
	label.BackgroundTransparency = 1
	label.Font = Theme.resolveFont("display")
	label.TextWrapped = false
	label.Text = ""
	ResponsiveCanvas.fitText(label, 24, 20)
	label.Parent = badge
	local border = frame(canvas.root, "ReflectShield", white, UDim2.fromScale(1, 1), UDim2.fromScale(0, 0))
	border.BackgroundTransparency = 1
	Theme.applyCorner(border, Tokens.CORNERS.card)
	local metal = Theme.applyStroke(border, white, 4, 0)
	local sheen = Instance.new("UIGradient")
	sheen.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, white),
		ColorSequenceKeypoint.new(0.5, Theme.color(colors.SurfacePanelTop)),
		ColorSequenceKeypoint.new(1, white),
	})
	sheen.Rotation = 32
	sheen.Parent = metal
	local panel: Frame? = nil
	local status = ""
	local untilAt, duration, spark, pulse, chill = 0, 1, 0, 0, 0
	local guide = false
	local lastLabel = ""
	local function flash(color: Color3, now: number)
		pulse = now + 0.3
		for _, edge in edges do
			edge.BackgroundColor3 = color
		end
	end
	local function event(key: string, now: number)
		if key == "BossReflectActivate" then
			status = "Reflect"
			duration = Rules.P046_REFLECT_DURATION_SEC
		elseif key == "BossReflectBreak" or key == "BossExhaustedPant" then
			status = "Exhausted"
			duration = Rules.P046_EXHAUSTED_DURATION_SEC
		elseif key == "ChargeWallCrash" then
			status = "WallStun"
			duration = BossCombatFSM.WALL_CRASH_STUN_SEC
			flash(gold, now)
		elseif key == "BossWeakenBreak" then
			status = "Weaken"
			duration = Rules.P058_WEAKEN_DURATION_SEC
		elseif key == "ReflectHit" then
			spark = now + 0.16
			return
		elseif key == "BoomerangSpawn" then
			guide = true
			return
		elseif key == "BossBoomerangClash" then
			guide = false
			return
		elseif key == "Interrupt" then
			if status ~= "Weaken" then
				status = ""
			end
			return
		else
			return
		end
		untilAt = now + duration
	end
	local function step(now: number, dt: number, ratio: number)
		chill += (ratio - chill) * (1 - math.exp(-dt * 9))
		for _, corner in frost do
			corner.BackgroundTransparency = 1 - 0.7 * chill
		end
		for _, edge in edges do
			edge.BackgroundTransparency = 1 - 0.45 * math.clamp((pulse - now) / 0.3, 0, 1) ^ 2
		end
		if now >= untilAt then
			status = ""
		end
		if not panel or not panel.Parent then
			local hud = gui:FindFirstChild("WildHunterDungeonHud")
			local found = hud and hud:FindFirstChild("BossHud", true)
			panel = if found and found:IsA("Frame") then found else nil
			if panel then
				badge.Parent = panel
				border.Parent = panel
				badge.ZIndex = 15
				border.ZIndex = 14
			end
		end
		border.Visible = panel ~= nil and (status == "Reflect" or spark > now)
		if border.Visible then
			metal.Thickness = if spark > now then 8 else 4
			border.BackgroundTransparency = 1 - 0.6 * math.clamp((spark - now) / 0.16, 0, 1)
		end
		badge.Visible = panel ~= nil and (guide or status == "Weaken" or status == "Exhausted" or status == "WallStun")
		if badge.Visible then
			local weak = status == "Weaken"
			local wallStun = status == "WallStun"
			local color = if guide then cyan elseif weak or wallStun then gold else green
			outline.Color = color
			label.TextColor3 = color
			local labelKey = if guide then "Guide" else status
			if labelKey ~= lastLabel then
				lastLabel = labelKey
				label.Text = Localization.getText(
					if guide
						then Keys.Boss_Guide_Boomerang
						elseif weak then Keys.Boss_Status_Weakened
						elseif wallStun then Keys.Boss_Status_WallStun
						else Keys.Boss_Status_Exhausted
				)
			end
			label.Position = UDim2.fromOffset(if weak then 40 else 6, 0)
			label.Size = UDim2.new(1, if weak then -46 else -12, 1, -3)
			shield.Visible = weak
			bar.Visible = not guide
			bar.BackgroundColor3 = color
			bar.Size = UDim2.fromScale(math.clamp((untilAt - now) / duration, 0, 1), 0.1)
		end
	end
	local function reset()
		status = ""
		guide = false
		spark, pulse, chill = 0, 0, 0
		step(0, 0, 0)
	end
	reset()
	return {
		event = event,
		step = step,
		reset = reset,
		flash = flash,
		dodge = function(now: number, perfect: boolean)
			flash(if perfect then gold else cyan, now)
		end,
		enrage = function(now: number)
			flash(Theme.color(colors.AccentCrimson), now)
		end,
		destroy = function()
			badge:Destroy()
			border:Destroy()
			canvas.destroy()
		end,
	}
end
return Overlay
