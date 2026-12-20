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

-- Batch 4/5 GLBs use WHnn_RRGGBB[Material] on both object and mesh.
-- Validate all present imports before modifying any existing prefab.
local landmarks = {
	Env_Mire_Props = { count = 9, height = 12.3 },
	Env_Canyon_Props = { count = 7, height = 15.85 },
	Env_Volcanic_Props = { count = 4, height = 16.1966 },
	Env_Frost_Props = { count = 6, height = 18.3154 },
	Env_Lobby_BluePortalFountain = { count = 6, height = 9.7004 },
	Env_Lobby_GuildPavilion = { count = 8, height = 27.55 },
	Env_B15_PomeranianCrownMonument = { count = 11, height = 28.8 },
}
local finishes: { [string]: Enum.Material } =
	{ [""] = mat.SmoothPlastic, Neon = mat.Neon, Metal = mat.Metal, Ice = mat.Ice }
local landmarkPlans = {}
for name, spec in landmarks do
	local root = env:FindFirstChild(name)
	if not root then
		continue
	end
	assert(root:IsA("Model"), "Import with Single Mesh OFF: " .. name)
	local meshes: { [MeshPart]: Style } = {}
	local seen: { [number]: boolean } = {}
	local count = 0
	for _, mesh in root:GetDescendants() do
		if mesh:IsA("MeshPart") then
			local node: Instance? = mesh
			local tag = ""
			while node and node ~= root do
				tag = string.match(node.Name, "WH%d%d_%x%x%x%x%x%x%a*") or ""
				if tag ~= "" then
					break
				end
				node = node.Parent
			end
			local index = tonumber(string.sub(tag, 3, 4))
			assert(index and index >= 1 and index <= spec.count and not seen[index], mesh:GetFullName())
			assert(string.match(mesh.MeshId, "^rbxassetid://[1-9]%d*$"), "Import with Upload ON: " .. name)
			seen[index] = true
			count += 1
			meshes[mesh] = {
				color = Color3.fromHex(string.sub(tag, 6, 11)),
				material = assert(finishes[string.sub(tag, 12)], tag),
			}
		end
	end
	assert(count == spec.count, "Incomplete environment import: " .. name)
	table.insert(landmarkPlans, { model = root, height = spec.height, meshes = meshes })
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
for _, plan in landmarkPlans do
	local model = plan.model
	model.PrimaryPart = nil
	-- All exported nodes share axes. Studio imports the faces toward -Z.
	-- Recover the mesh frame on every run so the +Z correction never accumulates.
	local reference = assert(model:FindFirstChildWhichIsA("MeshPart", true))
	model.WorldPivot = CFrame.new(model:GetPivot().Position) * reference.CFrame.Rotation
	model:PivotTo(CFrame.Angles(0, math.pi, 0))
	local _, initial = model:GetBoundingBox()
	model:ScaleTo(model:GetScale() * plan.height / initial.Y)
	for mesh, style in plan.meshes do
		configure(mesh, style, false)
	end
	local cf, size = model:GetBoundingBox()
	model.WorldPivot = CFrame.new(cf.X, cf.Y - size.Y / 2, cf.Z)
	table.insert(summary, string.format("%s: %.2f x %.2f x %.2f", model.Name, size.X, size.Y, size.Z))
