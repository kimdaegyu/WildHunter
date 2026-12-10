--!strict
-- Stage-1 lobby whitebox. Clones ServerStorage.Prefabs.PlayerPlotTemplate when a Tripo
-- prefab is present (Stage-2); otherwise builds one anchored plot and clones it 12 times.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Localization = require(ReplicatedStorage.Core.Localization)
local LocalizationKeys = require(ReplicatedStorage.Core.LocalizationKeys)
local TableData = require(ReplicatedStorage.Core.TableData)
local LobbyLayoutRules = require(ReplicatedStorage.Shared.Rules.LobbyLayoutRules)
local SignboardUiRules = require(ReplicatedStorage.Shared.Rules.SignboardUiRules)

local LobbyWhiteboxAdapter = {}

export type LobbyBoot = {
	folder: Folder,
	maxPlayers: number,
}

local LOBBY_FOLDER_NAME = "WildHunterLobby"
local TEMPLATE_NAME = "PlayerPlotTemplate"
local PORTAL_NAME = "Lobby_DungeonPortal"

local WALL_HEIGHT = 6
local WALL_THICKNESS = 1
local PORTAL_SEGMENTS = 20
local PORTAL_RADIUS = 16

local PLAZA_COLOR = Color3.fromRGB(86, 92, 102)
local GROUND_COLOR = Color3.fromRGB(106, 138, 78)
local FENCE_COLOR = Color3.fromRGB(120, 86, 54)
local SIGN_COLOR = Color3.fromRGB(92, 64, 42)
local NEST_COLOR = Color3.fromRGB(214, 196, 150)
local DUMMY_COLOR = Color3.fromRGB(186, 150, 96)
local PORTAL_COLOR = Color3.fromRGB(88, 196, 255)
local PIT_COLOR = Color3.fromRGB(18, 24, 36)

local plotsBySlot: { [number]: Model } = {}

type PartSpec = {
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	parent: Instance,
	material: Enum.Material?,
	shape: Enum.PartType?,
	transparency: number?,
	canCollide: boolean?,
}

local function readConst(rows: { { [string]: string } }, key: string): number
	for _, row in rows do
		if row.Key == key then
			local value = tonumber(row.Value)
			if value == nil or value ~= value or value == math.huge or value == -math.huge then
				error("ConstDataSheet value is not finite: " .. key, 2)
			end
			return value
		end
	end
	error("ConstDataSheet missing key: " .. key, 2)
end

local function readConstOptional(rows: { { [string]: string } }, key: string, fallback: number): number
	for _, row in rows do
		if row.Key == key then
			local value = tonumber(row.Value)
			if value ~= nil and value == value and value ~= math.huge and value ~= -math.huge then
				return value
			end
		end
	end
	return fallback
end

local function makePart(spec: PartSpec): Part
	local part = Instance.new("Part")
	part.Name = spec.name
	part.Anchored = true
	part.Size = spec.size
	part.CFrame = spec.cframe
	part.Color = spec.color
	part.Material = spec.material or Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	if spec.shape ~= nil then
		part.Shape = spec.shape
	end
	part.Transparency = spec.transparency or 0
	part.CanCollide = if spec.canCollide == nil then true else spec.canCollide
	part.Parent = spec.parent
	return part
end

local function addAttachment(parent: BasePart, name: string, position: Vector3)
	local attachment = Instance.new("Attachment")
	attachment.Name = name
	attachment.Position = position
	attachment.Parent = parent
end

local function addLocalizedBillboard(
	parent: BasePart,
	name: string,
	key: string,
	studsOffset: Vector3,
	studSize: UDim2?
)
	local gui = Instance.new("BillboardGui")
	gui.Name = name
	gui.Size = studSize or UDim2.fromScale(7.5, 1.8)
	gui.StudsOffset = studsOffset
	gui.MaxDistance = 120
	gui.LightInfluence = 0
	gui.AlwaysOnTop = false

	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(255, 248, 230)
	label.TextStrokeTransparency = 0.4
	label.Text = Localization.getText(key)
	label:SetAttribute("LocKey", key)
	label.Parent = gui

	local constraint = Instance.new("UITextSizeConstraint")
	constraint.MaxTextSize = 36
	constraint.Parent = label

	gui.Parent = parent
