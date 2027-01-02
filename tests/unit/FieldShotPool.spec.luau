--!strict

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local FieldMobLodRules = require("../../src/ReplicatedStorage/Shared/Rules/FieldMobLodRules")

local AUTHORED_LIFETIME = 0.13
local AUTHORED_WIDTH = roblox.NumberSequence.new(1, 0)
local AUTHORED_TRAIL_COLOR =
	roblox.ColorSequence.new(roblox.Color3.fromRGB(255, 250, 237), roblox.Color3.fromRGB(240, 73, 213))
local WHITE = roblox.Color3.fromRGB(255, 250, 237)
local GOLD = roblox.Color3.fromRGB(255, 185, 56)
local DARK_WEIGHT = roblox.Color3.fromRGB(35, 37, 63)

local function attachTrail(core: any)
	local trail = roblox.Instance.new("Trail")
	trail.Name = "ShotTrail"
	trail.Enabled = true
	trail.Lifetime = AUTHORED_LIFETIME
	trail.WidthScale = AUTHORED_WIDTH
	trail.Color = AUTHORED_TRAIL_COLOR
	trail.Parent = core
	return trail
end

local function makeBoltTemplate(): Model
	local model = roblox.Instance.new("Model")
	model.Name = "ShotBolt"
	local core = roblox.Instance.new("Part")
	core.Name = "Core"
	core.Color = WHITE
	core.CFrame = roblox.CFrame.new(5, 1, 8) * roblox.CFrame.Angles(0, math.pi / 2, 0)
	core.Parent = model
	local fin = roblox.Instance.new("Part")
	fin.Name = "Fin"
	fin.Color = roblox.Color3.fromRGB(240, 73, 213)
	fin.CFrame = core.CFrame * roblox.CFrame.new(0.5, 0, -1)
	fin.Parent = model
	local arrow = roblox.Instance.new("Part")
	arrow.Name = "Arrowhead"
	arrow.Color = GOLD
	arrow.CFrame = core.CFrame * roblox.CFrame.new(0.22, 0, -0.7)
	arrow.Parent = model
	attachTrail(core)
	model.PrimaryPart = core
	return model
end

local function makeProteinTemplate(): Model
	local model = roblox.Instance.new("Model")
	model.Name = "ShotProtein"
	local core = roblox.Instance.new("Part")
	core.Name = "Core"
	core.Color = WHITE
	core.Parent = model
	local fin = roblox.Instance.new("Part")
	fin.Name = "Fin"
	fin.Color = roblox.Color3.fromRGB(240, 73, 213)
	fin.CFrame = core.CFrame * roblox.CFrame.new(0.49, 0, 0.19)
	fin.Parent = model
	attachTrail(core)
	model.PrimaryPart = core
	return model
end

local function makeKettleTemplate(): Model
	local model = roblox.Instance.new("Model")
	model.Name = "ShotKettlebell"
	local weight = roblox.Instance.new("Part")
	weight.Name = "Weight"
	weight.Color = DARK_WEIGHT
	weight.Parent = model
	attachTrail(weight)
	model.PrimaryPart = weight
	return model
end

local function makeBrokenTemplate(): Model
	local model = roblox.Instance.new("Model")
	model.Name = "Broken"
	return model
end

