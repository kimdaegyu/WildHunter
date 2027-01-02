--!strict
-- Edit mode, read only. Set first/last for small Command Bar output windows.
local first, last = 1, math.huge
local properties: { [string]: { string } } = {
	MeshPart = { "MeshId", "TextureID" },
	SpecialMesh = { "MeshId", "TextureId" },
	SurfaceAppearance = { "ColorMap", "MetalnessMap", "NormalMap", "RoughnessMap" },
	MaterialVariant = { "ColorMap", "MetalnessMap", "NormalMap", "RoughnessMap" },
	Decal = { "Texture" },
	Texture = { "Texture" },
	ParticleEmitter = { "Texture" },
	Beam = { "Texture" },
	Trail = { "Texture" },
	Shirt = { "ShirtTemplate" },
	Pants = { "PantsTemplate" },
	ShirtGraphic = { "Graphic" },
	Animation = { "AnimationId" },
	Sound = { "SoundId" },
	ImageLabel = { "Image" },
	ImageButton = { "Image", "HoverImage", "PressedImage" },
	Sky = { "SkyboxBk", "SkyboxDn", "SkyboxFt", "SkyboxLf", "SkyboxRt", "SkyboxUp", "SunTextureId", "MoonTextureId" },
	VideoFrame = { "Video" },
	CharacterMesh = { "MeshId", "BaseTextureId", "OverlayTextureId" },
}
local seen: { [string]: boolean } = {}
local rows: { string } = {}
for _, root in
	{
		game:GetService("ServerStorage"),
		game:GetService("ReplicatedStorage"),
		workspace,
		game:GetService("MaterialService"),
		game:GetService("Lighting"),
		game:GetService("SoundService"),
		game:GetService("StarterGui"),
		game:GetService("StarterPack"),
		game:GetService("StarterPlayer"),
		game:GetService("ReplicatedFirst"),
	}
do
	for _, item in root:GetDescendants() do
		for _, key in properties[item.ClassName] or {} do
			local value = tostring((item :: any)[key])
			local id = value:match("rbxassetid://(%d+)") or value:match("id=(%d+)") or value:match("^(%d+)$") or value
			if id ~= "" and id ~= "0" then
				local path =
					item:GetFullName():gsub("^ServerStorage%.Prefabs%.", "P."):gsub("^ReplicatedStorage%.", "R.")
				if not item:IsA("Animation") then
					path = path:match("^([^.]+%.[^.]+%.[^.]+)") or path
				end
				path = path:match("^(P%.TrainingDummy_Lv%d+)")
					or path:match("^(P%.PenFence_Lv%d+)")
					or path:match("^(P%.CaptureCage_G%d+)")
					or path
				local row = path .. "|" .. item.ClassName .. "." .. key .. "|" .. id
				if not seen[row] then
					seen[row] = true
					table.insert(rows, row)
				end
			end
		end
	end
end
table.sort(rows)
return tostring(#rows) .. "\n" .. table.concat(rows, "\n", first, math.min(last, #rows))
