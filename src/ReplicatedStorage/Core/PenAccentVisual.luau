--!strict
-- Finish newly cloned lobby props only. The matching rear fence badge stays unlit.
local PenAccentVisual = {}
local rgb = Color3.fromRGB
local gold = rgb(183, 112, 39)
local bands = {
	[7] = rgb(64, 124, 193),
	[8] = rgb(176, 91, 26),
	[9] = rgb(182, 56, 58),
	[10] = rgb(183, 121, 38),
	[11] = rgb(97, 157, 53),
	[12] = rgb(186, 76, 31),
	[13] = rgb(63, 158, 187),
	[14] = rgb(40, 157, 185),
	[15] = rgb(123, 65, 185),
}

local function sparkle(badge: BasePart)
	local spark = Instance.new("ParticleEmitter")
	spark.Name = "CrownSpark"
	spark:SetAttribute("PenFenceVfx", true)
	spark.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	spark.Color = ColorSequence.new(rgb(255, 214, 129))
	spark.LightEmission = 0.6
	spark.Size = NumberSequence.new(0.42, 0)
	spark.Speed = NumberRange.new(0.35, 0.8)
	spark.Lifetime = NumberRange.new(0.6, 1)
	spark.Rate = 2
	spark.Parent = badge
end

function PenAccentVisual.gate(model: Model, tier: number)
	local pivot = model:GetPivot()
	local band = bands[tier]
	for _, part in model:GetDescendants() do
		if not part:IsA("BasePart") then
			continue
		end
		local high = pivot:PointToObjectSpace(part.Position).Y > 15
		if high and part.Name == "Insignia" and tier >= 3 then
			part.Material = Enum.Material.Neon
			part.Color = if tier >= 9
				then gold
				elseif tier >= 5 then part.Color:Lerp(Color3.new(), 0.28)
				else rgb(145, 98, 42)
		elseif high and part.Name == "OlympicPlate" and band and part.Size.X < 0.5 then
			-- Only the narrow 0.46-stud collar on each side.
			part.Material = Enum.Material.Neon
			part.Color = band
		elseif high and part.Name == "Badge" and tier == 15 then
			sparkle(part)
		elseif not high and part.Material == Enum.Material.Neon then
			if part.Name == "Champagne" or part.Name == "Flute" then
				part.Color = part.Color:Lerp(Color3.new(), 0.48)
			elseif part.Name == "Inlay" or part.Name == "InnerTrim" or part.Name == "Insignia" then
				part.Material = Enum.Material.Metal
			end
		end
	end
end

function PenAccentVisual.pullUp(model: Model)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and (part.Name == "Dumbbell" or part.Name == "Plate") then
			part.Material = Enum.Material.Neon
			part.Color = gold
		end
	end
end

return PenAccentVisual
