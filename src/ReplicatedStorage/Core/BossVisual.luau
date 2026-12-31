--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TableData = require(ReplicatedStorage.Core.TableData)
local Scale = require(ReplicatedStorage.Shared.Rules.BossScaleRules)
local GradeVisual = require(ReplicatedStorage.Shared.Rules.CompanionGradeVisualRules)
local Pen = require(ReplicatedStorage.Shared.Rules.PenWorldRules)
local BossVisual = {}
local GEAR_FOLDER_NAME = "GymGradeGear"
local function index(sheet: string, key: string): { [string]: any }
	local rows = {}
	for _, row in TableData.rows(sheet .. "DataSheet") do
		rows[tostring(row[key])] = row
	end
	return rows
end
local grades = index("Grade", "Id")
local species = index("Monster", "PrefabName")
local floors = index("Dungeon", "Floor")
local constants = index("Const", "Key")
local parts = index("BossPart", "MonsterId")
local function toColor3(c: GradeVisual.RgbColor): Color3
	return Color3.fromRGB(c.r, c.g, c.b)
end

local function findBone(model: Model, shortName: string): Bone?
	local mixamo = model:FindFirstChild("mixamorig:" .. shortName, true)
	if mixamo ~= nil and mixamo:IsA("Bone") then
		return mixamo
	end
	local plain = model:FindFirstChild(shortName, true)
	if plain ~= nil and plain:IsA("Bone") then
		return plain
	end
	return nil
end

local function findGearTemplate(prefabName: string): Model?
	if prefabName == "" then
		return nil
	end
	local prefabs = ReplicatedStorage:FindFirstChild("Prefabs")
	local gearFolder = if prefabs ~= nil then prefabs:FindFirstChild("GymGear") else nil
	local found = if gearFolder ~= nil then gearFolder:FindFirstChild(prefabName) else nil
	if found ~= nil and found:IsA("Model") then
		return found
	end
	return nil
end

local function configureGearPart(part: BasePart)
	part.Anchored = true
	part.Massless = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
end

type GearMount = { rig: Model, bone: Bone, offset: CFrame }

local function mountGear(folder: Folder, rig: Model, bone: Bone, mounts: { GearMount })
	for _, part in rig:GetDescendants() do
		if part:IsA("BasePart") then
			configureGearPart(part)
		end
	end
	local offset = bone.WorldCFrame:ToObjectSpace(rig:GetPivot())
	table.insert(mounts, { rig = rig, bone = bone, offset = offset })
	rig.Parent = folder
end

-- The Pen pivots the whole character after physics. Follow the rendered skeleton
-- once per accessory, including root-motion corrections and hatch scale changes.
local function followGear(model: Model, folder: Folder, mounts: { GearMount })
	local initialScale = model:GetScale()
	local function sync()
		local ratio = model:GetScale() / initialScale
		for _, mount in mounts do
			if mount.bone.Parent and mount.rig.Parent then
				local offset = mount.offset
				local target = mount.bone.TransformedWorldCFrame * (offset.Rotation + offset.Position * ratio)
				if not mount.rig:GetPivot():FuzzyEq(target, 0.00001) then
					mount.rig:PivotTo(target)
				end
			end
		end
	end
	sync()
	local run = game:GetService("RunService")
	if run:IsClient() and #mounts > 0 then
		local connection = run.PreRender:Connect(sync)
		folder.Destroying:Once(function()
			connection:Disconnect()
		end)
	end
end

local function tintGearRole(part: BasePart, role: string, spec: GradeVisual.GearSpec, isWrist: boolean)
	if role == "Strap" then
		part.Color = toColor3(if isWrist then spec.wristbandColor else spec.beltStrapColor)
	elseif role == "Stripe" then
		part.Color = toColor3(spec.wristbandStripeColor)
	elseif role == "Buckle" or role == "SidePlate" or role == "Trim" then
		part.Color = toColor3(spec.beltBuckleColor)
		part.Material = Enum.Material.Metal
	elseif role == "Gem" then
		part.Color = toColor3(spec.beltGemColor)
		part.Material = if spec.hasMythicTrim then Enum.Material.Neon else Enum.Material.Metal
	end