end

local function addOwnerGuis(sign: BasePart)
	local surface = Instance.new("SurfaceGui")
	surface.Name = "OwnerSurface"
	surface.Face = Enum.NormalId.Front
	surface.CanvasSize = Vector2.new(320, 120)
	surface.Parent = sign

	local surfaceLabel = Instance.new("TextLabel")
	surfaceLabel.Name = "OwnerName"
	surfaceLabel.BackgroundTransparency = 0.35
	surfaceLabel.BackgroundColor3 = Color3.fromRGB(32, 24, 18)
	surfaceLabel.Size = UDim2.fromScale(1, 1)
	surfaceLabel.Font = Enum.Font.GothamBold
	surfaceLabel.TextScaled = true
	surfaceLabel.TextColor3 = Color3.fromRGB(255, 244, 220)
	surfaceLabel.Text = ""
	surfaceLabel.Parent = surface

	local billboard = Instance.new("BillboardGui")
	billboard.Name = "OwnerBillboard"
	billboard.Size = UDim2.fromScale(7.5, 1.6)
	billboard.StudsOffset = Vector3.new(0, 2.2, 0)
	billboard.MaxDistance = 80
	billboard.Parent = sign

	local billboardLabel = Instance.new("TextLabel")
	billboardLabel.Name = "OwnerName"
	billboardLabel.BackgroundTransparency = 1
	billboardLabel.Size = UDim2.fromScale(1, 1)
	billboardLabel.Font = Enum.Font.GothamBold
	billboardLabel.TextScaled = true
	billboardLabel.TextColor3 = Color3.fromRGB(255, 244, 220)
	billboardLabel.TextStrokeTransparency = 0.45
	billboardLabel.Text = ""
	billboardLabel.Parent = billboard

	local constraint = Instance.new("UITextSizeConstraint")
	constraint.MaxTextSize = 32
	constraint.Parent = billboardLabel
end

local function buildTrainingDummy(model: Model, dummyOffset: number)
	local dummy = Instance.new("Model")
	dummy.Name = "TrainingDummy"

	local root = makePart({
		name = "HumanoidRootPart",
		size = Vector3.new(2, 2, 1),
		cframe = CFrame.new(0, 3, -dummyOffset),
		color = DUMMY_COLOR,
		parent = dummy,
		transparency = 1,
		canCollide = false,
	})
	dummy.PrimaryPart = root
	addAttachment(root, "DummyAnchor", Vector3.new(0, 0, 0))

	makePart({
		name = "Post",
		size = Vector3.new(1.2, 1.6, 1.2),
		cframe = CFrame.new(0, 0.8, -dummyOffset),
		color = DUMMY_COLOR,
		material = Enum.Material.Wood,
		parent = dummy,
		canCollide = false,
	})
	makePart({
		name = "Body",
		size = Vector3.new(2.4, 3.2, 1.4),
		cframe = CFrame.new(0, 3.2, -dummyOffset),
		color = DUMMY_COLOR,
		material = Enum.Material.Wood,
		parent = dummy,
		canCollide = false,
	})
	local head = makePart({
		name = "Head",
		size = Vector3.new(1.6, 1.6, 1.6),
		cframe = CFrame.new(0, 5.4, -dummyOffset),
		color = DUMMY_COLOR,
		material = Enum.Material.Wood,
		shape = Enum.PartType.Ball,
		parent = dummy,
		canCollide = false,
	})
	addLocalizedBillboard(head, "DummyName", LocalizationKeys.Lobby_TrainingDummy_Name, Vector3.new(0, 1.6, 0))
	dummy.Parent = model
end