end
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
	transparency: number?,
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
	{
		modelName = "Env_GymBannerPost",
		pivotOffsetY = 0.0,
		slots = {
			{ suffix = "", tag = "GymBanner_01_Cloth", color = rgb(243, 50, 69), material = mat.SmoothPlastic },
			{ suffix = "2", tag = "GymBanner_02_GoldTrim", color = rgb(255, 180, 39), material = mat.Metal },
			{
				suffix = "3",
				tag = "GymBanner_03_DumbbellWhite",
				color = rgb(255, 254, 252),
				material = mat.SmoothPlastic,
			},
			{ suffix = "4", tag = "GymBanner_04_Oak", color = rgb(152, 81, 46), material = mat.SmoothPlastic },
			{ suffix = "5", tag = "GymBanner_05_HoneyWood", color = rgb(201, 117, 58), material = mat.SmoothPlastic },
			{ suffix = "6", tag = "GymBanner_06_Rope", color = rgb(255, 205, 127), material = mat.SmoothPlastic },
			{ suffix = "7", tag = "GymBanner_07_StoneLight", color = rgb(223, 216, 201), material = mat.SmoothPlastic },
			{ suffix = "8", tag = "GymBanner_08_StoneMid", color = rgb(149, 146, 159), material = mat.SmoothPlastic },
			{ suffix = "9", tag = "GymBanner_09_Iron", color = rgb(68, 67, 86), material = mat.Metal },
		},
	},
	{
		modelName = "Env_BrazierPillar",
		pivotOffsetY = 0.0,
		slots = {
			{
				suffix = "",
				tag = "Brazier_01_FlameCoreGlow",
				color = rgb(255, 243, 102),
				material = mat.Neon,
				light = rgb(255, 185, 72),
				brightness = 1.8,
				range = 26,
			},
			{ suffix = "2", tag = "Brazier_02_FlameOuterGlow", color = rgb(255, 112, 14), material = mat.Neon },
			{ suffix = "3", tag = "Brazier_03_BannerCloth", color = rgb(243, 50, 69), material = mat.SmoothPlastic },
			{
				suffix = "4",
				tag = "Brazier_04_DumbbellWhite",
				color = rgb(255, 254, 252),
				material = mat.SmoothPlastic,
			},
			{ suffix = "5", tag = "Brazier_05_StoneLight", color = rgb(223, 218, 208), material = mat.SmoothPlastic },
			{ suffix = "6", tag = "Brazier_06_StoneMid", color = rgb(149, 149, 165), material = mat.SmoothPlastic },
			{ suffix = "7", tag = "Brazier_07_Iron", color = rgb(59, 55, 74), material = mat.Metal },
			{ suffix = "8", tag = "Brazier_08_GoldTrim", color = rgb(255, 180, 46), material = mat.Metal },
		},
	},
	{
		modelName = "Env_DungeonWarpGate",
		pivotOffsetY = 0.0,
		slots = {
			{
				suffix = "",
				tag = "WarpGate_01_CrystalCoreGlow",
				color = rgb(114, 249, 255),
				material = mat.Neon,
				light = rgb(58, 224, 255),
				brightness = 2.0,
				range = 30,
			},
			{ suffix = "2", tag = "WarpGate_02_MagicRingGlow", color = rgb(25, 204, 255), material = mat.Neon },
			{ suffix = "3", tag = "WarpGate_03_CrystalFacet", color = rgb(25, 158, 255), material = mat.SmoothPlastic },
			{ suffix = "4", tag = "WarpGate_04_StoneLight", color = rgb(194, 209, 233), material = mat.SmoothPlastic },
			{ suffix = "5", tag = "WarpGate_05_StoneDark", color = rgb(68, 88, 131), material = mat.SmoothPlastic },
			{ suffix = "6", tag = "WarpGate_06_GoldTrim", color = rgb(255, 185, 59), material = mat.Metal },
			{ suffix = "7", tag = "WarpGate_07_CrystalShadow", color = rgb(25, 89, 221), material = mat.SmoothPlastic },
		},
	},
	{
		modelName = "Env_Bridge_Zone2_MossStone",
		pivotOffsetY = 1.5,
		slots = {
			{ suffix = "", tag = "BridgeZ2_01_Mortar", color = rgb(85, 80, 58), material = mat.SmoothPlastic },
			{ suffix = "2", tag = "BridgeZ2_02_Lichen", color = rgb(176, 212, 55), material = mat.SmoothPlastic },
			{ suffix = "3", tag = "BridgeZ2_03_Stone", color = rgb(173, 143, 95), material = mat.SmoothPlastic },
			{ suffix = "4", tag = "BridgeZ2_04_Parchment", color = rgb(235, 210, 156), material = mat.SmoothPlastic },
			{ suffix = "5", tag = "BridgeZ2_05_Flagstone", color = rgb(204, 168, 117), material = mat.SmoothPlastic },
			{ suffix = "6", tag = "BridgeZ2_06_Moss", color = rgb(101, 143, 30), material = mat.SmoothPlastic },
			{ suffix = "7", tag = "BridgeZ2_07_RuneNeon", color = rgb(27, 255, 201), material = mat.Neon },
			{ suffix = "8", tag = "BridgeZ2_08_Ivy", color = rgb(56, 102, 47), material = mat.SmoothPlastic },
		},
	},
	{
		modelName = "Env_Bridge_Zone3_RopeSandstone",
		pivotOffsetY = 1.5,
		slots = {
			{ suffix = "", tag = "BridgeZ3_01_Walnut", color = rgb(101, 52, 33), material = mat.SmoothPlastic },
			{ suffix = "2", tag = "BridgeZ3_02_Ochre", color = rgb(184, 101, 38), material = mat.SmoothPlastic },
			{ suffix = "3", tag = "BridgeZ3_03_Sand", color = rgb(247, 190, 103), material = mat.SmoothPlastic },
			{ suffix = "4", tag = "BridgeZ3_04_Honey", color = rgb(226, 150, 79), material = mat.SmoothPlastic },
			{ suffix = "5", tag = "BridgeZ3_05_Cedar", color = rgb(172, 89, 47), material = mat.SmoothPlastic },
			{ suffix = "6", tag = "BridgeZ3_06_Amber", color = rgb(199, 119, 57), material = mat.SmoothPlastic },
			{ suffix = "7", tag = "BridgeZ3_07_Sunstone", color = rgb(255, 230, 161), material = mat.SmoothPlastic },
			{ suffix = "8", tag = "BridgeZ3_08_Gold", color = rgb(255, 181, 48), material = mat.Metal },
			{ suffix = "9", tag = "BridgeZ3_09_Crimson", color = rgb(183, 29, 42), material = mat.SmoothPlastic },
			{ suffix = "10", tag = "BridgeZ3_10_Rope", color = rgb(176, 106, 49), material = mat.SmoothPlastic },
			{ suffix = "11", tag = "BridgeZ3_11_Flax", color = rgb(254, 217, 134), material = mat.SmoothPlastic },
		},
	},
	{
		modelName = "Env_Bridge_Zone4_IronChain",
		pivotOffsetY = 1.5,
		slots = {
			{ suffix = "", tag = "BridgeZ4_01_Gunmetal", color = rgb(51, 51, 70), material = mat.Metal },
			{ suffix = "2", tag = "BridgeZ4_02_Steel", color = rgb(129, 132, 154), material = mat.Metal },
			{ suffix = "3", tag = "BridgeZ4_03_Iron", color = rgb(67, 68, 89), material = mat.Metal },
			{ suffix = "4", tag = "BridgeZ4_04_Plate", color = rgb(86, 85, 103), material = mat.SmoothPlastic },
			{ suffix = "5", tag = "BridgeZ4_05_Nickel", color = rgb(210, 213, 224), material = mat.Metal },
			{ suffix = "6", tag = "BridgeZ4_06_Basalt", color = rgb(43, 40, 56), material = mat.SmoothPlastic },
			{ suffix = "7", tag = "BridgeZ4_07_EmberNeon", color = rgb(255, 99, 15), material = mat.Neon },
		},
	},
	{
		modelName = "Env_Bridge_Zone5_CrystalArch",
		pivotOffsetY = 1.5,
		slots = {
			{ suffix = "", tag = "BridgeZ5_01_Cobalt", color = rgb(28, 58, 130), material = mat.SmoothPlastic },
			{ suffix = "2", tag = "BridgeZ5_02_Gold", color = rgb(255, 181, 48), material = mat.Metal },
			{ suffix = "3", tag = "BridgeZ5_03_Frost", color = rgb(244, 251, 255), material = mat.SmoothPlastic },
			{ suffix = "4", tag = "BridgeZ5_04_Ice", color = rgb(216, 246, 255), material = mat.Ice },
			{ suffix = "5", tag = "BridgeZ5_05_Glacier", color = rgb(120, 186, 255), material = mat.Ice },
			{ suffix = "6", tag = "BridgeZ5_06_Royal", color = rgb(29, 86, 197), material = mat.SmoothPlastic },
			{ suffix = "7", tag = "BridgeZ5_07_Azure", color = rgb(25, 150, 232), material = mat.Ice },
			{ suffix = "8", tag = "BridgeZ5_08_Crystal", color = rgb(28, 217, 255), material = mat.Ice },
			{ suffix = "9", tag = "BridgeZ5_09_CoreNeon", color = rgb(0, 222, 255), material = mat.Neon },
		},
	},
	{
		modelName = "Env_BossGate_Zone2_Mire",
		pivotOffsetY = 0.0,
		slots = {
			{ suffix = "", tag = "GateZ2_01_Mortar", color = rgb(85, 80, 58), material = mat.SmoothPlastic },
			{ suffix = "2", tag = "GateZ2_02_Stone", color = rgb(173, 143, 95), material = mat.SmoothPlastic },
			{ suffix = "3", tag = "GateZ2_03_Flagstone", color = rgb(204, 168, 117), material = mat.SmoothPlastic },
			{ suffix = "4", tag = "GateZ2_04_Parchment", color = rgb(235, 210, 156), material = mat.SmoothPlastic },
			{ suffix = "5", tag = "GateZ2_05_Moss", color = rgb(101, 143, 30), material = mat.SmoothPlastic },
			{ suffix = "6", tag = "GateZ2_06_Lichen", color = rgb(176, 212, 55), material = mat.SmoothPlastic },
			{ suffix = "7", tag = "GateZ2_07_Ivy", color = rgb(56, 102, 47), material = mat.SmoothPlastic },
			{ suffix = "8", tag = "GateZ2_08_Ivory", color = rgb(255, 240, 189), material = mat.SmoothPlastic },
			{
				suffix = "9",
				tag = "GateZ2_09_RuneNeon",
				color = rgb(27, 255, 201),
				material = mat.Neon,
				light = rgb(40, 245, 205),
				brightness = 1.2,
				range = 34,
			},
			{ suffix = "10", tag = "GateZ2_10_SpiritNeon", color = rgb(159, 255, 235), material = mat.Neon },
		},
	},
	{
		modelName = "Env_BossGate_Zone3_Canyon",
		pivotOffsetY = 0.0,
		slots = {
			{ suffix = "", tag = "GateZ3_01_Ochre", color = rgb(184, 101, 38), material = mat.SmoothPlastic },
			{ suffix = "2", tag = "GateZ3_02_Amber", color = rgb(199, 119, 57), material = mat.SmoothPlastic },
			{ suffix = "3", tag = "GateZ3_03_Sand", color = rgb(247, 190, 103), material = mat.SmoothPlastic },
			{ suffix = "4", tag = "GateZ3_04_Gold", color = rgb(255, 181, 48), material = mat.Metal },
			{ suffix = "5", tag = "GateZ3_05_Crimson", color = rgb(183, 29, 42), material = mat.SmoothPlastic },
			{ suffix = "6", tag = "GateZ3_06_Honey", color = rgb(226, 150, 79), material = mat.SmoothPlastic },
			{ suffix = "7", tag = "GateZ3_07_Sunstone", color = rgb(255, 230, 161), material = mat.SmoothPlastic },
			{ suffix = "8", tag = "GateZ3_08_FlameNeon", color = rgb(255, 112, 17), material = mat.Neon },
			{
				suffix = "9",
				tag = "GateZ3_09_SunfireNeon",
				color = rgb(255, 210, 56),
				material = mat.Neon,
				light = rgb(255, 185, 70),
				brightness = 1.2,
				range = 34,
			},
		},
	},
	{
		modelName = "Env_BossGate_Zone4_Volcanic",
		pivotOffsetY = 0.0,
		slots = {
			{ suffix = "", tag = "GateZ4_01_Obsidian", color = rgb(28, 26, 37), material = mat.SmoothPlastic },
			{ suffix = "2", tag = "GateZ4_02_Basalt", color = rgb(43, 40, 56), material = mat.SmoothPlastic },
			{ suffix = "3", tag = "GateZ4_03_Gunmetal", color = rgb(51, 51, 70), material = mat.Metal },
			{ suffix = "4", tag = "GateZ4_04_Iron", color = rgb(67, 68, 89), material = mat.Metal },
			{ suffix = "5", tag = "GateZ4_05_Steel", color = rgb(129, 132, 154), material = mat.Metal },
			{ suffix = "6", tag = "GateZ4_06_Nickel", color = rgb(210, 213, 224), material = mat.Metal },
			{ suffix = "7", tag = "GateZ4_07_LavaNeon", color = rgb(255, 82, 12), material = mat.Neon },
			{
				suffix = "8",
				tag = "GateZ4_08_EmberNeon",
				color = rgb(255, 171, 23),
				material = mat.Neon,
				light = rgb(255, 120, 35),
				brightness = 1.4,
				range = 36,
			},
			{ suffix = "9", tag = "GateZ4_09_ForgeNeon", color = rgb(255, 117, 14), material = mat.Neon },
		},
	},
	{
		modelName = "Env_BossGate_Zone5_Frost",
		pivotOffsetY = 0.0,
		slots = {
			{ suffix = "", tag = "GateZ5_01_Cobalt", color = rgb(28, 58, 130), material = mat.SmoothPlastic },
			{ suffix = "2", tag = "GateZ5_02_Glacier", color = rgb(120, 186, 255), material = mat.Ice },
			{ suffix = "3", tag = "GateZ5_03_Frost", color = rgb(244, 251, 255), material = mat.SmoothPlastic },
			{ suffix = "4", tag = "GateZ5_04_Ice", color = rgb(216, 246, 255), material = mat.Ice },
			{ suffix = "5", tag = "GateZ5_05_Gold", color = rgb(255, 181, 48), material = mat.Metal },
			{ suffix = "6", tag = "GateZ5_06_Royal", color = rgb(29, 86, 197), material = mat.SmoothPlastic },
			{
				suffix = "7",
				tag = "GateZ5_07_Crystal",
				color = rgb(28, 217, 255),
				material = mat.Ice,
				transparency = 0.25,
			},
			{
				suffix = "8",
				tag = "GateZ5_08_CoreNeon",
				color = rgb(0, 222, 255),
				material = mat.Neon,
				light = rgb(50, 225, 255),
				brightness = 1.2,
				range = 34,
			},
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
				mesh.Transparency = slot.transparency or 0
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
