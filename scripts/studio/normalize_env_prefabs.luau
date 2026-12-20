--!strict
-- Run in Studio Edit before building the lobby. Validate the whole pack before changing any imports.
local prefabs = game:GetService("ServerStorage").Prefabs
local env = prefabs.Environment
local groups = {
	{ key = "Gate_Stone", axis = "X", names = { "Env_BossColosseumGate" }, spans = { 33.8 } },
	{ key = "Altar_Stone", axis = "X", names = { "Env_PortalAltar" }, spans = { 46 } },
	{ key = "Lantern_Glow", axis = "Y", names = { "Env_LegoLanternPost" }, spans = { 9.6 } },
	{
		key = "Hills_Ring",
		axis = "X",
		names = { "LowPoly_MountainRing_200", "LowPoly_MountainRing_500" },
		spans = { 552, 1172 },
	},
	{ key = "Canopy", axis = "Y", names = { "Env_PineTree_A", "Env_PineTree_B" }, spans = { 16, 21.5 } },
	{ key = "Rocks", axis = "Y", names = { "Env_BoulderCluster_A", "Env_BoulderCluster_B" }, spans = { 5.5, 9 } },
}

local rgb = Color3.fromRGB
local mat = Enum.Material
type Style = {
	color: Color3,
	material: Enum.Material?,
	kind: string?,
	light: Color3?,
	brightness: number?,
	range: number?,
}
local styles: { [string]: Style } = {
	hills_ring = { color = rgb(98, 184, 128), kind = "Hill" },
	peaks_rock = { color = rgb(154, 178, 198), kind = "Rock" },
	peaks_snow = { color = rgb(238, 246, 255), kind = "Snow" },
	slope_rocks = { color = rgb(138, 152, 166), kind = "Boulder" },
	trunk = { color = rgb(122, 82, 54), kind = "Trunk" },
	canopy = { color = rgb(54, 144, 108), kind = "Canopy" },
	gate_stone = { color = rgb(162, 170, 182) },
	gate_darktrim = { color = rgb(70, 78, 94), material = mat.Slate },
	post_iron = { color = rgb(70, 78, 94), material = mat.Metal },
	gate_goldaccent = { color = rgb(238, 190, 72), material = mat.Metal },
	gate_runeglow = { color = rgb(255, 124, 42), material = mat.Neon },
	gate_embers = {
		color = rgb(255, 198, 64),
		material = mat.Neon,
		light = rgb(255, 180, 70),
		brightness = 1.6,
		range = 24,
	},
	altar_runes = {
		color = rgb(64, 228, 255),
		material = mat.Neon,
		light = rgb(64, 228, 255),
		brightness = 1.4,
		range = 28,
	},
	lantern_glow = {
		color = rgb(255, 226, 104),
		material = mat.Neon,
		light = rgb(255, 214, 110),
		brightness = 1.5,
		range = 22,
	},
	rocks = { color = rgb(138, 152, 166), kind = "Boulder" },
	moss = { color = rgb(76, 172, 72), kind = "Moss" },
	post_wood = { color = rgb(136, 84, 47) },
}
styles.slope_canopies = styles.canopy
styles.altar_stone = styles.gate_stone
styles.post_base = styles.gate_stone
styles.altar_darktrim = styles.gate_darktrim
styles.altar_goldtrim = styles.gate_goldaccent

local function styleFor(mesh: MeshPart, root: Model): Style
	local node: Instance? = mesh
	local best = ""
	while node and node ~= root do
		local name = string.lower(node.Name)
		for key in styles do
			if #key > #best and string.find(name, key, 1, true) then
				best = key
			end
		end
		node = node.Parent
	end
	return assert(styles[best], "Unknown environment mesh: " .. mesh:GetFullName())
end