local function buildWhiteboxTemplate(
	config: LobbyLayoutRules.LobbyLayoutConfig,
	eggOffsets: { LobbyLayoutRules.Vec2 },
	autoRadius: number
): Model
	local model = Instance.new("Model")
	local side = config.plotSideLength
	local half = side / 2
	local thick = WALL_THICKNESS
	local height = WALL_HEIGHT
	local gateWidth = math.clamp(side * 0.28, 4, side * 0.5)
	local segment = (side - gateWidth) / 2
	local wallCenterY = height / 2
	local frontZ = -half + thick / 2
	local backZ = half - thick / 2
	local sideX = half - thick / 2
	local segmentCenterX = gateWidth / 2 + segment / 2

	local ground = makePart({
		name = "PlotGround",
		size = Vector3.new(side, 1, side),
		cframe = CFrame.new(0, -0.5, 0),
		color = GROUND_COLOR,
		material = Enum.Material.Grass,
		parent = model,
	})
	model.PrimaryPart = ground
	addAttachment(ground, "PenBoundsMin", Vector3.new(-half, 0.5, -half))
	addAttachment(ground, "PenBoundsMax", Vector3.new(half, 0.5, half))
	addAttachment(ground, "DummyAnchor", Vector3.new(0, 0.5, -config.dummyOffset))

	-- OwnerAvatarAnchor + OwnerAvatarBillboard (high above Pen center)
	local avatarAnchor = Instance.new("Attachment")
	avatarAnchor.Name = "OwnerAvatarAnchor"
	avatarAnchor.Position = Vector3.new(0, 16.5, 0)
	avatarAnchor.Parent = ground

	local avatarBillboard = Instance.new("BillboardGui")
	avatarBillboard.Name = "OwnerAvatarBillboard"
	avatarBillboard.Size = UDim2.fromScale(8.5, 10.5)
	avatarBillboard.MaxDistance = 180
	avatarBillboard.LightInfluence = 0
	avatarBillboard.AlwaysOnTop = false
	avatarBillboard.Enabled = false
	avatarBillboard.Parent = avatarAnchor

	local avatarCircle = Instance.new("Frame")
	avatarCircle.Name = "AvatarCircle"
	avatarCircle.AnchorPoint = Vector2.new(0.5, 0)
	avatarCircle.Position = UDim2.fromScale(0.5, 0)
	avatarCircle.Size = UDim2.fromScale(0.76, 0.76)
	avatarCircle.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
	avatarCircle.BorderSizePixel = 0
	avatarCircle.Parent = avatarBillboard

	local avatarAspect = Instance.new("UIAspectRatioConstraint")
	avatarAspect.AspectRatio = 1
	avatarAspect.Parent = avatarCircle

	local avatarCorner = Instance.new("UICorner")
	avatarCorner.CornerRadius = UDim.new(0.5, 0)
	avatarCorner.Parent = avatarCircle

	local avatarStroke = Instance.new("UIStroke")
	avatarStroke.Color = Color3.fromRGB(248, 250, 252)
	avatarStroke.Thickness = 3
	avatarStroke.Parent = avatarCircle

	local avatarImage = Instance.new("ImageLabel")
	avatarImage.Name = "AvatarImage"
	avatarImage.AnchorPoint = Vector2.new(0.5, 0.5)
	avatarImage.Position = UDim2.fromScale(0.5, 0.5)
	avatarImage.Size = UDim2.fromScale(0.92, 0.92)
	avatarImage.BackgroundTransparency = 1
	avatarImage.ScaleType = Enum.ScaleType.Fit
	avatarImage.Image = ""
	avatarImage.Parent = avatarCircle

	local imageCorner = Instance.new("UICorner")
	imageCorner.CornerRadius = UDim.new(0.5, 0)
	imageCorner.Parent = avatarImage

	local ownerName = Instance.new("TextLabel")
	ownerName.Name = "OwnerName"
	ownerName.AnchorPoint = Vector2.new(0.5, 1)
	ownerName.Position = UDim2.fromScale(0.5, 1)
	ownerName.Size = UDim2.fromScale(1, 0.22)
	ownerName.BackgroundTransparency = 1
	ownerName.Font = Enum.Font.GothamBlack
	ownerName.TextColor3 = Color3.fromRGB(248, 250, 252)
	ownerName.TextStrokeColor3 = Color3.fromRGB(9, 13, 22)
	ownerName.TextStrokeTransparency = 0
	ownerName.TextScaled = true
	ownerName.AutoLocalize = false
	ownerName.Text = ""
	ownerName.Parent = avatarBillboard

	local nameConstraint = Instance.new("UITextSizeConstraint")
	nameConstraint.MaxTextSize = 36
	nameConstraint.Parent = ownerName

	local function addFence(name: string, size: Vector3, cframe: CFrame): Part
		return makePart({
			name = name,
			size = size,
			cframe = cframe,
			color = FENCE_COLOR,
			material = Enum.Material.Wood,
			parent = model,
		})
	end

	addFence("FenceBack", Vector3.new(side, height, thick), CFrame.new(0, wallCenterY, backZ))
	addFence("FenceLeft", Vector3.new(thick, height, side), CFrame.new(-sideX, wallCenterY, 0))
	addFence("FenceRight", Vector3.new(thick, height, side), CFrame.new(sideX, wallCenterY, 0))
	addFence("FenceFrontLeft", Vector3.new(segment, height, thick), CFrame.new(-segmentCenterX, wallCenterY, frontZ))
	addFence("FenceFrontRight", Vector3.new(segment, height, thick), CFrame.new(segmentCenterX, wallCenterY, frontZ))
	addFence("FenceLintel", Vector3.new(gateWidth, 1.4, thick), CFrame.new(0, height - 0.7, frontZ))

	-- PenUpgradeSign (mounted on front face of FenceFrontLeft)
	local penSign = makePart({
		name = "PenUpgradeSign",
		size = Vector3.new(6.8, 4.2, 0.5),
		cframe = CFrame.new(-(gateWidth / 2 + 4.2), 3.2, frontZ - thick / 2 - 0.35),
		color = Color3.fromRGB(20, 27, 45),
		material = Enum.Material.SmoothPlastic,
		parent = model,
		canCollide = false,
	})
	addAttachment(penSign, "PenUpgradeSign", Vector3.new(0, 0, 0))

	-- DummyUpgradePost + DummyUpgradeSign (6.8 studs to -X of TrainingDummy)
	makePart({
		name = "DummyUpgradePost",
		size = Vector3.new(0.7, 2.2, 0.7),
		cframe = CFrame.new(-6.8, 1.1, -config.dummyOffset),
		color = SIGN_COLOR,
		material = Enum.Material.Wood,
		parent = model,
		canCollide = false,
	})

	local dummySign = makePart({
		name = "DummyUpgradeSign",
		size = Vector3.new(5.8, 3.6, 0.5),
		cframe = CFrame.new(-6.8, 3.6, -config.dummyOffset),
		color = Color3.fromRGB(20, 27, 45),
		material = Enum.Material.SmoothPlastic,
		parent = model,
		canCollide = false,
	})
	addAttachment(dummySign, "DummyUpgradeSign", Vector3.new(0, 0, 0))

	-- DummyAutoRing (5-stud circular zone around TrainingDummy)
	makePart({
		name = "DummyAutoRing",
		size = Vector3.new(0.12, autoRadius * 2, autoRadius * 2),
		cframe = CFrame.new(0, 0.08, -config.dummyOffset) * CFrame.Angles(0, 0, math.rad(90)),
		color = Color3.fromRGB(6, 182, 212),
		material = Enum.Material.Neon,
		parent = model,
		shape = Enum.PartType.Cylinder,
		transparency = 0.72,
		canCollide = false,
	})

	for index, offset in eggOffsets do
		local pad = makePart({
			name = "EggSlot_" .. tostring(index),
			size = Vector3.new(4, 0.35, 4),
			cframe = CFrame.new(offset.x, 0.175, offset.z),
			color = NEST_COLOR,
			material = Enum.Material.Fabric,
			parent = model,
			canCollide = false,
		})
		addAttachment(pad, "EggSlot_" .. tostring(index), Vector3.new(0, 0.2, 0))
	end

	local sign = makePart({
		name = "OwnerSign",
		size = Vector3.new(math.min(gateWidth + 2, side * 0.6), 2.2, thick),
		cframe = CFrame.new(0, height + 1.1, frontZ),
		color = SIGN_COLOR,
		material = Enum.Material.Wood,
		parent = model,
		canCollide = false,
	})
	addAttachment(sign, "OwnerSign", Vector3.new(0, 0, 0))
	addOwnerGuis(sign)
	buildTrainingDummy(model, config.dummyOffset)

	model.WorldPivot = CFrame.new(0, 0, 0)
	return model