end

local function inferGearRole(part: BasePart): string
	local attr = part:GetAttribute("GearRole")
	if type(attr) == "string" and attr ~= "" then
		return attr
	end
	local lower = string.lower(part.Name)
	if string.find(lower, "stripe", 1, true) then
		return "Stripe"
	elseif string.find(lower, "gem", 1, true) or string.find(lower, "core", 1, true) then
		return "Gem"
	elseif string.find(lower, "side", 1, true) then
		return "SidePlate"
	elseif string.find(lower, "buckle", 1, true) or string.find(lower, "plate", 1, true) then
		return "Buckle"
	elseif string.find(lower, "trim", 1, true) then
		return "Trim"
	end
	return "Strap"
end

local function buildFallbackWristband(
	name: string,
	cf: CFrame,
	bandLen: number,
	bandDia: number,
	spec: GradeVisual.GearSpec
): Model
	local rig = Instance.new("Model")
	rig.Name = name
	local main = Instance.new("Part")
	main.Name = "Strap"
	main.Shape = Enum.PartType.Cylinder
	main.Size = Vector3.new(bandLen, bandDia, bandDia)
	main.CFrame = cf
	main.Material = Enum.Material.Fabric
	main.Color = toColor3(spec.wristbandColor)
	main:SetAttribute("GearRole", "Strap")
	main.Parent = rig

	local stripeDia = bandDia * 1.04
	local stripeWidth = math.max(0.05, bandLen * 0.16)
	for _, sign in { -1, 1 } do
		local stripe = Instance.new("Part")
		stripe.Name = if sign < 0 then "StripeL" else "StripeR"
		stripe.Shape = Enum.PartType.Cylinder
		stripe.Size = Vector3.new(stripeWidth, stripeDia, stripeDia)
		stripe.CFrame = cf * CFrame.new(sign * bandLen * 0.3, 0, 0)
		stripe.Material = if spec.gradeId >= 4 then Enum.Material.Metal else Enum.Material.SmoothPlastic
		stripe.Color = toColor3(spec.wristbandStripeColor)
		stripe:SetAttribute("GearRole", "Stripe")
		stripe.Parent = rig
	end
	rig.PrimaryPart = main
	return rig
end

