--!strict
-- Shared by the Studio map builder and the runtime portal clone. Leave source packages intact.
local LobbyDaylight = {}
local rgb = Color3.fromRGB

local palette = {
	Hills_Ring = rgb(104, 151, 112),
	Slope_Canopies = rgb(56, 114, 87),
	WaterTile = rgb(94, 181, 188),
	Lantern_Glow = rgb(226, 191, 126),
	WH06_FFD675Neon = rgb(205, 161, 91),
}

local function fillBowl(flame: BasePart, planter: Instance?)
	local pillar = flame.Parent
	local soil = planter and planter:FindFirstChild("Soil")
	if not pillar or pillar:FindFirstChild("Flowers") or not planter or not soil or not soil:IsA("BasePart") then
		return
	end
	local flowers = Instance.new("Folder")
	flowers.Name = "Flowers"
	local center = flame.Position - Vector3.new(0, flame.Size.Y / 2 - 0.25, 0)
	for _, source in planter:GetChildren() do
		if
			source:IsA("BasePart")
			and (source.Name == "Leaf" or source.Name == "Stem" or source.Name == "Petals" or source.Name == "Pollen")
		then
			local piece = source:Clone()
			piece.Size *= 0.58
			piece.CFrame = source.CFrame.Rotation + center + (source.Position - soil.Position) * 0.58
			piece.Anchored = true
			piece.CanCollide = false
			piece.CanQuery = false
			piece.CanTouch = false
			piece.Parent = flowers
		end
	end
	flowers.Parent = pillar
end

function LobbyDaylight.landscape(map: Model)
	local planter = map:FindFirstChild("Env_Lobby_GardenPlanter", true)
	for _, part in map:GetDescendants() do
		if part:IsA("Light") then
			if
				part.Parent and (part.Parent.Name == "Lantern_Glow" or part.Parent.Name == "Brazier_01_FlameCoreGlow")
			then
				part.Enabled = false
			end
		elseif part:IsA("BasePart") then
			local name = part.Name
			if name == "Brazier_01_FlameCoreGlow" or name == "Brazier_02_FlameOuterGlow" then
				part.Material = Enum.Material.SmoothPlastic
				part.Transparency = 1
				part.CastShadow = false
				if name == "Brazier_02_FlameOuterGlow" then
					fillBowl(part, planter)
				end
			elseif palette[name] then
				part.Color = palette[name]
				if part.Material == Enum.Material.Neon then
					part.Material = Enum.Material.SmoothPlastic
				end
			elseif part.MaterialVariant == "WH_LobbyGrass" then
				part.Color = if name == "Patch" then rgb(100, 155, 88) else rgb(148, 193, 133)
			elseif part.MaterialVariant == "WH_LobbyPlaza" then
				part.Color = rgb(222, 210, 189)
			elseif part.MaterialVariant == "WH_LobbyPath" then
				part.Color = rgb(201, 186, 162)
			end
		end
	end
end

local finishes = {
	WH01_475889 = { color = rgb(86, 91, 99), material = Enum.Material.Slate },
	WH02_C8D9EA = { color = rgb(210, 196, 165), material = Enum.Material.Limestone },
	WH03_FFC343Metal = { color = rgb(194, 144, 68), material = Enum.Material.Metal },
	WH04_29DFFFNeon = { color = rgb(72, 181, 168), material = Enum.Material.SmoothPlastic },
	WH05_207ACF = { color = rgb(54, 97, 102), material = Enum.Material.Slate },
	WH06_66EEFFIce = { color = rgb(89, 228, 203), material = Enum.Material.Ice },
}

function LobbyDaylight.fountain(model: Model)
	if model.Name ~= "Env_Lobby_BluePortalFountain" or model:FindFirstChild("SunCompass") then
		return
	end
	local origin = model:GetPivot()
	for _, part in model:GetDescendants() do
		local finish = finishes[part.Name]
		if finish and part:IsA("MeshPart") then
			part.Material = finish.material
			part.Color = finish.color
			if part.Name == "WH06_66EEFFIce" then
				part.Transparency = 0.16
				local motes = Instance.new("ParticleEmitter")
				motes.Texture = "rbxasset://textures/particles/sparkles_main.dds"
				motes.Color = ColorSequence.new(rgb(143, 248, 221))
				motes.LightEmission = 0.35
				motes.Rate = 4
				motes.Speed = NumberRange.new(1, 2)
				motes.Lifetime = NumberRange.new(1.4, 2.4)
				motes.Size = NumberSequence.new(0.45, 0)
				motes.Parent = part
			end
		end
	end
	local compass = Instance.new("Folder")
	compass.Name = "SunCompass"
	-- Thin brass diamonds with an inset luminous stroke between each pair of piers.
	for i = 0, 7 do
		local frame = origin * CFrame.Angles(0, (i + 0.5) * math.pi / 4, 0) * CFrame.new(0, 0.32, -12)
		for _, side in { -1, 1 } do
			for _, tip in { -1, 1 } do
				local line = Instance.new("Part")
				line.Name = "Inlay"
				line.Anchored = true
				line.CanCollide = false
				line.CanTouch = false
				line.CanQuery = false
				line.CastShadow = false
				line.Size = Vector3.new(0.23, 0.06, 2.3)
				line.CFrame = frame * CFrame.new(side * 0.43, 0, tip) * CFrame.Angles(0, -side * tip * 0.406, 0)
				line.Material = if tip == -1 then Enum.Material.Metal else Enum.Material.Neon
				line.Color = if tip == -1 then rgb(217, 168, 87) else rgb(46, 137, 121)
				line.Parent = compass
			end
		end
	end
	compass.Parent = model
end

return LobbyDaylight
