--!strict
-- Edit only. Authored relative to the hand or shot center. The client adds its own welds.
assert(not game:GetService("RunService"):IsRunning(), "Edit mode only")
local folder = game:GetService("ServerStorage"):WaitForChild("Prefabs"):WaitForChild("MonsterWeapon")
local V, C = Vector3.new, CFrame.new
local R = CFrame.Angles
local metal, glow = Enum.Material.Metal, Enum.Material.Neon
local dark = Color3.fromHex("23253F")
local steel = Color3.fromHex("8495BD")
local gold = Color3.fromHex("FFB938")
local red = Color3.fromHex("D83E56")
local ice = Color3.fromHex("69EBFF")
local pink = Color3.fromHex("F049D5")
local white = Color3.fromHex("FFFAED")
local purple = Color3.fromHex("6236A6")
local models: { Model } = {}
local function model(name: string): Model
	local m = Instance.new("Model")
	m.Name = name
	m:SetAttribute("FieldArmoryVersion", 1)
	table.insert(models, m)
	return m
end
local function part(
	m: Model,
	name: string,
	size: Vector3,
	frame: CFrame,
	color: Color3,
	shape: Enum.PartType?,
	material: Enum.Material?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = shape or Enum.PartType.Block
	p.Size = size
	p.CFrame = frame
	p.Color = color
	p.Material = material or metal
	p.Anchored = false
	p.Massless = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Parent = m
	if not m.PrimaryPart then
		m.PrimaryPart = p
	end
	return p
end
local function mark(m: Model, name: string, cf: CFrame): Attachment
	local a = Instance.new("Attachment")
	a.Name = name
	local root = assert(m.PrimaryPart)
	a.CFrame = root.CFrame:ToObjectSpace(cf)
	a.Parent = root
	return a
end
local cyl, ball = Enum.PartType.Cylinder, Enum.PartType.Ball
local function shaft(m: Model, z: number, length: number, width: number, color: Color3)
	part(m, "Shaft", V(length, width, width), C(0, 0, z) * R(0, math.pi / 2, 0), color, cyl)
end
local function grip(m: Model, tip: number, angle: number?)
	mark(m, "WeaponGrip", R(angle or -math.pi / 2, 0, 0))
	mark(m, "HitboxStart", C(0, 0, -0.3))
	mark(m, "HitboxEnd", C(0, 0, tip))
	mark(m, "VFX_Origin", C(0, 0, tip))
end
local hammer = model("DumbbellHammer")
shaft(hammer, -0.85, 3, 0.26, dark)
shaft(hammer, 0.63, 0.18, 0.43, gold)
part(hammer, "Axle", V(2.48, 0.44, 0.44), C(0, 0, -2.15), steel, cyl)
for _, s in { -1, 1 } do
	part(hammer, "Weight", V(0.52, 1.28, 1.28), C(0.78 * s, 0, -2.15), red, cyl)
	part(hammer, "Rim", V(0.16, 1.35, 1.35), C(1.05 * s, 0, -2.15), dark, cyl)
	part(hammer, "Hub", V(0.16, 0.74, 0.74), C(1.2 * s, 0, -2.15), gold, cyl)
end
grip(hammer, -2.8)

local wand = model("ProteinWand")
shaft(wand, -0.62, 2.55, 0.2, purple)
shaft(wand, 0.59, 0.2, 0.36, gold)
shaft(wand, -1.74, 0.95, 0.86, white)
shaft(wand, -1.78, 0.57, 0.9, purple)
shaft(wand, -2.24, 0.2, 1.01, gold)
shaft(wand, -2.43, 0.22, 0.48, dark)
part(wand, "Charge", V(0.47, 0.47, 0.47), C(0, 0, -2.65), ice, ball, glow)
for _, s in { -1, 1 } do
	part(wand, "Diamond", V(0.06, 0.36, 0.36), C(s * 0.445, 0, -1.78) * R(math.pi / 4, 0, 0), ice, nil, glow)
end
grip(wand, -2.86)

local function bell(m: Model)
	part(m, "Weight", V(1.32, 1.2, 1.32), C(0, -0.96, 0), dark, ball)
	part(m, "Handle", V(0.92, 0.18, 0.18), C(), gold, cyl)
	for _, s in { -1, 1 } do
		part(m, "Ear", V(0.18, 0.64, 0.18), C(s * 0.38, -0.28, 0) * R(0, 0, s * 0.09), gold)
		part(m, "Seal", V(0.11, 0.64, 0.64), C(0, -0.97, 0.6 * s) * R(0, math.pi / 2, 0), red, cyl)
	end
	part(m, "Base", V(0.17, 1, 1), C(0, -1.47, 0) * R(0, 0, math.pi / 2), gold, cyl)
end
local kettle = model("Kettlebell")
bell(kettle)
mark(kettle, "WeaponGrip", C())
mark(kettle, "VFX_Origin", C(0, -0.96, 0))
mark(kettle, "HitboxStart", C())
mark(kettle, "HitboxEnd", C(0, -1.52, 0))

local spear = model("BarbellSpear")
shaft(spear, -1.05, 4.65, 0.19, steel)
shaft(spear, 1.25, 0.33, 0.5, dark)
shaft(spear, -3.02, 0.3, 0.85, dark)
shaft(spear, -3.2, 0.12, 0.88, gold)
for _, s in { -1, 1 } do
	part(
		spear,
		"Blade",
		V(0.16, 0.32, 1.22),
		C(0, s * 0.16, -3.89) * R(0, 0, if s == 1 then 0 else math.pi),
		ice,
		Enum.PartType.Wedge
	)
end
grip(spear, -4.5)

local bow = model("WristCrossbow")
part(bow, "Stock", V(0.45, 0.4, 1.75), C(0, 0, -0.35), dark)
part(bow, "Rail", V(0.15, 0.12, 1.9), C(0, 0.23, -0.49), gold)
for _, s in { -1, 1 } do
	part(bow, "Limb", V(1.24, 0.21, 0.24), C(s * 0.59, 0, -0.75) * R(0, -s * 0.44, 0), gold)
	part(bow, "Tip", V(0.22, 0.3, 0.33), C(s * 1.14, 0, -0.49), red)
	part(bow, "String", V(1.37, 0.045, 0.045), C(s * 0.56, 0.08, -0.12) * R(0, s * 0.57, 0), steel)
end
grip(bow, -1.44, 0)

local function shot(m: Model, width: number, tint: Color3, offset: number?)
	local y = offset or 0
	mark(m, "VFX_Origin", C(0, y, 0))
	local trail = Instance.new("Trail")
	trail.Attachment0 = mark(m, "TailA", C(-width / 2, y, 0))
	trail.Attachment1 = mark(m, "TailB", C(width / 2, y, 0))
	trail.WidthScale = NumberSequence.new(1, 0)
	trail.Transparency = NumberSequence.new(0.12, 1)
	trail.Lifetime = 0.13
	trail.Color = ColorSequence.new(white, tint)
	trail.LightEmission = 0.65
	trail.FaceCamera = true
	trail.Parent = m.PrimaryPart
end
local orb = model("ShotProtein")
part(orb, "Core", V(0.92, 0.92, 1.25), C(), white, ball, glow)
for i = 0, 3 do
	part(orb, "Fin", V(0.24, 0.24, 0.94), R(0, 0, i * math.pi / 2) * C(0.49, 0, 0.19) * R(0, -0.29, 0), pink, nil, glow)
end
shot(orb, 0.92, pink)
local bolt = model("ShotBolt")
part(bolt, "Core", V(0.2, 0.2, 2.2), C(), white, nil, glow)
for _, s in { -1, 1 } do
	part(bolt, "Arrowhead", V(0.18, 0.2, 0.86), C(0.22 * s, 0, -0.7) * R(0, 0.56 * s, 0), gold, nil, glow)
end
shot(bolt, 0.42, gold)
local thrown = model("ShotKettlebell")
bell(thrown)
local weight = assert(thrown.PrimaryPart)
thrown:PivotTo(C())
shot(thrown, 0.9, red)
assert(weight.Position.Magnitude < 0.01)

local pending = {}
for _, m in models do
	assert(m.PrimaryPart and m.PrimaryPart:FindFirstChild("VFX_Origin"))
	assert(#m:GetChildren() <= 10)
	for _, p in m:GetChildren() do
		assert(p:IsA("BasePart") and p.Massless and not p.CanCollide and not p.CanTouch and not p.CanQuery)
	end
	if m.Name:sub(1, 4) == "Shot" then
		assert(m:FindFirstChildWhichIsA("Trail", true))
	else
		assert(m.PrimaryPart:FindFirstChild("WeaponGrip"))
	end
	local old = folder:FindFirstChild(m.Name)
	if old then
		assert(old:GetAttribute("FieldArmoryVersion") == 1, "Existing art: " .. m.Name)
		m:Destroy()
	else
		table.insert(pending, m)
	end
end
for _, m in pending do
	m.Parent = folder
end
return "Created " .. #pending .. " of " .. #models .. " field models"
