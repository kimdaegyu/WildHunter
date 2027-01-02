--!strict
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local source = fs.readFile("src/StarterPlayer/StarterPlayerScripts/Client/Systems/FieldWeaponCue.luau")
local Cue = luau.load(source, {
	environment = { Color3 = roblox.Color3, Enum = roblox.Enum },
	injectGlobals = true,
})()

return function(t: any)
	local assert = t.assert
	t.test("mounted ranged weapons cache their own muzzle attachment and support older grips", function()
		for _, id in { 3, 4, 6 } do
			local root = roblox.Instance.new("Part")
			assert.equal(Cue.new(id, root, { root }).muzzle, nil)
			local old = roblox.Instance.new("Attachment")
			old.Name = "HitboxEnd"
			old.Parent = root
			assert.equal(Cue.new(id, root, { root }).muzzle, old)
			local tip = roblox.Instance.new("Attachment")
			tip.Name = "VFX_Origin"
			tip.Parent = root
			assert.equal(Cue.new(id, root, { root }).muzzle, tip)
			root:Destroy()
		end
	end)

	t.test("hammer warning highlights weights and restores authored finish", function()
		local shaft = roblox.Instance.new("Part")
		local head = roblox.Instance.new("Part")
		head.Name = "Weight"
		head.Material = roblox.Enum.Material.Metal
		local original = head.Color
		local normal = shaft.Color
		local cue = Cue.new(2, shaft, { shaft, head })
		Cue.set(cue, 1)
		assert.truthy(head.Color ~= original)
		assert.equal(head.Material, roblox.Enum.Material.Metal)
		Cue.set(cue, 2)
		assert.equal(head.Material, roblox.Enum.Material.Neon)
		assert.equal(shaft.Color, normal)
		head.Color = original
		Cue.set(cue, 2, true)
		assert.truthy(head.Color ~= original)
		Cue.set(cue, 0)
		assert.equal(head.Material, roblox.Enum.Material.Metal)
		assert.equal(head.Color, original)
	end)

	t.test("charge and thrust use distinct surfaces on the same spear", function()
		local shaft, blade = roblox.Instance.new("Part"), roblox.Instance.new("Part")
		shaft.Name, blade.Name = "Shaft", "Blade"
		local thrust = Cue.new(5, shaft, { shaft, blade })
		local charge = Cue.new(7, shaft, { shaft, blade })
		assert.equal(#thrust.parts, 1)
		assert.equal(#charge.parts, 2)
		assert.truthy(thrust.accent ~= charge.accent)
		assert.equal(#Cue.new(1, shaft, { shaft }).parts, 1)
		Cue.set(nil, 1)
	end)
end