local function buildFallbackBelt(
	name: string,
	cf: CFrame,
	width: number,
	height: number,
	depth: number,
	spec: GradeVisual.GearSpec
): Model
	local rig = Instance.new("Model")
	rig.Name = name
	local rx = width * 0.5
	local rz = depth * 0.5
	local thickness = math.max(0.18, math.min(width, depth) * 0.09)
	local segCount = 12
	local segWidth = (2 * math.pi * math.max(rx, rz)) / segCount * 1.12
	local primary: Part? = nil

	for i = 1, segCount do
		local angle = ((i - 1) / segCount) * math.pi * 2
		local cosA = math.cos(angle)
		local sinA = math.sin(angle)
		local localPos = Vector3.new(sinA * rx, 0, -cosA * rz)
		local outward = Vector3.new(sinA / math.max(rx, 0.1), 0, -cosA / math.max(rz, 0.1)).Unit
		-- Powerlifting belt is taller along the lower back (+Z, cosA < 0); Champion belt stays bold all around.
		local backBoost = if spec.beltStyle == "Powerlifting" and cosA < 0 then 1 + -cosA * 0.45 else 1
		local seg = Instance.new("Part")
		seg.Name = "Strap_" .. tostring(i)
		seg.Size = Vector3.new(segWidth, height * backBoost, thickness)
		seg.CFrame = cf * CFrame.lookAt(localPos, localPos + outward)
		seg.Material = Enum.Material.SmoothPlastic
		seg.Color = toColor3(spec.beltStrapColor)
		seg:SetAttribute("GearRole", "Strap")
		seg.Parent = rig
		if primary == nil then
			primary = seg
		end
	end

	local frontZ = -(rz + thickness * 0.55)
	if spec.beltStyle == "Powerlifting" then
		local buckle = Instance.new("Part")
		buckle.Name = "Buckle"
		buckle.Size = Vector3.new(width * 0.28, height * 1.12, thickness * 1.15)
		buckle.CFrame = cf * CFrame.new(0, 0, frontZ)
		buckle.Material = Enum.Material.Metal
		buckle.Color = toColor3(spec.beltBuckleColor)
		buckle:SetAttribute("GearRole", "Buckle")
		buckle.Parent = rig

		local trim = Instance.new("Part")
		trim.Name = "Trim"
		trim.Size = Vector3.new(width * 0.18, height * 0.62, thickness * 1.35)
		trim.CFrame = cf * CFrame.new(0, 0, frontZ - thickness * 0.12)
		trim.Material = Enum.Material.SmoothPlastic
		trim.Color = toColor3(spec.beltGemColor)
		trim:SetAttribute("GearRole", "Gem")
		trim.Parent = rig
	else
		-- Champion belt: sculpted center shield plate + central gem + left/right side medallions.
		local centerPlate = Instance.new("Part")
		centerPlate.Name = "Buckle"
		centerPlate.Size = Vector3.new(width * 0.42, height * 1.55, thickness * 1.3)
		centerPlate.CFrame = cf * CFrame.new(0, 0, frontZ - thickness * 0.15)
		centerPlate.Material = Enum.Material.Metal
		centerPlate.Color = toColor3(spec.beltBuckleColor)
		centerPlate:SetAttribute("GearRole", "Buckle")
		centerPlate.Parent = rig

		local gem = Instance.new("Part")
		gem.Name = "Gem"
		gem.Shape = Enum.PartType.Ball
		local gemDia = math.max(0.28, height * 0.62)
		gem.Size = Vector3.new(gemDia, gemDia, thickness * 1.1)
		gem.CFrame = cf * CFrame.new(0, 0, frontZ - thickness * 0.72)
		gem.Material = if spec.hasMythicTrim then Enum.Material.Neon else Enum.Material.Metal
		gem.Color = toColor3(spec.beltGemColor)
		gem:SetAttribute("GearRole", "Gem")
		gem.Parent = rig

		for _, side in { -1, 1 } do
			local ang = side * math.rad(38)
			local sPos =
				Vector3.new(math.sin(ang) * (rx + thickness * 0.45), 0, -math.cos(ang) * (rz + thickness * 0.45))
			local sOut = Vector3.new(math.sin(ang), 0, -math.cos(ang)).Unit
			local sidePlate = Instance.new("Part")
			sidePlate.Name = if side < 0 then "SidePlateL" else "SidePlateR"
			sidePlate.Size = Vector3.new(width * 0.22, height * 1.15, thickness * 1.1)
			sidePlate.CFrame = cf * CFrame.lookAt(sPos, sPos + sOut)
			sidePlate.Material = Enum.Material.Metal
			sidePlate.Color = toColor3(spec.beltBuckleColor)
			sidePlate:SetAttribute("GearRole", "SidePlate")
			sidePlate.Parent = rig
		end
	end

	rig.PrimaryPart = primary
	return rig
end

local function resolveGearFit(model: Model, prefabName: string?): GradeVisual.SpeciesGearFit
	local name = prefabName
	if type(name) ~= "string" or name == "" then
		local attr = model:GetAttribute("PrefabName")
		name = if type(attr) == "string" then attr else nil
	end
	return GradeVisual.getSpeciesGearFit(name)
end

