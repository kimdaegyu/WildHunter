--!strict
-- Thin Roblox adapter over the pure UIThemeTokens SSOT.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HudIconUtil = require(ReplicatedStorage.Core.HudIconUtil)
local UiSkinAssets = require(ReplicatedStorage.Core.UiSkinAssets)
local UIThemeTokens = require(ReplicatedStorage.Shared.Config.UIThemeTokens)

local UITheme = {}

export type PanelStyleOptions = {
	corner: number?,
	rimColor: Color3?,
	transparency: number?,
}

export type SkinKey = UiSkinAssets.SkinKey
export type PanelKind = "Modal" | "Card" | "Inset"

export type ModalOverlayHandle = {
	setTheme: (self: ModalOverlayHandle, themeKey: UIThemeTokens.ModalThemeKey) -> (),
	setIcon: (self: ModalOverlayHandle, iconId: number?) -> (),
	destroy: (self: ModalOverlayHandle) -> (),
}

local WHITE = Color3.new(1, 1, 1)

-- Mockup palette (1920x1080 design units). Header slate is intentionally NOT the legacy gold ribbon.
UITheme.HEADER_HEX = "#151E32"
UITheme.HEADER_RULE_HEX = "#090D16"
UITheme.SECTION_HEX = "#94A3B8"
UITheme.SECTION_ACCESSORY_HEX = "#C084FC"
UITheme.SECTION_SKILL_HEX = "#67E8F9"
UITheme.EQUIPPED_BADGE_HEX = "#22C55E"

-- Flat fallback look used when a 9-Slice asset is missing (not uploaded / offline).
local FALLBACK_LOOK: { [string]: { fill: string, stroke: string, corner: number } } = {
	PanelModal = { fill = "#141B2D", stroke = "#090D16", corner = UIThemeTokens.CORNERS.modal },
	PanelCard = { fill = "#1E293B", stroke = "#090D16", corner = UIThemeTokens.CORNERS.card },
	PanelInset = { fill = "#0F172A", stroke = "#334155", corner = UIThemeTokens.CORNERS.inset },
	BtnPrimary = { fill = "#22C55E", stroke = "#090D16", corner = UIThemeTokens.CORNERS.button },
	BtnAction = { fill = "#06B6D4", stroke = "#090D16", corner = UIThemeTokens.CORNERS.button },
	BtnReward = { fill = "#FFB800", stroke = "#090D16", corner = UIThemeTokens.CORNERS.button },
	BtnDanger = { fill = "#EF4444", stroke = "#090D16", corner = UIThemeTokens.CORNERS.button },
	BtnNeutral = { fill = "#334155", stroke = "#090D16", corner = UIThemeTokens.CORNERS.button },
	SlotEmpty = { fill = "#0F172A", stroke = "#334155", corner = UIThemeTokens.CORNERS.inset },
	SlotGrade1 = { fill = "#0F172A", stroke = "#B8C0CC", corner = UIThemeTokens.CORNERS.inset },
	SlotGrade2 = { fill = "#0F172A", stroke = "#3B82F6", corner = UIThemeTokens.CORNERS.inset },
	SlotGrade3 = { fill = "#0F172A", stroke = "#A855F7", corner = UIThemeTokens.CORNERS.inset },
	SlotGrade4 = { fill = "#0F172A", stroke = "#F59E0B", corner = UIThemeTokens.CORNERS.inset },
	SlotGrade5 = { fill = "#0F172A", stroke = "#EF4444", corner = UIThemeTokens.CORNERS.inset },
	SlotSelected = { fill = "#FFFFFF", stroke = "#FDE047", corner = UIThemeTokens.CORNERS.inset },
}

function UITheme.color(hex: string): Color3
	if type(hex) ~= "string" then
		return WHITE
	end
	local rgb = UIThemeTokens.parseHex(hex)
	if rgb == nil then
		return WHITE
	end
	return Color3.fromRGB(rgb.r, rgb.g, rgb.b)
end

function UITheme.applyCorner(parent: Instance, radius: number): UICorner
	local corner = Instance.new("UICorner")
	corner.Name = "ThemeCorner"
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent
	return corner
end

function UITheme.applyStroke(parent: Instance, color: Color3, thickness: number, transparency: number?): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Name = "ThemeStroke"
	stroke.Color = color
	stroke.Thickness = thickness
	stroke.Transparency = if transparency ~= nil then transparency else 0
	stroke.Parent = parent
	return stroke
end