end

local function buildPlaza(folder: Folder, config: LobbyLayoutRules.LobbyLayoutConfig)
	local groundY = config.groundY or 0
	-- Reach the outer plot edge so a blank baseplate has no floor gap around the plaza.
	local radius = config.plotCenterDist + config.plotSideLength
	makePart({
		name = "Lobby_Plaza",
		size = Vector3.new(1, radius * 2, radius * 2),
		cframe = CFrame.new(0, groundY - 0.5, 0) * CFrame.Angles(0, 0, math.rad(90)),
		color = PLAZA_COLOR,
		material = Enum.Material.Slate,
		shape = Enum.PartType.Cylinder,
		parent = folder,
	})
end

local function buildPortal(folder: Folder, groundY: number)
	local portal = Instance.new("Model")
	portal.Name = PORTAL_NAME

	local pit = makePart({
		name = "PortalPit",
		size = Vector3.new(0.35, PORTAL_RADIUS * 2.2, PORTAL_RADIUS * 2.2),
		cframe = CFrame.new(0, groundY + 0.2, 0) * CFrame.Angles(0, 0, math.rad(90)),
		color = PIT_COLOR,
		material = Enum.Material.Slate,
		shape = Enum.PartType.Cylinder,
		parent = portal,
		canCollide = false,
	})

	local chord = 2 * PORTAL_RADIUS * math.sin(math.pi / PORTAL_SEGMENTS)
	for index = 1, PORTAL_SEGMENTS do
		local angle = (index - 1) * (2 * math.pi / PORTAL_SEGMENTS)
		local position = Vector3.new(math.cos(angle) * PORTAL_RADIUS, groundY + 1.2, math.sin(angle) * PORTAL_RADIUS)
		makePart({
			name = "RingSegment",
			size = Vector3.new(chord * 1.08, 2.2, 1.8),
			cframe = CFrame.lookAt(position, Vector3.new(0, position.Y, 0)),
			color = PORTAL_COLOR,
			material = Enum.Material.Neon,
			parent = portal,
			canCollide = false,
		})
	end

	local light = Instance.new("PointLight")
	light.Color = PORTAL_COLOR
	light.Range = 28
	light.Brightness = 2
	light.Parent = pit
	addLocalizedBillboard(
		pit,
		"PortalName",
		LocalizationKeys.Lobby_DungeonPortal_Name,
		Vector3.new(0, 6, 0),
		UDim2.fromScale(12, 2.6)
	)

	portal.Parent = folder
