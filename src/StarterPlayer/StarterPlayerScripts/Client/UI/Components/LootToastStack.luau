--!strict
-- Bottom-left loot toast stack. Caller supplies every player-facing string.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local EquipIconUtil = require(ReplicatedStorage.Core.EquipIconUtil)
local HudIconUtil = require(ReplicatedStorage.Core.HudIconUtil)
local InputMode = require(ReplicatedStorage.Core.InputMode)
local MonsterIconUtil = require(ReplicatedStorage.Core.MonsterIconUtil)
local ResponsiveCanvas = require(ReplicatedStorage.Core.ResponsiveCanvas)
local UIThemeTokens = require(ReplicatedStorage.Shared.Config.UIThemeTokens)
local LootToastRules = require(ReplicatedStorage.Shared.Rules.LootToastRules)
local ResponsiveUiRules = require(ReplicatedStorage.Shared.Rules.ResponsiveUiRules)
local UITheme = require(script.Parent.Parent.UITheme)
local ClientSettingsStore = require(script.Parent.Parent.Parent.Systems.ClientSettingsStore)

local LootToastStack = {}

export type LootToastStackHandle = {
	root: Frame,
	push: (self: LootToastStackHandle, input: LootToastRules.ToastInput) -> (),
	setVisible: (self: LootToastStackHandle, visible: boolean) -> (),
	destroy: (self: LootToastStackHandle) -> (),
}

type CardRecord = {
	id: number,
	holder: Frame,
	root: Frame,
	exiting: boolean,
}

local CARD_WIDTH = 310
local CARD_HEIGHT = 68
local CARD_GAP = 8
local STACK_HEIGHT = CARD_HEIGHT * 3 + CARD_GAP * 2
local SLIDE_IN_SEC = 0.22
local SLIDE_OUT_SEC = 0.18
local PC_MARGIN_X = 24
local TOAST_OFFSET_Y = -214

local sharedHandle: LootToastStackHandle? = nil
local pending: { LootToastRules.ToastInput } = {}

local function applyIcon(icon: ImageLabel, iconKind: string, iconId: number)
	if iconKind == "Equip" then
		EquipIconUtil.apply(icon, iconId)
	elseif iconKind == "Monster" then
		MonsterIconUtil.apply(icon, iconId)
	else
		HudIconUtil.applyIcon(icon, iconId)
	end
end