function UITheme.applyVerticalGradient(parent: Instance, topHex: string, midHex: string?, bottomHex: string): UIGradient
	if parent:IsA("GuiObject") then
		parent.BackgroundColor3 = WHITE
	end
	local existing = parent:FindFirstChild("ThemeGradient")
	if existing ~= nil then
		existing:Destroy()
	end

	local gradient = Instance.new("UIGradient")
	gradient.Name = "ThemeGradient"
	gradient.Rotation = 90
	local top = UITheme.color(topHex)
	local bottom = UITheme.color(bottomHex)
	if midHex ~= nil and midHex ~= "" then
		gradient.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, top),
			ColorSequenceKeypoint.new(0.5, UITheme.color(midHex)),
			ColorSequenceKeypoint.new(1, bottom),
		})
	else
		gradient.Color = ColorSequence.new(top, bottom)
	end
	gradient.Parent = parent
	return gradient
end

function UITheme.applyPanelStyle(frame: Frame, options: PanelStyleOptions?)
	local cornerRadius = UIThemeTokens.CORNERS.panel
	local transparency = 0
	local rimColor: Color3? = nil
	if options ~= nil then
		if options.corner ~= nil then
			cornerRadius = options.corner
		end
		if options.transparency ~= nil then
			transparency = options.transparency
		end
		rimColor = options.rimColor
	end

	frame.BorderSizePixel = 0
	frame.BackgroundTransparency = transparency
	UITheme.applyVerticalGradient(frame, UIThemeTokens.COLORS.SurfacePanelTop, nil, UIThemeTokens.COLORS.SurfacePanel)
	UITheme.applyCorner(frame, cornerRadius)
	UITheme.applyStroke(frame, UITheme.color(UIThemeTokens.COLORS.StrokeDark), UIThemeTokens.STROKES.outer, 0)

	-- Rim is a child Frame. Put UIListLayout / UIGridLayout on an inner body, not on `frame`.
	if rimColor ~= nil then
		local rim = Instance.new("Frame")
		rim.Name = "Rim"
		rim.BackgroundTransparency = 1
		rim.BorderSizePixel = 0
		rim.Active = false
		rim.Selectable = false
		rim.Size = UDim2.new(1, -4, 1, -4)
		rim.Position = UDim2.fromOffset(2, 2)
		rim.ZIndex = 1
		UITheme.applyCorner(rim, math.max(0, cornerRadius - 2))
		UITheme.applyStroke(rim, rimColor, UIThemeTokens.STROKES.rim, 0)
		rim.Parent = frame
	end
end

function UITheme.applyGlossOverlay(parent: GuiObject, radius: number, topTransparency: number?): Frame
	local shine = if topTransparency ~= nil then topTransparency else 0.72
	if shine ~= shine or shine < 0 or shine > 1 then
		shine = 0.72
	end

	local gloss = Instance.new("Frame")
	gloss.Name = "Gloss"
	gloss.BackgroundColor3 = WHITE
	gloss.BackgroundTransparency = 0
	gloss.BorderSizePixel = 0
	gloss.Size = UDim2.new(1, 0, 0.46, 0)
	gloss.Active = false
	gloss.Selectable = false
	gloss.ZIndex = parent.ZIndex + 1
	gloss.Parent = parent
	UITheme.applyCorner(gloss, radius)

	local fade = Instance.new("UIGradient")
	fade.Name = "GlossGradient"
	fade.Rotation = 90
	fade.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, shine),
		NumberSequenceKeypoint.new(1, 1),
	})
	fade.Parent = gloss
	return gloss
end

local FALLBACK_CORNER_NAME = "SkinFallbackCorner"
local FALLBACK_STROKE_NAME = "SkinFallbackStroke"

local function clearSkinFallback(image: Instance)
	local corner = image:FindFirstChild(FALLBACK_CORNER_NAME)
	if corner ~= nil then
		corner:Destroy()
	end
	local stroke = image:FindFirstChild(FALLBACK_STROKE_NAME)
	if stroke ~= nil then
		stroke:Destroy()
	end
end