end

local function ensureFolder(parent: Instance, name: string): Instance
	local existing = parent:FindFirstChild(name)
	if existing == nil then
		local folder = Instance.new("Folder")
		folder.Name = name
		folder.Parent = parent
		return folder
	end
	return existing
end

local function ensureLobbyFolder(): Folder
	local existing = Workspace:FindFirstChild(LOBBY_FOLDER_NAME)
	if existing ~= nil and existing:IsA("Folder") then
		existing:ClearAllChildren()
		return existing
	end
	if existing ~= nil then
		existing:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = LOBBY_FOLDER_NAME
	folder.Parent = Workspace
	return folder
end

local function placePlot(template: Model, folder: Folder, plot: LobbyLayoutRules.PlotTransform, autoRadius: number)
	local clone = template:Clone()
	clone.Name = string.format("Plot_%02d", plot.slotIndex)
	clone:SetAttribute("SlotIndex", plot.slotIndex)
	clone:SetAttribute("OwnerUserId", 0)
	clone:SetAttribute("DummyAutoRadius", autoRadius)
	clone.Parent = folder

	local center = plot.plotCenter
	local position = Vector3.new(center.x, center.y, center.z)
	local lookTarget = Vector3.new(0, center.y, 0)
	if (position - lookTarget).Magnitude < 1e-3 then
		clone:PivotTo(CFrame.new(position))
	else
		clone:PivotTo(CFrame.lookAt(position, lookTarget))
	end
	plotsBySlot[plot.slotIndex] = clone
end

local function findOwnerSign(plot: Model): BasePart?
	for _, descendant in plot:GetDescendants() do
		if descendant.Name == "OwnerSign" and descendant:IsA("BasePart") then
			return descendant
		end
	end
	return nil
