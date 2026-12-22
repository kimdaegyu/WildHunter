--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TableData = require(ReplicatedStorage.Core.TableData)
local Scale = require(ReplicatedStorage.Shared.Rules.BossScaleRules)
local Pen = require(ReplicatedStorage.Shared.Rules.PenWorldRules)
local BossVisual = {}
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
