--!strict
-- Studio Command Bar Utility: Strip XZ root motion ("In Place" bake) from selected Mixamo KeyframeSequences.
-- Preserves Position.Y (jump/vertical bounce) and full 3D Rotation so server MoveDist controls horizontal travel
-- with zero visual snap-back or hitbox drift.
--
-- Usage in Roblox Studio:
--   1. Import Mixamo .fbx onto an actual HumanoidRigDescription boss rig (e.g., Stage2/Boss).
--   2. Select one or more KeyframeSequence instances (or a Folder/Model containing them) in Explorer.
--   3. Paste & run this script in the Studio Command Bar before publishing with HasARD = true.

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local Selection = game:GetService("Selection")

local ROOT_POSE_NAMES: { [string]: boolean } = {
	LowerTorso = true,
	Hips = true,
	["mixamorig:Hips"] = true,
	HumanoidRootPart = true,
	Root = true,
}

local function collectKeyframeSequences(): { KeyframeSequence }
	local seen: { [Instance]: boolean } = {}
	local out: { KeyframeSequence } = {}
	local function scan(inst: Instance?)
		if inst == nil then
			return
		end
		if inst:IsA("KeyframeSequence") then
			if not seen[inst] then
				seen[inst] = true
				table.insert(out, inst)
			end
		elseif inst:IsA("ObjectValue") and inst.Value ~= nil then
			scan(inst.Value)
		else
			for _, desc in ipairs(inst:GetDescendants()) do
				if desc:IsA("KeyframeSequence") and not seen[desc] then
					seen[desc] = true
					table.insert(out, desc)
				elseif desc:IsA("ObjectValue") and desc.Value ~= nil then
					scan(desc.Value)
				end
			end
		end
	end
	for _, inst in ipairs(Selection:Get()) do
		scan(inst)
	end
	return out
end

local function findRootPose(keyframe: Keyframe): Pose?
	-- Prefer direct/shallow pelvis/root pose (LowerTorso / mixamorig:Hips / Hips) over HumanoidRootPart if nested.
	local fallbackHrp: Pose? = nil
	for _, desc in ipairs(keyframe:GetDescendants()) do
		if desc:IsA("Pose") and ROOT_POSE_NAMES[desc.Name] then
			if desc.Name == "HumanoidRootPart" or desc.Name == "Root" then
				if fallbackHrp == nil then
					fallbackHrp = desc
				end
			else
				return desc
			end
		end
	end
	return fallbackHrp
end

local function bakeSequenceInPlace(kfs: KeyframeSequence): (number, number)
	local keyframes = kfs:GetKeyframes()
	table.sort(keyframes, function(a: Keyframe, b: Keyframe)
		return a.Time < b.Time
	end)
	local baseX: number? = nil
	local baseZ: number? = nil
	local touched = 0
	local maxRemovedDist = 0

	for _, kf in ipairs(keyframes) do
		local rootPose = findRootPose(kf)
		if rootPose ~= nil then
			local cf = rootPose.CFrame
			local pos = cf.Position
			if baseX == nil or baseZ == nil then
				baseX = pos.X
				baseZ = pos.Z
			else
				local dx = pos.X - (baseX :: number)
				local dz = pos.Z - (baseZ :: number)
				local dist = math.sqrt(dx * dx + dz * dz)
				if dist > maxRemovedDist then
					maxRemovedDist = dist
				end
				-- Preserve Position.Y and full rotation matrix; lock X and Z to frame 0.
				local rotOnly = cf - pos
				rootPose.CFrame = CFrame.new(baseX :: number, pos.Y, baseZ :: number) * rotOnly
				touched += 1
			end
		end
	end

	return touched, maxRemovedDist
end

local targets = collectKeyframeSequences()
if #targets == 0 then
	warn("[bake_inplace_kfs] Select at least one KeyframeSequence (or Folder containing KeyframeSequences) first.")
	return
end

ChangeHistoryService:SetWaypoint("Before BakeInPlaceKFS")
local totalPoses = 0
for _, kfs in ipairs(targets) do
	local count, maxDist = bakeSequenceInPlace(kfs)
	totalPoses += count
	print(
		string.format(
			"[bake_inplace_kfs] Baked '%s': %d keyframes locked in-place (max XZ drift removed: %.2f studs)",
			kfs.Name,
			count,
			maxDist
		)
	)
end
ChangeHistoryService:SetWaypoint("After BakeInPlaceKFS")
print(
	string.format(
		"[bake_inplace_kfs] DONE: %d KeyframeSequence(s), %d root poses normalized. Ready to publish with HasARD = true.",
		#targets,
		totalPoses
	)
)
