--!strict
-- Only the striking surfaces change. No lights, loops or extra geometry.
local FieldWeaponCue = {}

local accents = {
	[1] = Color3.fromHex("FFD57B"),
	[2] = Color3.fromHex("FF823B"),
	[3] = Color3.fromHex("64F5FF"),
	[4] = Color3.fromHex("FF547E"),
	[5] = Color3.fromHex("A2F5FF"),
	[6] = Color3.fromHex("FFDC58"),
	[7] = Color3.fromHex("FF503D"),
}
local surfaces: { [number]: { [string]: boolean } } = {
	[2] = { Weight = true, Rim = true },
	[3] = { Charge = true, Diamond = true },
	[4] = { Seal = true, Base = true },
	[5] = { Blade = true },
	[6] = { Limb = true, Tip = true },
	[7] = { Blade = true, Shaft = true },
}

export type Cue = {
	muzzle: Attachment?,
	parts: { { part: BasePart, color: Color3, material: Enum.Material } },
	accent: Color3,
	phase: number,
}

function FieldWeaponCue.new(id: number, root: BasePart, parts: { BasePart }): Cue
	local cue: Cue = { parts = {}, accent = accents[id] or accents[1], phase = 0 }
	local origin = root:FindFirstChild("VFX_Origin") or root:FindFirstChild("HitboxEnd")
	if origin and origin:IsA("Attachment") then
		cue.muzzle = origin
	end
	local selected = surfaces[id]
	for _, part in parts do
		if selected and selected[part.Name] then
			table.insert(cue.parts, { part = part, color = part.Color, material = part.Material })
		end
	end
	if #cue.parts == 0 then
		table.insert(cue.parts, { part = root, color = root.Color, material = root.Material })
	end
	return cue
end

function FieldWeaponCue.set(cue: Cue?, phase: number, refresh: boolean?)
	if not cue or (phase == cue.phase and not refresh) then
		return
	end
	cue.phase = phase
	for _, surface in cue.parts do
		surface.part.Color = if phase == 0 then surface.color else cue.accent
		surface.part.Material = if phase == 2 then Enum.Material.Neon else surface.material
	end
end

return FieldWeaponCue