local function fixture(capacity: number, onLanding: any?)
	local created = 0
	local prefabs = roblox.Instance.new("Folder")
	prefabs.Name = "Prefabs"
	local weapons = roblox.Instance.new("Folder")
	weapons.Name = "MonsterWeapon"
	weapons.Parent = prefabs
	makeBoltTemplate().Parent = weapons
	makeProteinTemplate().Parent = weapons
	makeKettleTemplate().Parent = weapons
	makeBrokenTemplate().Parent = weapons

	local replicatedStorage = {
		Shared = {
			Rules = {
				FieldMobLodRules = FieldMobLodRules,
			},
		},
		FindFirstChild = function(_, name: string)
			if name == "Prefabs" then
				return prefabs
			end
			return nil
		end,
	}
	local parent = roblox.Instance.new("Folder")
	parent.Name = "ShotPool"
	local env = {
		game = {
			GetService = function(_, name: string)
				if name == "ReplicatedStorage" then
					return replicatedStorage
				end
				error("unexpected service " .. name)
			end,
		},
		require = function(module: any)
			return module
		end,
		Instance = {
			new = function(className: string)
				created += 1
				return roblox.Instance.new(className)
			end,
		},
		Enum = roblox.Enum,
		Vector3 = roblox.Vector3,
		Vector2 = roblox.Vector2,
		Color3 = roblox.Color3,
		CFrame = roblox.CFrame,
		ColorSequence = roblox.ColorSequence,
		ColorSequenceKeypoint = roblox.ColorSequenceKeypoint,
		NumberRange = roblox.NumberRange,
		NumberSequence = roblox.NumberSequence,
		NumberSequenceKeypoint = roblox.NumberSequenceKeypoint,
		os = os,
		bit32 = bit32,
	}
	local assemblySource = fs.readFile("src/StarterPlayer/StarterPlayerScripts/Client/Systems/FieldVisualAssembly.luau")
	local assembly = luau.load(assemblySource, { environment = env, injectGlobals = true })()
	env.script = { Parent = { FieldVisualAssembly = assembly } }
	local source = fs.readFile("src/StarterPlayer/StarterPlayerScripts/Client/Systems/FieldShotPool.luau")
	local FieldShotPool = luau.load(source, { environment = env, injectGlobals = true })()
	local pool = FieldShotPool.new(parent, capacity, onLanding)
	return pool, parent, function()
		return created
	end, assembly
end

local function childCount(parent: Folder): number
	return #parent:GetChildren()
end