local function attachPrefabOrFallbackWristband(
	folder: Folder,
	mounts: { GearMount },
	sideName: string,
	foreArm: Bone,
	hand: Bone,
	spec: GradeVisual.GearSpec,
	fit: GradeVisual.SpeciesGearFit
)
	local p0 = foreArm.WorldPosition
	local p1 = hand.WorldPosition
	local delta = p1 - p0
	local len = delta.Magnitude
	if len < 1e-6 then
		return
	end
	local bandLen, bandDia = GradeVisual.computeWristbandSize(len, fit.wristScaleMult)
	local xAxis = delta.Unit
	local upRef = if math.abs(xAxis:Dot(Vector3.yAxis)) > 0.92 then Vector3.zAxis else Vector3.yAxis
	local zAxis = xAxis:Cross(upRef).Unit
	local yAxis = zAxis:Cross(xAxis).Unit
	local wristPos = p0:Lerp(p1, 0.72)
	local cf = CFrame.fromMatrix(wristPos, xAxis, yAxis, zAxis)

	local rig: Model
	local template = findGearTemplate(spec.wristbandPrefabName)
	if template ~= nil then
		rig = template:Clone()
		rig.Name = "Wristband_" .. sideName
		-- Canonical cuff parts are X-aligned. Stretch the radius independently
		-- so a muscular wrist does not push the cuff over the hand.
		local origin = rig:GetPivot()
		local dimensions = Vector3.new(bandLen, bandDia, bandDia)
		for _, desc in rig:GetDescendants() do
			if desc:IsA("BasePart") and desc.Transparency < 1 then
				local rel = origin:ToObjectSpace(desc.CFrame)
				desc.Size *= dimensions
				desc.CFrame = origin * (rel.Rotation + rel.Position * dimensions)
				tintGearRole(desc, inferGearRole(desc), spec, true)
			end
		end
		rig:PivotTo(cf)
	else
		rig = buildFallbackWristband("Wristband_" .. sideName, cf, bandLen, bandDia, spec)
	end

	mountGear(folder, rig, foreArm, mounts)
end

local function attachPrefabOrFallbackBelt(
	folder: Folder,
	mounts: { GearMount },
	model: Model,
	hips: Bone,
	spec: GradeVisual.GearSpec,
	fit: GradeVisual.SpeciesGearFit
)
	local spine = findBone(model, "Spine")
	local hipPos = hips.WorldPosition
	local hipToSpine = if spine ~= nil then (spine.WorldPosition - hipPos).Magnitude else 1.0
	-- Use only the skinned body. Gear, tails and animated props change model bounds.
	local body = hips:FindFirstAncestorWhichIsA("BasePart")
	local bodyW = if body then body.Size.X else hipToSpine * 6
	local bodyD = if body then body.Size.Z else hipToSpine * 3.5
	local beltW, beltH, beltD = GradeVisual.computeBeltSize(hipToSpine, bodyW, bodyD)
	local forward = beltW * fit.beltForwardRatio
	beltW *= fit.beltScaleMult
	beltH *= fit.beltScaleMult
	beltD *= fit.beltScaleMult

	local rotation = if body then body.CFrame.Rotation else model:GetPivot().Rotation
	local waistPos = if spine ~= nil
		then hipPos:Lerp(spine.WorldPosition, fit.beltYOffsetRatio)
		else hipPos + rotation.UpVector * (beltH * 0.2)
	local cf = (rotation + waistPos) * CFrame.new(0, 0, -forward)

	local rig: Model
	local template = findGearTemplate(spec.beltPrefabName)
	if template ~= nil then
		rig = template:Clone()
		rig.Name = "Belt_" .. spec.beltStyle
		pcall(function()
			-- Canonical belt templates have reference width = 4.0 studs.
			rig:ScaleTo(rig:GetScale() * (beltW / 4.0))
		end)
		rig:PivotTo(cf)
		for _, desc in rig:GetDescendants() do
			if desc:IsA("BasePart") and desc.Transparency < 1 then
				tintGearRole(desc, inferGearRole(desc), spec, false)
			end
		end
	else
		rig = buildFallbackBelt("Belt_" .. spec.beltStyle, cf, beltW, beltH, beltD, spec)
	end

	mountGear(folder, rig, hips, mounts)
end