end

function LobbyWhiteboxAdapter.init(): LobbyBoot
	table.clear(plotsBySlot)

	local rows = TableData.rows("ConstDataSheet")
	local config: LobbyLayoutRules.LobbyLayoutConfig = {
		maxPlayers = readConst(rows, "LobbyMaxPlayers"),
		plotCenterDist = readConst(rows, "LobbyPlotCenterDist"),
		plotSideLength = readConst(rows, "LobbyPlotSideLength"),
		dummyOffset = readConst(rows, "LobbyPlotDummyOffset"),
		groundY = 0,
	}
	local autoRadius = readConstOptional(rows, "DummyAutoRadiusStuds", 5)
	local plots = LobbyLayoutRules.computeAllPlots(config)
	local folder = ensureLobbyFolder()
	buildPlaza(folder, config)
	buildPortal(folder, config.groundY or 0)

	local prefabs = ensureFolder(ServerStorage, "Prefabs")
	local existingTemplate = prefabs:FindFirstChild(TEMPLATE_NAME)
	local template: Model
	if existingTemplate ~= nil and existingTemplate:IsA("Model") then
		template = existingTemplate
	else
		local eggOffsets = if plots[1] ~= nil then plots[1].eggLocalOffsets else {}
		template = buildWhiteboxTemplate(config, eggOffsets, autoRadius)
		template.Name = TEMPLATE_NAME
		template.Parent = prefabs
	end

	for _, plot in plots do
		placePlot(template, folder, plot, autoRadius)
	end
	folder:SetAttribute("LobbyMaxPlayers", config.maxPlayers)

	return {
		folder = folder,
		maxPlayers = config.maxPlayers,
	}
end

function LobbyWhiteboxAdapter.setPlotOwner(slotIndex: number, userId: number?, displayName: string?)
	local plot = plotsBySlot[slotIndex]
	if plot == nil then
		return
	end

	local ownerId = if userId ~= nil then userId else 0
	plot:SetAttribute("OwnerUserId", ownerId)
	plot:SetAttribute("OwnerDisplayName", if ownerId ~= 0 and displayName ~= nil then displayName else "")

	-- Update OwnerSign
	local labelText = if ownerId ~= 0 and displayName ~= nil then displayName else ""
	local sign = findOwnerSign(plot)
	if sign ~= nil then
		for _, descendant in sign:GetDescendants() do
			if descendant:IsA("TextLabel") and descendant.Name == "OwnerName" then
				descendant.Text = labelText
			end
		end
	end

	-- Update OwnerAvatarBillboard
	local ground = plot:FindFirstChild("PlotGround")
	if ground == nil then
		return
	end
	local anchor = ground:FindFirstChild("OwnerAvatarAnchor")
	if anchor == nil then
		return
	end
	local billboard = anchor:FindFirstChild("OwnerAvatarBillboard")
	if billboard == nil or not billboard:IsA("BillboardGui") then
		return
	end

	if ownerId > 0 then
		billboard.Enabled = true
		local circle = billboard:FindFirstChild("AvatarCircle")
		if circle ~= nil then
			local image = circle:FindFirstChild("AvatarImage")
			if image ~= nil and image:IsA("ImageLabel") then
				image.Image = SignboardUiRules.formatAvatarHeadshotUri(ownerId)
			end
		end
		local nameLabel = billboard:FindFirstChild("OwnerName")
		if nameLabel ~= nil and nameLabel:IsA("TextLabel") then
			nameLabel.Text = labelText
		end
	else
		billboard.Enabled = false
		local circle = billboard:FindFirstChild("AvatarCircle")
		if circle ~= nil then
			local image = circle:FindFirstChild("AvatarImage")
			if image ~= nil and image:IsA("ImageLabel") then
				image.Image = ""
			end
		end
		local nameLabel = billboard:FindFirstChild("OwnerName")
		if nameLabel ~= nil and nameLabel:IsA("TextLabel") then
			nameLabel.Text = ""
		end
	end
end

function LobbyWhiteboxAdapter.getPlot(slotIndex: number): Model?
	return plotsBySlot[slotIndex]
end

return LobbyWhiteboxAdapter