return function(t: any)
	local assert = t.assert

	t.test("missing prefab path reuses one fallback across 100 acquire/release cycles", function()
		local pool, parent, created = fixture(8)
		local first = pool:acquire("MonsterWeapon/Missing")
		assert.equal(first.Name, "MobProjectile")
		assert.equal(pool:activeCount(), 1)
		assert.equal(pool:retainedCount(), 0)
		pool:release(first)
		assert.equal(pool:activeCount(), 0)
		assert.equal(pool:retainedCount(), 1)
		local createdAfterFirst = created()
		for _ = 1, 99 do
			local part = pool:acquire("MonsterWeapon/Missing")
			assert.equal(part, first)
			pool:release(part)
		end
		assert.equal(created(), createdAfterFirst)
		assert.equal(pool:activeCount(), 0)
		assert.equal(pool:retainedCount(), 1)
		assert.equal(childCount(parent), 1)

		local empty = pool:acquire("")
		assert.equal(empty, first)
		pool:release(empty)
		assert.equal(created(), createdAfterFirst)
		assert.equal(pool:retainedCount(), 1)
	end)

	t.test("hammer head stays relative to a rotated shaft on a distant hand", function()
		local _, _, _, assembly = fixture(2)
		local cf = roblox.CFrame
		local hand = roblox.Instance.new("Part")
		hand.CFrame = cf.new(85, -460, 111) * cf.Angles(0.8, -0.4, 0.2)
		local shaft = roblox.Instance.new("Part")
		shaft.CFrame = cf.new(0, 0, -0.85) * cf.Angles(0, math.pi / 2, 0)
		local weight = roblox.Instance.new("Part")
		weight.CFrame = cf.new(0.78, 0, -2.15)
		local offset = shaft.CFrame:ToObjectSpace(weight.CFrame)
		local grip = roblox.Instance.new("Attachment")
		grip.CFrame = shaft.CFrame:ToObjectSpace(cf.Angles(-math.pi / 2, 0, 0))
		grip.Parent = shaft
		local handGrip = cf.new(0, -0.3, 0)
		assembly.mount(hand, shaft, { shaft, weight }, handGrip, grip)
		local weld = weight:FindFirstChild("FieldVisualWeld")
		assert.equal(weld.Part0, shaft)
		assert.equal(weld.Part1, weight)
		assert.near((weld.C0.Position - offset.Position).Magnitude, 0, 1e-4)
		assert.near((weld.C0.LookVector - offset.LookVector).Magnitude, 0, 1e-4)
		local joint = shaft:FindFirstChild("MobWeaponWeld")
		assert.equal(joint.Part0, hand)
		assert.equal(joint.Part1, shaft)
		assert.near(((shaft.CFrame * grip.CFrame).Position - (hand.CFrame * handGrip).Position).Magnitude, 0, 1e-4)
		assert.near(((shaft.CFrame * offset).Position - weight.CFrame.Position).Magnitude, 0, 1e-4)
	end)

	t.test("landing burst uses the disk center once and skips cancellation", function()
		local pool = fixture(3)
		local hits = 0
		local center = roblox.Vector3.new(35, -205, 90)
		pool.playImpact = function(_, position, floor)
			hits += 1
			assert.equal(floor, 15)
			assert.near((position - center).Magnitude, 0, 1e-5)
		end
		local disk = pool:acquireLanding(center, 5)
		pool:release(disk)
		assert.equal(hits, 0)
		assert.equal(pool:acquireLanding(center, 5), disk)
		pool:release(disk, 15)
		pool:release(disk, 15)
		pool:release(pool:acquire(""), 15)
		assert.equal(hits, 1)
		assert.equal(pool:activeCount(), 0)
		pool:destroy()
	end)

	t.test("custom landing cue replaces generic burst only on natural touchdown", function()
		local hits = 0
		local center = roblox.Vector3.new(9, 2, 3)
		local pool = fixture(2, function(position, floor)
			assert.equal(floor, 15)
			assert.near((position - center).Magnitude, 0, 1e-5)
			hits += 1
		end)
		pool.playImpact = function()
			error("duplicate burst")
		end
		local disk = pool:acquireLanding(center, 5)
		pool:release(disk)
		assert.equal(hits, 0)
		disk = pool:acquireLanding(center, 5)
		pool:release(disk, 15)
		pool:release(disk, 15)
		assert.equal(hits, 1)
		pool:destroy()
	end)

	t.test("rotated shot keeps authored fin offset through parking and reuse", function()
		local pool, _, created = fixture(2)
		local root = pool:acquire("MonsterWeapon/ShotBolt")
		local fin = root.Parent:FindFirstChild("Fin")
		local weld = fin:FindFirstChildOfClass("Weld")
		assert.truthy(weld ~= nil, "explicit offset required before parking")
		assert.equal(weld.Part0, root)
		assert.equal(weld.Part1, fin)
		assert.near(weld.C0.X, 0.5, 1e-5)
		assert.near(weld.C0.Z, -1, 1e-5)
		local count = created()
		for _ = 1, 20 do
			pool:release(root)
			assert.equal(pool:acquire("MonsterWeapon/ShotBolt"), root)
			assert.equal(fin:FindFirstChildOfClass("Weld"), weld)
			assert.equal(created(), count)
		end
		pool:destroy()
	end)

	t.test("valid prefabs keep a separate pool from fallback shots", function()
		local pool, parent, created = fixture(8)
		local bolt = pool:acquire("MonsterWeapon/ShotBolt")
		assert.equal(bolt.Name, "Core")
		pool:release(bolt)
		local fallback = pool:acquire("MonsterWeapon/Missing")
		assert.equal(fallback.Name, "MobProjectile")
		assert.truthy(fallback ~= bolt)
		pool:release(fallback)
		local boltAgain = pool:acquire("MonsterWeapon/ShotBolt")
		assert.equal(boltAgain, bolt)
		pool:release(boltAgain)
		assert.equal(pool:retainedCount(), 2)
		assert.equal(childCount(parent), 2)
		assert.truthy(created() >= 2)
	end)

	t.test("prefabs without a PrimaryPart share the empty fallback pool", function()
		local pool, _, created = fixture(8)
		local first = pool:acquire("")
		pool:release(first)
		local createdAfterFirst = created()
		local broken = pool:acquire("MonsterWeapon/Broken")
		assert.equal(broken, first)
		pool:release(broken)
		assert.equal(created(), createdAfterFirst)
		assert.equal(pool:retainedCount(), 1)
	end)

	t.test("release parks within capacity and overflow is destroyed", function()
		local pool, parent = fixture(2)
		local a = pool:acquire("MonsterWeapon/Missing")
		local b = pool:acquire("MonsterWeapon/Missing")
		local c = pool:acquire("MonsterWeapon/Missing")
		assert.equal(pool:activeCount(), 3)
		assert.equal(pool:retainedCount(), 0)
		pool:release(a)
		pool:release(b)
		pool:release(c)
		assert.equal(pool:activeCount(), 0)
		assert.equal(pool:retainedCount(), 2)
		assert.equal(childCount(parent), 2)
	end)

	t.test("destroy blocks later acquire from creating new shots", function()
		local pool, parent, created = fixture(4)
		local part = pool:acquire("MonsterWeapon/Missing")
		pool:release(part)
		pool:destroy()
		assert.equal(pool:activeCount(), 0)
		assert.equal(pool:retainedCount(), 0)
		assert.equal(childCount(parent), 0)
		local createdAfterDestroy = created()
		assert.throws(function()
			pool:acquire("MonsterWeapon/Missing")
		end, "destroyed")
		assert.throws(function()
			pool:acquireLanding(roblox.Vector3.new(0, 0, 0), 4)
		end, "destroyed")
		assert.equal(created(), createdAfterDestroy)
		assert.equal(childCount(parent), 0)
	end)

	t.test("reuse clears trails and LOD still hides distant tails", function()
		local pool = fixture(4)
		local bolt = pool:acquire("MonsterWeapon/ShotBolt")
		local trail = bolt:FindFirstChild("ShotTrail")
		assert.truthy(trail ~= nil)
		pool:enableAfterPlace(bolt)
		assert.equal(trail.Enabled, true)
		pool:applyLod(bolt, 80)
		assert.equal(trail.Enabled, true)
		local fin = bolt.Parent:FindFirstChild("Fin")
		assert.truthy(fin ~= nil)
		assert.equal(fin.Transparency, 1)
		pool:applyLod(bolt, 200)
		assert.equal(trail.Enabled, false)
		pool:release(bolt)
		assert.equal(trail.Enabled, false)
		local reused = pool:acquire("MonsterWeapon/ShotBolt")
		assert.equal(reused, bolt)
		assert.equal(trail.Enabled, false)
		pool:enableAfterPlace(reused)
		assert.equal(trail.Enabled, true)
		pool:applyLod(reused, 20)
		assert.equal(fin.Transparency, 0)
		assert.equal(trail.Enabled, true)
	end)

	t.test("FieldShotPool.acquire uses the shared resolveShotAcquire planner", function()
		local source = fs.readFile("src/StarterPlayer/StarterPlayerScripts/Client/Systems/FieldShotPool.luau")
		assert.truthy(string.find(source, "FieldMobLodRules.resolveShotAcquire", 1, true) ~= nil)
		assert.truthy(string.find(source, '"Missing"', 1, true) ~= nil)
		assert.truthy(string.find(source, "FieldShotPool is destroyed", 1, true) ~= nil)
	end)

	local function trailOf(root: any)
		return root:FindFirstChild("ShotTrail")
	end

	local function widthHead(trail: any): number
		return trail.WidthScale.Keypoints[1].Value
	end

	local function colorAt(trail: any, index: number)
		return trail.Color.Keypoints[index].Value
	end

	local function hexClose(color: any, hex: string): boolean
		local value = tonumber(hex, 16) :: number
		local r = bit32.rshift(value, 16)
		local g = bit32.band(bit32.rshift(value, 8), 255)
		local b = bit32.band(value, 255)
		return math.abs(color.R * 255 - r) < 1.5
			and math.abs(color.G * 255 - g) < 1.5
			and math.abs(color.B * 255 - b) < 1.5
	end

	local function assemblyCounts(root: any): (number, number)
		local owner = root.Parent
		local parts = if owner:IsA("BasePart") then 1 else 0
		local welds = 0
		for _, descendant in owner:GetDescendants() do
			if descendant:IsA("BasePart") then
				parts += 1
			elseif descendant:IsA("Weld") then
				welds += 1
			end
		end
		return parts, welds
	end

	t.test("shot styles tint trails by weapon while keeping core, gold heads and floor fins", function()
		local pool = fixture(6)
		local protein = pool:acquire("MonsterWeapon/ShotProtein")
		pool:applyShotStyle(protein, "MonsterWeapon/ShotProtein", 1, 32, false)
		assert.truthy(hexClose(protein.Color, "FFFAED"))
		assert.truthy(hexClose(protein.Parent:FindFirstChild("Fin").Color, "95E640"))
		local proteinTrail = trailOf(protein)
		assert.truthy(hexClose(colorAt(proteinTrail, 1), "FFFAED"))
		assert.truthy(hexClose(colorAt(proteinTrail, 2), "61EEFF"))
		assert.truthy(hexClose(colorAt(proteinTrail, 3), "95E640"))
		assert.near(proteinTrail.Lifetime, math.clamp(3.8 / 32, 0.05, 0.18), 1e-6)
		assert.near(widthHead(proteinTrail), 1.25, 1e-5)

		local bolt = pool:acquire("MonsterWeapon/ShotBolt")
		pool:applyShotStyle(bolt, "MonsterWeapon/ShotBolt", 4, 40, false)
		assert.truthy(hexClose(bolt.Color, "FFFAED"))
		assert.truthy(hexClose(bolt.Parent:FindFirstChild("Fin").Color, "C593FF"))
		assert.truthy(hexClose(bolt.Parent:FindFirstChild("Arrowhead").Color, "FFB938"))
		local boltTrail = trailOf(bolt)
		assert.truthy(hexClose(colorAt(boltTrail, 2), "FFBE46"))
		assert.truthy(hexClose(colorAt(boltTrail, 3), "C593FF"))
		assert.near(boltTrail.Lifetime, math.clamp(6 / 40, 0.05, 0.18), 1e-6)
		assert.near(widthHead(boltTrail), 1.05, 1e-5)

		local kettle = pool:acquire("MonsterWeapon/ShotKettlebell")
		pool:applyShotStyle(kettle, "MonsterWeapon/ShotKettlebell", 15, 28, false)
		assert.truthy(hexClose(kettle.Color, "23253F"))
		local kettleTrail = trailOf(kettle)
		assert.truthy(hexClose(colorAt(kettleTrail, 2), "FF536D"))
		assert.truthy(hexClose(colorAt(kettleTrail, 3), "F049D5"))
		assert.near(kettleTrail.Lifetime, math.clamp(3 / 28, 0.05, 0.18), 1e-6)
		assert.near(widthHead(kettleTrail), 1.15, 1e-5)
		pool:destroy()
	end)

	t.test("fallback paths keep authored trail defaults and invalid speed restores lifetime", function()
		local pool = fixture(4)
		local fallback = pool:acquire("MonsterWeapon/Missing")
		pool:applyShotStyle(fallback, "MonsterWeapon/Missing", 1, 32, false)
		assert.equal(fallback.Name, "MobProjectile")
		assert.truthy(hexClose(fallback.Color, "FFFAED"))

		local bolt = pool:acquire("MonsterWeapon/ShotBolt")
		local trail = trailOf(bolt)
		pool:applyShotStyle(bolt, "MonsterWeapon/ShotBolt", 1, 0, false)
		assert.near(trail.Lifetime, AUTHORED_LIFETIME, 1e-6)
		pool:applyShotStyle(bolt, "MonsterWeapon/ShotBolt", 1, 0 / 0, false)
		assert.near(trail.Lifetime, AUTHORED_LIFETIME, 1e-6)
		pool:applyShotStyle(bolt, "MonsterWeapon/ShotBolt", 1, math.huge, false)
		assert.near(trail.Lifetime, AUTHORED_LIFETIME, 1e-6)
		pool:applyShotStyle(bolt, "", 1, 40, false)
		assert.near(trail.Lifetime, AUTHORED_LIFETIME, 1e-6)
		assert.near(widthHead(trail), 1, 1e-5)
		pool:destroy()
	end)

	t.test("reduced VFX halves trail length and keeps the kettlebell danger disk", function()
		local pool = fixture(4)
		local protein = pool:acquire("MonsterWeapon/ShotProtein")
		pool:applyShotStyle(protein, "MonsterWeapon/ShotProtein", 7, 32, true)
		assert.near(trailOf(protein).Lifetime, math.clamp(1.9 / 32, 0.05, 0.18), 1e-6)
		assert.near(widthHead(trailOf(protein)), 1.25, 1e-5)

		local disk = pool:acquireLanding(roblox.Vector3.new(4, 2, 8), 5)
		assert.near(disk.Size.Y, 10, 1e-5)
		assert.near(disk.Size.Z, 10, 1e-5)
		pool:applyLod(disk, 200)
		assert.equal(disk.LocalTransparencyModifier, 0)
		assert.truthy(disk.Transparency < 1)
		pool:destroy()
	end)

	t.test("styled shots still honor 75/140 LOD and floor switches retint fins", function()
		local pool = fixture(4)
		local bolt = pool:acquire("MonsterWeapon/ShotBolt")
		pool:applyShotStyle(bolt, "MonsterWeapon/ShotBolt", 1, 40, false)
		pool:enableAfterPlace(bolt)
		pool:applyLod(bolt, 75)
		assert.equal(trailOf(bolt).Enabled, true)
		assert.equal(bolt.Parent:FindFirstChild("Fin").Transparency, 0)
		pool:applyLod(bolt, 75.01)
		assert.equal(trailOf(bolt).Enabled, true)
		assert.equal(bolt.Parent:FindFirstChild("Fin").Transparency, 1)
		pool:applyLod(bolt, 140)
		assert.equal(trailOf(bolt).Enabled, true)
		pool:applyLod(bolt, 140.01)
		assert.equal(trailOf(bolt).Enabled, false)
		assert.equal(bolt.LocalTransparencyModifier, 0)

		pool:applyShotStyle(bolt, "MonsterWeapon/ShotBolt", 10, 40, false)
		assert.truthy(hexClose(bolt.Parent:FindFirstChild("Fin").Color, "FF543A"))
		assert.truthy(hexClose(colorAt(trailOf(bolt), 2), "FFBE46"))
		assert.truthy(hexClose(colorAt(trailOf(bolt), 3), "FF543A"))
		assert.truthy(hexClose(bolt.Color, "FFFAED"))
		pool:destroy()
	end)

	t.test("100 mixed acquire/release cycles restore authored style without growing assemblies", function()
		local pool, _, created = fixture(8)
		local paths = {
			"MonsterWeapon/ShotProtein",
			"MonsterWeapon/ShotBolt",
			"MonsterWeapon/ShotKettlebell",
			"MonsterWeapon/Missing",
		}
		local speeds = { 32, 40, 28, 16 }
		local floors = { 1, 4, 7, 15 }
		local roots: { [string]: any } = {}
		local baselineParts: { [string]: number } = {}
		local baselineWelds: { [string]: number } = {}
		local createdAfterWarmup = 0

		for index, path in paths do
			local root = pool:acquire(path)
			pool:applyShotStyle(root, path, floors[index], speeds[index], index % 2 == 0)
			pool:enableAfterPlace(root)
			roots[path] = root
			local parts, welds = assemblyCounts(root)
			baselineParts[path] = parts
			baselineWelds[path] = welds
			pool:release(root)
		end
		local disk = pool:acquireLanding(roblox.Vector3.new(1, 2, 3), 4.5)
		assert.near(disk.Size.Y, 9, 1e-5)
		pool:release(disk)
		createdAfterWarmup = created()

		for cycle = 1, 100 do
			local path = paths[(cycle % #paths) + 1]
			local root = pool:acquire(path)
			if roots[path] ~= nil then
				assert.equal(root, roots[path])
			end
			local trail = trailOf(root)
			if trail ~= nil then
				assert.near(trail.Lifetime, AUTHORED_LIFETIME, 1e-6)
				assert.near(widthHead(trail), 1, 1e-5)
				assert.equal(trail.Enabled, false)
			end
			if path ~= "MonsterWeapon/Missing" then
				local parts, welds = assemblyCounts(root)
				assert.equal(parts, baselineParts[path])
				assert.equal(welds, baselineWelds[path])
			end
			local reduced = cycle % 3 == 0
			pool:applyShotStyle(root, path, floors[(cycle % #floors) + 1], speeds[(cycle % #speeds) + 1], reduced)
			if trail ~= nil and path ~= "MonsterWeapon/Missing" then
				local style = FieldMobLodRules.shotStyle(path, reduced)
				local speed = speeds[(cycle % #speeds) + 1]
				assert.near(trail.Lifetime, math.clamp(style.trailStuds / speed, 0.05, 0.18), 1e-6)
				assert.near(widthHead(trail), style.widthScale, 1e-5)
			end
			pool:enableAfterPlace(root)
			pool:applyLod(root, if cycle % 2 == 0 then 20 else 160)
			pool:release(root)

			local landing = pool:acquireLanding(roblox.Vector3.new(cycle, 0, 0), 4.5)
			assert.near(landing.Size.Y, 9, 1e-5)
			assert.near(landing.Size.Z, 9, 1e-5)
			pool:release(landing)
		end

		assert.equal(created(), createdAfterWarmup)
		assert.equal(pool:activeCount(), 0)
		for _, path in paths do
			local root = pool:acquire(path)
			local trail = trailOf(root)
			if trail ~= nil then
				assert.near(trail.Lifetime, AUTHORED_LIFETIME, 1e-6)
				assert.near(widthHead(trail), 1, 1e-5)
			end
			if path == "MonsterWeapon/ShotBolt" then
				assert.truthy(hexClose(root.Color, "FFFAED"))
				assert.truthy(hexClose(root.Parent:FindFirstChild("Arrowhead").Color, "FFB938"))
			elseif path == "MonsterWeapon/ShotKettlebell" then
				assert.truthy(hexClose(root.Color, "23253F"))
			end
			pool:release(root)
		end
		pool:destroy()
	end)

	t.test("controller applies shot style before trails and keeps lob spin plus parabola", function()
		local source = fs.readFile("src/StarterPlayer/StarterPlayerScripts/Client/FieldMobController.client.luau")
		assert.truthy(string.find(source, "applyShotStyle", 1, true) ~= nil)
		assert.truthy(string.find(source, "reducedVfx", 1, true) ~= nil)
		assert.truthy(string.find(source, "32 * t * (1 - t) - 2.75 * t", 1, true) ~= nil)
		assert.truthy(string.find(source, "CFrame.Angles(-2 * math.pi * t, 0, 0)", 1, true) ~= nil)
		assert.truthy(string.find(source, "MAX_PROJECTILES = 128", 1, true) ~= nil)
		local poolSource = fs.readFile("src/StarterPlayer/StarterPlayerScripts/Client/Systems/FieldShotPool.luau")
		assert.truthy(string.find(poolSource, "GetDescendants", 1, true) ~= nil)
		local applyStyleAt = string.find(poolSource, "function FieldShotPool.applyShotStyle", 1, true)
		local applyLodAt = string.find(poolSource, "function FieldShotPool.applyLod", 1, true)
		assert.truthy(applyStyleAt ~= nil)
		assert.truthy(applyLodAt ~= nil)
		local styleBody = string.sub(poolSource, applyStyleAt :: number, (applyLodAt :: number) - 1)
		assert.falsy(string.find(styleBody, "GetDescendants", 1, true) ~= nil)
		assert.falsy(string.find(styleBody, "Instance.new", 1, true) ~= nil)
		local lodBody = string.sub(poolSource, applyLodAt :: number)
		local enableAt = string.find(lodBody, "function FieldShotPool.enableAfterPlace", 1, true)
		assert.truthy(enableAt ~= nil)
		lodBody = string.sub(lodBody, 1, (enableAt :: number) - 1)
		assert.falsy(string.find(lodBody, "GetDescendants", 1, true) ~= nil)
		assert.falsy(string.find(lodBody, "Instance.new", 1, true) ~= nil)
	end)
end