function BossVisual.applyPenGear(model: Model, grade: number, prefabName: string?)
	local existing = model:FindFirstChild(GEAR_FOLDER_NAME)
	if existing ~= nil then
		existing:Destroy()
	end
	local spec = GradeVisual.getGearSpec(grade)
	if not spec.hasWristbands and not spec.hasBelt then
		return
	end
	local fit = resolveGearFit(model, prefabName)
	local mounts: { GearMount } = {}
	local folder = Instance.new("Folder")
	folder.Name = GEAR_FOLDER_NAME
	folder.Parent = model

	if spec.hasWristbands then
		local lFore = findBone(model, "LeftForeArm")
		local lHand = findBone(model, "LeftHand")
		if lFore ~= nil and lHand ~= nil then
			attachPrefabOrFallbackWristband(folder, mounts, "L", lFore, lHand, spec, fit)
		end
		local rFore = findBone(model, "RightForeArm")
		local rHand = findBone(model, "RightHand")
		if rFore ~= nil and rHand ~= nil then
			attachPrefabOrFallbackWristband(folder, mounts, "R", rFore, rHand, spec, fit)
		end
	end
	if spec.hasBelt then
		local hips = findBone(model, "Hips")
		if hips ~= nil then
			attachPrefabOrFallbackBelt(folder, mounts, model, hips, spec, fit)
		end
	end
	followGear(model, folder, mounts)
end

function BossVisual.applyPen(model: Model, prefab: string, grade: number)
	local row = species[prefab]
	if not row or row.IsBoss ~= "TRUE" then
		return
	end
	for _, obj in model:GetDescendants() do
		if obj:IsA("BasePart") and Pen.shouldStripPenBossPart(obj.Name, obj:GetAttribute("BreakPartId")) then
			obj:Destroy()
		end
	end
	local mult = Scale.pen(true, (grades[tostring(grade)] or {}).PenBossScale, row.PenBodyScale)
	model:ScaleTo(model:GetScale() * mult)
	model:SetAttribute("BossScale", mult)
	-- Temporarily disabled: grade fitness accessories (wristbands/belts) kept in codebase for later polish.
	-- BossVisual.applyPenGear(model, grade, prefab)
end
function BossVisual.applyArena(model: Model, floor: number, tutorial: boolean, monster: number)
	local mult = Scale.factor(
		if tutorial then (constants.TutorialBossScale or {}).Value else (floors[tostring(floor)] or {}).BossScale
	)
	model:ScaleTo(model:GetScale() * mult)
	model:SetAttribute("BossScale", mult)
	local spec = parts[tostring(monster)]
	if spec then
		-- Imported prefabs already provide the socket and the reference puff diameter.
		local socket = model:FindFirstChild("Tail", true)
		local hips = model:FindFirstChild("mixamorig:Hips", true) or model:FindFirstChild("Hips", true)
		local library = game:GetService("ServerStorage").Prefabs:FindFirstChild("GymTails")
		local shape = library and library:FindFirstChild(spec.TailType or "Round")
		if socket and socket:IsA("BasePart") and hips and hips:IsA("Bone") and shape and shape:IsA("Model") then
			local rig = shape:Clone()
			rig:ScaleTo(socket.Size.X / 4 * Scale.factor(spec.TailScale))
			rig:PivotTo(CFrame.new(socket.Position))
			for _, segment in rig:GetChildren() do
				if segment:IsA("BasePart") then
					local att = Instance.new("Attachment")
					att.Name = "TailAttachment"
					att.CFrame = segment.CFrame:ToObjectSpace(hips.WorldCFrame)
					att.Parent = segment
					local joint = Instance.new("RigidConstraint")
					joint.Attachment0 = hips
					joint.Attachment1 = att
					joint.Parent = segment
				end
			end
			for _, joint in model:GetDescendants() do
				if
					joint:IsA("RigidConstraint")
					and (
						(joint.Attachment1 and joint.Attachment1.Parent == socket)
						or (joint.Attachment0 and joint.Attachment0.Parent == socket)
					)
				then
					joint:Destroy()
				end
			end
			socket:Destroy()
			rig.Parent = model
		end
		for _, part in model:GetDescendants() do
			if part:IsA("BasePart") and Pen.shouldStripPenBossPart(part.Name, part:GetAttribute("BreakPartId")) then
				local hex = if part:GetAttribute("TailAccent") then spec.TailAccentColorHex else spec.TailColorHex
				if hex and string.match(hex, "^#%x%x%x%x%x%x$") then
					part.Color = Color3.fromHex(hex)
				end
				if not shape then
					part.Size *= Scale.factor(spec.TailScale)
				end
			end
		end
	end
end
return BossVisual
