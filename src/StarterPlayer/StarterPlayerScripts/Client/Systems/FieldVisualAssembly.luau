--!strict
-- Capture the authored assembly before a hand joint or the pool moves its root.
local FieldVisualAssembly = {}

function FieldVisualAssembly.bind(root: BasePart, parts: { BasePart }, pose: CFrame)
	local original = root.CFrame
	for _, piece in parts do
		if piece ~= root then
			local offset = original:ToObjectSpace(piece.CFrame)
			piece.CFrame = pose * offset
			local joint = Instance.new("Weld")
			joint.Name = "FieldVisualWeld"
			joint.C0 = offset
			joint.C1 = CFrame.identity
			joint.Part0 = root
			joint.Part1 = piece
			joint.Parent = piece
		end
	end
	root.CFrame = pose
end

function FieldVisualAssembly.mount(
	hand: BasePart,
	root: BasePart,
	parts: { BasePart },
	handGrip: CFrame,
	grip: Attachment?
)
	local localGrip = CFrame.identity
	if grip then
		local parent = grip.Parent
		if parent and parent:IsA("BasePart") and parent ~= root then
			localGrip = root.CFrame:ToObjectSpace(parent.CFrame * grip.CFrame)
		else
			localGrip = grip.CFrame
		end
	end
	FieldVisualAssembly.bind(root, parts, hand.CFrame * handGrip * localGrip:Inverse())
	local joint = Instance.new("Weld")
	joint.Name = "MobWeaponWeld"
	joint.C0 = handGrip
	joint.C1 = localGrip
	joint.Part0 = hand
	joint.Part1 = root
	joint.Parent = root
end

return FieldVisualAssembly