local function configure(mesh: MeshPart, style: Style, ring: boolean)
	mesh.Anchored = true
	mesh.CanCollide = false
	mesh.CanQuery = false
	mesh.CanTouch = false
	if ring then
		mesh.CastShadow = false
		-- The open terrain strips have outward winding; the island sees their reverse faces.
		if style.kind == "Hill" or style.kind == "Rock" or style.kind == "Snow" then
			mesh.DoubleSided = true
		end
	end
	for _, child in mesh:GetChildren() do
		if child:IsA("SurfaceAppearance") and (child.ColorMap == "" or child.ColorMap == "rbxassetid://0") then
			child:Destroy()
		end
	end
	mesh.TextureID = ""
	mesh.Color = style.color
	mesh.Material = style.material or mat.SmoothPlastic
	mesh:SetAttribute("MountainPartKind", style.kind)
	if style.light then
		local light = mesh:FindFirstChildOfClass("PointLight") or Instance.new("PointLight")
		light.Color = style.light
		light.Brightness = assert(style.brightness)
		light.Range = assert(style.range)
		light.Shadows = false
		light.Enabled = true
		light.Parent = mesh
	end
end

local plans = {}
for _, group in groups do
	local matches = {}
	for _, root in env:GetChildren() do
		if
			root:IsA("Model")
			and (root:FindFirstChild(group.key, true) or root:FindFirstChild(group.key .. "_Node", true))
		then
			local _, size = root:GetBoundingBox()
			local span = if group.axis == "X" then size.X else size.Y
			assert(span > 0 and root.Archivable, group.key)
			local meshes: { [MeshPart]: Style } = {}
			for _, mesh in root:GetDescendants() do
				if mesh:IsA("MeshPart") then
					meshes[mesh] = styleFor(mesh, root)
				end
			end
			assert(next(meshes), group.key)
			table.insert(matches, { model = root, span = span, meshes = meshes })
		end
	end
	assert(#matches == #group.names, "Missing or duplicate imports for " .. group.key)
	table.sort(matches, function(a, b)
		return a.span < b.span
	end)
	for i, match in matches do
		table.insert(plans, {
			match = match,
			name = group.names[i],
			factor = group.spans[i] / match.span,
			ring = group.key == "Hills_Ring",
		})
	end
end

local summary = {}
for _, plan in plans do
	local model = plan.match.model
	model.Name = plan.name
	model.PrimaryPart = nil
	if math.abs(plan.factor - 1) > 0.03 then
		model:ScaleTo(model:GetScale() * plan.factor)
	end
	local cf, size = model:GetBoundingBox()
	local pivotY = cf.Y - size.Y / 2
	for mesh, style in plan.match.meshes do
		configure(mesh, style, plan.ring)
		if style.kind == "Hill" then
			-- Inner skirt is -26; the outer rock skirt extends another 4 studs below it.
			pivotY = mesh.Position.Y - mesh.Size.Y / 2 + 26
		end
	end
	model.WorldPivot = CFrame.new(cf.X, pivotY, cf.Z)
	table.insert(summary, string.format("%s: %.2f x %.2f x %.2f", model.Name, size.X, size.Y, size.Z))
end

local function mirror(source: Model, parent: Instance, name: string)
	local copy = source:Clone()
	copy.Name = name
	if name == "Prop_BossEntranceGate" then
		-- Landmark validation requires a PrimaryPart and VFX_Origin. Keep the bottom-center pivot.
		local stone = copy:FindFirstChild("Gate_Stone", true) or copy:FindFirstChildWhichIsA("MeshPart", true)
		assert(stone and stone:IsA("BasePart"))
		stone.PivotOffset = stone.CFrame:ToObjectSpace(copy:GetPivot())
		copy.PrimaryPart = stone
		if not copy:FindFirstChild("VFX_Origin", true) then
			local origin = Instance.new("Attachment")
			origin.Name = "VFX_Origin"
			origin.Parent = stone
		end
	end
	local old = parent:FindFirstChild(name)
	if old then
		old:Destroy()
	end
	copy.Parent = parent
end
local maps = prefabs:FindFirstChild("Maps") or Instance.new("Folder")
maps.Name = "Maps"
maps.Parent = prefabs
mirror(env.LowPoly_MountainRing_500, maps, "MountainRing_500")
mirror(env.LowPoly_MountainRing_200, maps, "MountainRing_200")
mirror(env.Env_BossColosseumGate, prefabs, "Prop_BossEntranceGate")

type SlotSpec = {
	suffix: string,
	tag: string,
	color: Color3,
	material: Enum.Material,
	light: Color3?,
	brightness: number?,
	range: number?,
}
local slottedPrefabs: { { modelName: string, pivotOffsetY: number, slots: { SlotSpec } } } = {
	{
		modelName = "Env_Bridge_Zone1_Timber",
		pivotOffsetY = 1.5,
		slots = {
			{ suffix = "", tag = "Bridge_01_Walnut", color = rgb(116, 62, 42), material = mat.SmoothPlastic },
			{ suffix = "2", tag = "Bridge_02_Sunwood", color = rgb(231, 153, 73), material = mat.SmoothPlastic },
			{ suffix = "3", tag = "Bridge_03_Oak", color = rgb(190, 101, 48), material = mat.SmoothPlastic },
			{ suffix = "4", tag = "Bridge_04_Honey", color = rgb(244, 172, 86), material = mat.SmoothPlastic },
			{ suffix = "5", tag = "Bridge_05_Amber", color = rgb(215, 130, 60), material = mat.SmoothPlastic },
			{ suffix = "6", tag = "Bridge_06_Iron", color = rgb(42, 53, 75), material = mat.Metal },
			{ suffix = "7", tag = "Bridge_07_Granite", color = rgb(149, 165, 193), material = mat.SmoothPlastic },
			{ suffix = "8", tag = "Bridge_08_Limestone", color = rgb(205, 216, 227), material = mat.SmoothPlastic },
			{ suffix = "9", tag = "Bridge_09_Gold", color = rgb(255, 181, 42), material = mat.Metal },
			{ suffix = "10", tag = "Bridge_10_Scarlet", color = rgb(243, 46, 67), material = mat.SmoothPlastic },
			{ suffix = "11", tag = "Bridge_11_Ivory", color = rgb(255, 243, 210), material = mat.SmoothPlastic },
			{ suffix = "12", tag = "Bridge_12_Rope", color = rgb(234, 163, 77), material = mat.SmoothPlastic },
		},
	},
	{
		modelName = "Env_GymRack_Props",
		pivotOffsetY = 0.0,
		slots = {
			{ suffix = "", tag = "GymRack_01_Walnut", color = rgb(116, 62, 42), material = mat.SmoothPlastic },
			{ suffix = "2", tag = "GymRack_02_Iron", color = rgb(42, 53, 75), material = mat.Metal },
			{ suffix = "3", tag = "GymRack_03_Gold", color = rgb(255, 181, 42), material = mat.Metal },
			{ suffix = "4", tag = "GymRack_04_Oak", color = rgb(190, 101, 48), material = mat.SmoothPlastic },
			{ suffix = "5", tag = "GymRack_05_Sunwood", color = rgb(231, 153, 73), material = mat.SmoothPlastic },
			{ suffix = "6", tag = "GymRack_06_Honey", color = rgb(244, 172, 86), material = mat.SmoothPlastic },
			{ suffix = "7", tag = "GymRack_07_Silver", color = rgb(194, 212, 229), material = mat.Metal },
			{ suffix = "8", tag = "GymRack_08_Gunmetal", color = rgb(69, 85, 114), material = mat.Metal },
			{ suffix = "9", tag = "GymRack_09_Scarlet", color = rgb(243, 46, 67), material = mat.SmoothPlastic },
			{ suffix = "10", tag = "GymRack_10_Steel", color = rgb(133, 155, 183), material = mat.Metal },
			{ suffix = "11", tag = "GymRack_11_Jade", color = rgb(27, 197, 176), material = mat.SmoothPlastic },
		},
	},
	{
		modelName = "Env_EliteTotem_Dumbbell",
		pivotOffsetY = 0.0,
		slots = {
			{
				suffix = "",
				tag = "EliteDumbbell_01_StoneSlate",
				color = rgb(82, 89, 113),
				material = mat.SmoothPlastic,
			},
			{
				suffix = "2",
				tag = "EliteDumbbell_02_StoneGranite",
				color = rgb(136, 145, 171),
				material = mat.SmoothPlastic,
			},
			{
				suffix = "3",
				tag = "EliteDumbbell_03_StoneCap",
				color = rgb(209, 206, 201),
				material = mat.SmoothPlastic,
			},
			{ suffix = "4", tag = "EliteDumbbell_04_ForgedIron", color = rgb(57, 54, 75), material = mat.Metal },
			{ suffix = "5", tag = "EliteDumbbell_05_PedestalGlow", color = rgb(255, 53, 109), material = mat.Neon },
			{ suffix = "6", tag = "EliteDumbbell_06_BrushedSilver", color = rgb(210, 234, 255), material = mat.Metal },
			{ suffix = "7", tag = "EliteDumbbell_07_CrimsonEnamel", color = rgb(225, 26, 64), material = mat.Metal },
			{ suffix = "8", tag = "EliteDumbbell_08_OxbloodShadow", color = rgb(129, 20, 55), material = mat.Metal },
			{ suffix = "9", tag = "EliteDumbbell_09_ScarletBevel", color = rgb(255, 74, 89), material = mat.Metal },
			{
				suffix = "10",
				tag = "EliteDumbbell_10_CrimsonGlow",
				color = rgb(255, 37, 93),
				material = mat.Neon,
				light = rgb(255, 55, 110),
				brightness = 2.0,
				range = 28,
			},
		},
	},
	{
		modelName = "Env_BuffShrine_Protein",
		pivotOffsetY = 0.0,
		slots = {
			{
				suffix = "",
				tag = "ProteinShrine_01_StoneSlate",
				color = rgb(82, 89, 113),
				material = mat.SmoothPlastic,
			},
			{
				suffix = "2",
				tag = "ProteinShrine_02_StoneGranite",
				color = rgb(136, 145, 171),
				material = mat.SmoothPlastic,
			},
			{
				suffix = "3",
				tag = "ProteinShrine_03_StoneCap",
				color = rgb(209, 206, 201),
				material = mat.SmoothPlastic,
			},
			{ suffix = "4", tag = "ProteinShrine_04_ForgedIron", color = rgb(57, 54, 75), material = mat.Metal },
			{ suffix = "5", tag = "ProteinShrine_05_PedestalGlow", color = rgb(31, 246, 255), material = mat.Neon },
			{ suffix = "6", tag = "ProteinShrine_06_BrushedSilver", color = rgb(210, 234, 255), material = mat.Metal },
			{
				suffix = "7",
				tag = "ProteinShrine_07_CyanEnergyGlow",
				color = rgb(37, 247, 255),
				material = mat.Neon,
				light = rgb(40, 238, 255),
				brightness = 2.0,
				range = 28,
			},
			{
				suffix = "8",
				tag = "ProteinShrine_08_LiquidTurquoise",
				color = rgb(0, 220, 253),
				material = mat.SmoothPlastic,
			},
			{
				suffix = "9",
				tag = "ProteinShrine_09_LiquidAzure",
				color = rgb(0, 85, 203),
				material = mat.SmoothPlastic,
			},
			{ suffix = "10", tag = "ProteinShrine_10_LidGold", color = rgb(255, 168, 33), material = mat.Metal },
			{ suffix = "11", tag = "ProteinShrine_11_GoldEdge", color = rgb(255, 223, 112), material = mat.Metal },
			{ suffix = "12", tag = "ProteinShrine_12_GoldShadow", color = rgb(167, 84, 25), material = mat.Metal },
		},
	},
}

for _, entry in slottedPrefabs do
	local model = env:FindFirstChild(entry.modelName)
	if model and model:IsA("Model") then
		for _, slot in entry.slots do
			local mesh = model:FindFirstChild(entry.modelName .. slot.suffix) or model:FindFirstChild(slot.tag)
			if mesh and mesh:IsA("MeshPart") then
				mesh.Name = slot.tag
				mesh.Color = slot.color
				mesh.Material = slot.material
				mesh.Anchored = true
				mesh.CanCollide = false
				mesh.CanQuery = false
				mesh.CanTouch = false
				if slot.light then
					local pl = mesh:FindFirstChildOfClass("PointLight") or Instance.new("PointLight")
					pl.Color = slot.light
					pl.Brightness = assert(slot.brightness)
					pl.Range = assert(slot.range)
					pl.Shadows = false
					pl.Enabled = true
					pl.Parent = mesh
				end
			end
		end
		local cf, size = model:GetBoundingBox()
		model.WorldPivot = CFrame.new(cf.X, cf.Y - size.Y * 0.5 + entry.pivotOffsetY, cf.Z)
		table.insert(summary, string.format("%s: %.2f x %.2f x %.2f", model.Name, size.X, size.Y, size.Z))
	end
end

game:GetService("ChangeHistoryService"):SetWaypoint("Normalize WildHunter environment prefabs")
print(table.concat(summary, "\n"))
return summary