-- Paints a 9-Slice skin on an ImageLabel / ImageButton. Returns false when the skin asset is unavailable and a flat
-- fallback (fill + corner + stroke) was applied instead, so UI stays readable offline.
function UITheme.applySkin(image: ImageLabel | ImageButton, key: SkinKey): boolean
	local gui = image :: ImageLabel
	local info = UiSkinAssets.get(key)
	if info ~= nil then
		clearSkinFallback(gui)
		gui.Image = info.image
		gui.ImageRectOffset = Vector2.zero
		gui.ImageRectSize = Vector2.zero
		gui.ScaleType = Enum.ScaleType.Slice
		gui.SliceCenter = info.sliceCenter
		gui.SliceScale = info.sliceScale
		gui.BackgroundTransparency = 1
		gui.BorderSizePixel = 0
		return true
	end

	local look = FALLBACK_LOOK[key]
	gui.Image = ""
	gui.BorderSizePixel = 0
	if look == nil then
		gui.BackgroundTransparency = 1
		return false
	end
	gui.BackgroundColor3 = UITheme.color(look.fill)
	gui.BackgroundTransparency = if key == "SlotSelected" then 1 else 0
	local corner = gui:FindFirstChild(FALLBACK_CORNER_NAME)
	if corner == nil then
		local created = UITheme.applyCorner(gui, look.corner)
		created.Name = FALLBACK_CORNER_NAME
	end
	local stroke = gui:FindFirstChild(FALLBACK_STROKE_NAME)
	if stroke == nil then
		local created = UITheme.applyStroke(gui, UITheme.color(look.stroke), 2, 0)
		created.Name = FALLBACK_STROKE_NAME
		created.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	else
		local existingStroke = stroke :: UIStroke
		existingStroke.Color = UITheme.color(look.stroke)
	end
	return false
end

function UITheme.hasSkin(key: SkinKey): boolean
	return UiSkinAssets.get(key) ~= nil
end

function UITheme.skinKeyForPanel(kind: PanelKind): SkinKey
	if kind == "Modal" then
		return "PanelModal"
	elseif kind == "Card" then
		return "PanelCard"
	end
	return "PanelInset"
end

function UITheme.gradeSkinKey(gradeId: number?): SkinKey
	return UiSkinAssets.gradeSkinKey(gradeId)
end

function UITheme.buttonSkinKey(variant: string): SkinKey
	return UiSkinAssets.buttonSkinKey(variant)
end

-- 9-Slice container (PanelModal / PanelCard / PanelInset). Caller sets Size / Position.
function UITheme.createPanel(kind: PanelKind, name: string, parent: Instance?): ImageLabel
	local panel = Instance.new("ImageLabel")
	panel.Name = name
	panel.Active = false
	UITheme.applySkin(panel, UITheme.skinKeyForPanel(kind))
	panel.Parent = parent
	return panel
end

-- Square 9-Slice slot frame tinted by 5-grade (nil / 0 = empty slot).
function UITheme.createSlotFrame(name: string, parent: Instance?, gradeId: number?): ImageLabel
	local frame = Instance.new("ImageLabel")
	frame.Name = name
	frame.Active = false
	local key: SkinKey = if gradeId ~= nil and gradeId >= 1 then UITheme.gradeSkinKey(gradeId) else "SlotEmpty"
	UITheme.applySkin(frame, key)
	frame.Parent = parent
	return frame
end

-- Uppercase section header label (20px Bold slate by default). Korean strings are unaffected by upper().
function UITheme.sectionText(text: string): string
	return string.upper(text)
end

function UITheme.resolveFont(role: "display" | "headline" | "body"): Enum.Font
	if role == "display" then
		return Enum.Font.FredokaOne
	elseif role == "headline" then
		return Enum.Font.GothamBlack
	end
	return Enum.Font.GothamBold
end

function UITheme.applyGradientText(
	label: TextLabel | TextButton,
	preset: UIThemeTokens.TextGradientKey,
	strokeThickness: number?
): UIGradient
	local palette = UIThemeTokens.getTextGradient(preset)
	label.TextColor3 = WHITE

	local existing = label:FindFirstChild("ThemeGradient")
	if existing ~= nil then
		existing:Destroy()
	end
	local gradient = Instance.new("UIGradient")
	gradient.Name = "ThemeGradient"
	gradient.Rotation = 90
	gradient.Color = ColorSequence.new(UITheme.color(palette.top), UITheme.color(palette.bottom))
	gradient.Parent = label

	local thickness = if strokeThickness ~= nil then strokeThickness else 3
	if thickness ~= thickness or thickness < 0 or thickness >= math.huge then
		thickness = 3
	end
	local strokeChild = label:FindFirstChild("ThemeStroke")
	local stroke: UIStroke
	if strokeChild ~= nil and strokeChild:IsA("UIStroke") then
		stroke = strokeChild
	else
		stroke = UITheme.applyStroke(label, UITheme.color(palette.stroke), thickness, 0)
	end
	stroke.Color = UITheme.color(palette.stroke)
	stroke.Thickness = thickness
	stroke.Transparency = 0
	return gradient
