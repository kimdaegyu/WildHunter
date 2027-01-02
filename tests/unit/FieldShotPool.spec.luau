--!strict

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local FieldMobLodRules = require("../../src/ReplicatedStorage/Shared/Rules/FieldMobLodRules")

local function makeBoltTemplate(): Model
	local model = roblox.Instance.new("Model")
	model.Name = "ShotBolt"
	local core = roblox.Instance.new("Part")
	core.Name = "Core"
	core.Parent = model
	local fin = roblox.Instance.new("Part")
	fin.Name = "Fin"
	fin.Parent = model
	local trail = roblox.Instance.new("Trail")
	trail.Name = "ShotTrail"
	trail.Enabled = true
	trail.Parent = core
	model.PrimaryPart = core
	return model
end

local function makeBrokenTemplate(): Model
	local model = roblox.Instance.new("Model")
	model.Name = "Broken"
	return model
end

local function fixture(capacity: number)
	local created = 0
	local prefabs = roblox.Instance.new("Folder")
	prefabs.Name = "Prefabs"
	local weapons = roblox.Instance.new("Folder")
	weapons.Name = "MonsterWeapon"
	weapons.Parent = prefabs
	makeBoltTemplate().Parent = weapons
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
		NumberRange = roblox.NumberRange,
		NumberSequence = roblox.NumberSequence,
		os = os,
		bit32 = bit32,
	}
	local source = fs.readFile("src/StarterPlayer/StarterPlayerScripts/Client/Systems/FieldShotPool.luau")
	local FieldShotPool = luau.load(source, { environment = env, injectGlobals = true })()
	local pool = FieldShotPool.new(parent, capacity)
	return pool, parent, function()
		return created
	end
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
end