function LootToastStack.create(parent: Instance): LootToastStackHandle
	local player = Players.LocalPlayer
	local destroyed = false
	local state = LootToastRules.createState()
	local cards: { [number]: CardRecord } = {}
	local connections: { RBXScriptConnection } = {}
	local stopInputMode: (() -> ())? = nil

	local root = Instance.new("Frame")
	root.Name = "LootToastStack"
	root.BackgroundTransparency = 1
	root.BorderSizePixel = 0
	root.Active = false
	root.AnchorPoint = Vector2.new(0, 1)
	root.Size = UDim2.fromOffset(CARD_WIDTH, STACK_HEIGHT)
	root.ZIndex = 35
	root.Parent = parent

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	layout.Padding = UDim.new(0, CARD_GAP)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = root

	local function place()
		local touch = InputMode.get() == "Touch"
		local marginX = if touch then ResponsiveUiRules.LOBBY_HUD.touchStatsMarginX else PC_MARGIN_X
		root.Position = UDim2.new(0, marginX, 1, TOAST_OFFSET_Y)
	end
	place()

	local function syncModalVisibility()
		if player ~= nil and player:GetAttribute("FullSafeModalOpen") == true then
			root.Visible = false
		else
			root.Visible = true
		end
	end
	syncModalVisibility()

	local function destroyCard(record: CardRecord, instant: boolean)
		if record.exiting and not instant then
			return
		end
		record.exiting = true
		local reduced = ClientSettingsStore.get().reducedVfx
		if instant or reduced then
			if record.holder.Parent ~= nil then
				record.holder:Destroy()
			end
			cards[record.id] = nil
			return
		end
		local tween = TweenService:Create(
			record.root,
			TweenInfo.new(SLIDE_OUT_SEC, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{
				Position = UDim2.fromOffset(-48, 0),
				BackgroundTransparency = 1,
			}
		)
		tween.Completed:Connect(function()
			if record.holder.Parent ~= nil then
				record.holder:Destroy()
			end
			if cards[record.id] == record then
				cards[record.id] = nil
			end
		end)
		tween:Play()
	end

	local function spawnCard(toast: LootToastRules.ActiveToast)
		local grade = UIThemeTokens.getGradeStyle(toast.gradeId)
		local holder = Instance.new("Frame")
		holder.Name = "ToastHolder_" .. tostring(toast.id)
		holder.BackgroundTransparency = 1
		holder.BorderSizePixel = 0
		holder.Active = false
		holder.Size = UDim2.fromOffset(CARD_WIDTH, CARD_HEIGHT)
		holder.LayoutOrder = toast.id
		holder.ZIndex = 36
		holder.Parent = root

		local card = Instance.new("Frame")
		card.Name = "Toast_" .. tostring(toast.id)
		card.Size = UDim2.fromOffset(CARD_WIDTH, CARD_HEIGHT)
		card.BackgroundColor3 = UITheme.color("#0F172A")
		card.BackgroundTransparency = 0.14
		card.BorderSizePixel = 0
		card.Active = false
		card.ZIndex = 36
		UITheme.applyCorner(card, 12)
		UITheme.applyStroke(card, UITheme.color(grade.borderHex), 2.5, 0)
		card.Parent = holder

		local accent = Instance.new("Frame")
		accent.Name = "GradeBar"
		accent.BackgroundColor3 = UITheme.color(grade.borderHex)
		accent.BorderSizePixel = 0
		accent.Size = UDim2.fromOffset(5, CARD_HEIGHT)
		accent.Active = false
		accent.ZIndex = 37
		accent.Parent = card

		local icon = Instance.new("ImageLabel")
		icon.Name = "Icon"
		icon.BackgroundTransparency = 1
		icon.BorderSizePixel = 0
		icon.Position = UDim2.fromOffset(14, 8)
		icon.Size = UDim2.fromOffset(52, 52)
		icon.ScaleType = Enum.ScaleType.Fit
		icon.Active = false
		icon.ZIndex = 37
		icon.Parent = card
		applyIcon(icon, toast.iconKind, toast.iconId)

		local title = Instance.new("TextLabel")
		title.Name = "Title"
		title.BackgroundTransparency = 1
		title.BorderSizePixel = 0
		title.Position = UDim2.fromOffset(74, 8)
		title.Size = UDim2.new(1, -86, 0, 30)
		title.Font = UITheme.resolveFont("display")
		title.Text = toast.title
		title.TextColor3 = UITheme.color(grade.textHex)
		title.TextXAlignment = Enum.TextXAlignment.Left
		title.AutoLocalize = false
		title.Active = false
		title.ZIndex = 37
		ResponsiveCanvas.fitText(title, 22, 8)
		UITheme.applyStroke(title, UITheme.color(UIThemeTokens.COLORS.StrokeDark), 2, 0)
		title.Parent = card

		local subtitle = Instance.new("TextLabel")
		subtitle.Name = "Subtitle"
		subtitle.BackgroundTransparency = 1
		subtitle.BorderSizePixel = 0
		subtitle.Position = UDim2.fromOffset(74, 36)
		subtitle.Size = UDim2.new(1, -86, 0, 24)
		subtitle.Font = UITheme.resolveFont("body")
		subtitle.Text = toast.subtitle
		subtitle.TextColor3 = UITheme.color(UIThemeTokens.COLORS.TextMuted)
		subtitle.TextXAlignment = Enum.TextXAlignment.Left
		subtitle.AutoLocalize = false
		subtitle.Active = false
		subtitle.ZIndex = 37
		ResponsiveCanvas.fitText(subtitle, 20, 8)
		subtitle.Parent = card

		local record: CardRecord = {
			id = toast.id,
			holder = holder,
			root = card,
			exiting = false,
		}
		cards[toast.id] = record

		local reduced = ClientSettingsStore.get().reducedVfx
		if reduced then
			card.BackgroundTransparency = 1
			TweenService:Create(card, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				BackgroundTransparency = 0.14,
			}):Play()
		else
			card.Position = UDim2.fromOffset(-48, 0)
			TweenService:Create(card, TweenInfo.new(SLIDE_IN_SEC, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
				Position = UDim2.fromOffset(0, 0),
			}):Play()
		end
	end

	local function reconcile()
		local live: { [number]: boolean } = {}
		for _, toast in state.items do
			live[toast.id] = true
			if cards[toast.id] == nil then
				spawnCard(toast)
			end
		end
		for id, record in cards do
			if live[id] ~= true then
				destroyCard(record, false)
			end
		end
	end

	local handle: LootToastStackHandle
	handle = {
		root = root,
		push = function(_self: LootToastStackHandle, input: LootToastRules.ToastInput)
			if destroyed then
				return
			end
			LootToastRules.push(state, input, os.clock(), ClientSettingsStore.get().reducedVfx)
			reconcile()
		end,
		setVisible = function(_self: LootToastStackHandle, visible: boolean)
			if destroyed then
				return
			end
			root.Visible = visible
		end,
		destroy = function(_self: LootToastStackHandle)
			if destroyed then
				return
			end
			destroyed = true
			if sharedHandle == handle then
				sharedHandle = nil
			end
			if stopInputMode ~= nil then
				stopInputMode()
				stopInputMode = nil
			end
			for _, connection in connections do
				connection:Disconnect()
			end
			table.clear(connections)
			LootToastRules.clear(state)
			for _, record in cards do
				destroyCard(record, true)
			end
			table.clear(cards)
			if root.Parent ~= nil then
				root:Destroy()
			end
		end,
	}

	table.insert(
		connections,
		RunService.Heartbeat:Connect(function()
			if destroyed then
				return
			end
			local expired = LootToastRules.step(state, os.clock())
			if #expired > 0 then
				reconcile()
			end
		end)
	)
	if player ~= nil then
		table.insert(connections, player:GetAttributeChangedSignal("FullSafeModalOpen"):Connect(syncModalVisibility))
	end
	stopInputMode = InputMode.onChanged(function()
		place()
	end)

	sharedHandle = handle
	for _, input in pending do
		handle:push(input)
	end
	table.clear(pending)
	return handle
end

function LootToastStack.pushShared(input: LootToastRules.ToastInput)
	local handle = sharedHandle
	if handle ~= nil then
		handle:push(input)
		return
	end
	table.insert(pending, input)
end

return LootToastStack