end

function UITheme.applyHeaderTheme(header: GuiObject, themeKey: UIThemeTokens.ModalThemeKey): UIGradient
	local palette = UIThemeTokens.getModalTheme(themeKey)
	return UITheme.applyVerticalGradient(header, palette.headerTop, nil, palette.headerBottom)
end

function UITheme.applyTopHighlightRim(card: GuiObject, colorHex: string?, transparency: number?): Frame
	local hex = if type(colorHex) == "string" and colorHex ~= "" then colorHex else "#64748B"
	local fade = if type(transparency) == "number" and transparency == transparency then transparency else 0.55
	if fade < 0 then
		fade = 0
	elseif fade > 1 then
		fade = 1
	end
	local existing = card:FindFirstChild("TopHighlightRim")
	if existing ~= nil then
		existing:Destroy()
	end
	local rim = Instance.new("Frame")
	rim.Name = "TopHighlightRim"
	rim.BackgroundColor3 = UITheme.color(hex)
	rim.BackgroundTransparency = fade
	rim.BorderSizePixel = 0
	rim.Position = UDim2.fromOffset(4, 3)
	rim.Size = UDim2.new(1, -8, 0, 2)
	rim.Active = false
	rim.Selectable = false
	rim.ZIndex = card.ZIndex + 1
	rim.Parent = card
	UITheme.applyCorner(rim, 1)
	return rim
end

local HEADER_ICON_SIZE = 56
local HEADER_ICON_SHIFT = 68

local function headerCornerRadius(header: GuiObject): number
	local corner = header:FindFirstChildOfClass("UICorner")
	if corner ~= nil then
		return corner.CornerRadius.Offset
	end
	return 14
end

local function clampHeaderIcon(icon: ImageLabel, _window: GuiObject, header: GuiObject)
	local headerLeft = header.Position.X.Offset
	local headerTop = header.Position.Y.Offset
	local headerH = if header.Size.Y.Offset > 0 then header.Size.Y.Offset else 72
	local headerMidY = headerTop + headerH * 0.5
	local headerIconX = headerLeft + 44
	icon.Size = UDim2.fromOffset(HEADER_ICON_SIZE, HEADER_ICON_SIZE)
	icon.Rotation = -4
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.fromOffset(headerIconX, headerMidY)
end

local function shouldShiftHeaderChild(child: GuiObject): boolean
	if
		child.Name == "StripeClip"
		or child.Name == "HeaderRule"
		or child.Name == "Rule"
		or child.Name == "HeaderIcon"
	then
		return false
	end
	if child.AnchorPoint.X >= 0.9 then
		return false
	end
	return child.Position.X.Scale == 0
end

function UITheme.attachModalChrome(
	window: GuiObject,
	header: GuiObject,
	themeKey: UIThemeTokens.ModalThemeKey,
	iconId: number?
): ModalOverlayHandle
	window.ClipsDescendants = false
	local destroyed = false
	local currentIconId: number? = iconId
	local iconActive = false
	local shifted: { [GuiObject]: UDim2 } = {}
	local connections: { RBXScriptConnection } = {}

	local stripeClip = Instance.new("Frame")
	stripeClip.Name = "StripeClip"
	stripeClip.BackgroundTransparency = 1
	stripeClip.BorderSizePixel = 0
	stripeClip.Size = UDim2.fromScale(1, 1)
	stripeClip.ClipsDescendants = true
	stripeClip.Active = false
	stripeClip.ZIndex = 1
	UITheme.applyCorner(stripeClip, headerCornerRadius(header))
	stripeClip.Parent = header

	local stripeImage: ImageLabel? = nil
	local stripeInfo = UiSkinAssets.get("HeaderStripe")
	if stripeInfo ~= nil then
		local stripe = Instance.new("ImageLabel")
		stripe.Name = "HeaderStripe"
		stripe.BackgroundTransparency = 1
		stripe.BorderSizePixel = 0
		stripe.Size = UDim2.fromScale(1, 1)
		stripe.Image = stripeInfo.image
		stripe.ScaleType = Enum.ScaleType.Tile
		stripe.TileSize = UDim2.fromOffset(64, 64)
		stripe.Active = false
		stripe.ZIndex = 2
		stripe.Parent = stripeClip
		stripeImage = stripe
	else
		UITheme.applyGlossOverlay(stripeClip, headerCornerRadius(header), 0.72)
	end

	local pattern: ImageLabel? = nil
	local patternInfo = UiSkinAssets.get("ModalPattern")
	if patternInfo ~= nil then
		local tile = Instance.new("ImageLabel")
		tile.Name = "ModalPattern"
		tile.BackgroundTransparency = 1
		tile.BorderSizePixel = 0
		tile.Size = UDim2.fromScale(1, 1)
		tile.Image = patternInfo.image
		tile.ScaleType = Enum.ScaleType.Tile
		tile.TileSize = UDim2.fromOffset(96, 96)
		tile.ImageTransparency = 0.94
		tile.Active = false
		tile.ZIndex = 1
		tile.Parent = window
		pattern = tile
	end

	local icon = Instance.new("ImageLabel")
	icon.Name = "HeaderIcon"
	icon.BackgroundTransparency = 1
	icon.BorderSizePixel = 0
	icon.Size = UDim2.fromOffset(HEADER_ICON_SIZE, HEADER_ICON_SIZE)
	icon.ScaleType = Enum.ScaleType.Fit
	icon.Active = false
	icon.Visible = false
	icon.ZIndex = 12
	icon.Parent = window

	local function applyShift(active: boolean)
		if active then
			for _, child in header:GetChildren() do
				if child:IsA("GuiObject") and shouldShiftHeaderChild(child) then
					if shifted[child] == nil then
						shifted[child] = child.Position
					end
					local origin = shifted[child]
					child.Position =
						UDim2.new(origin.X.Scale, origin.X.Offset + HEADER_ICON_SHIFT, origin.Y.Scale, origin.Y.Offset)
					if child.ZIndex < 3 then
						child.ZIndex = 3
					end
				end
			end
			return
		end
		for child, origin in shifted do
			if child.Parent ~= nil then
				child.Position = origin
			end
		end
		table.clear(shifted)
	end

	local function refreshIcon()
		if destroyed then
			return
		end
		local id = currentIconId
		local applied = false
		if type(id) == "number" and id == id and id > 0 then
			applied = HudIconUtil.applyIcon(icon, id)
		end
		icon.Visible = applied
		iconActive = applied
		if applied then
			clampHeaderIcon(icon, window, header)
		end
		applyShift(applied)
	end

	local function applyTheme(nextTheme: UIThemeTokens.ModalThemeKey)
		local palette = UIThemeTokens.getModalTheme(nextTheme)
		UITheme.applyHeaderTheme(header, nextTheme)
		local stripe = stripeImage
		if stripe ~= nil then
			stripe.ImageColor3 = UITheme.color(palette.stripeHex)
			stripe.ImageTransparency = palette.stripeTransparency
		end
	end

	applyTheme(themeKey)
	refreshIcon()

	table.insert(
		connections,
		window:GetPropertyChangedSignal("AbsolutePosition"):Connect(function()
			if iconActive then
				clampHeaderIcon(icon, window, header)
			end
		end)
	)
	table.insert(
		connections,
		window:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
			if iconActive then
				clampHeaderIcon(icon, window, header)
			end
		end)
	)
	table.insert(
		connections,
		header:GetPropertyChangedSignal("Size"):Connect(function()
			if iconActive then
				clampHeaderIcon(icon, window, header)
			end
		end)
	)
	table.insert(
		connections,
		header:GetPropertyChangedSignal("Position"):Connect(function()
			if iconActive then
				clampHeaderIcon(icon, window, header)
			end
		end)
	)

	return {
		setTheme = function(_self: ModalOverlayHandle, nextTheme: UIThemeTokens.ModalThemeKey)
			if destroyed then
				return
			end
			applyTheme(nextTheme)
		end,
		setIcon = function(_self: ModalOverlayHandle, nextIconId: number?)
			if destroyed then
				return
			end
			currentIconId = nextIconId
			refreshIcon()
		end,
		destroy = function(_self: ModalOverlayHandle)
			if destroyed then
				return
			end
			destroyed = true
			applyShift(false)
			for _, connection in connections do
				connection:Disconnect()
			end
			table.clear(connections)
			if stripeClip.Parent ~= nil then
				stripeClip:Destroy()
			end
			local tile = pattern
			if tile ~= nil and tile.Parent ~= nil then
				tile:Destroy()
			end
			if icon.Parent ~= nil then
				icon:Destroy()
			end
		end,
	}
end

function UITheme.applyModalOverlays(
	window: GuiObject,
	header: GuiObject,
	themeKey: UIThemeTokens.ModalThemeKey,
	iconId: number?
): ModalOverlayHandle
	return UITheme.attachModalChrome(window, header, themeKey, iconId)
end

return UITheme
