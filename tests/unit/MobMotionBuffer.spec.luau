--!strict

local MobMotionBuffer = require("../../src/ReplicatedStorage/Shared/Util/MobMotionBuffer")

local function sampleAt(
	time: number,
	x: number,
	y: number,
	z: number,
	yawRad: number,
	hpRatio: number,
	state: MobMotionBuffer.MobVisualState
): MobMotionBuffer.Sample
	return {
		time = time,
		x = x,
		y = y,
		z = z,
		yawRad = yawRad,
		hpRatio = hpRatio,
		state = state,
	}
end

local function angleDistance(fromRad: number, toRad: number): number
	local delta = (toRad - fromRad + math.pi) % (math.pi * 2) - math.pi
	return math.abs(delta)
end

return function(t: any)
	local assert = t.assert

	t.test(
		"weapon warning stays tied to the first snapshot of the attack across interpolation and sequence wrap",
		function()
			local h = MobMotionBuffer.push(nil, 1, 1, 0, 0, 0, 0, 1, "Attack", 255)
			for i = 1, 10 do
				h = MobMotionBuffer.push(h, 1, 1 + i / 10, 0, 0, 0, 0, 1, "Attack", 255)
			end
			for _, at in { 1.4, 1.85, 2.2 } do
				local pose = MobMotionBuffer.sample(h, at)
				assert.equal(pose.attackObservedAt, 1)
				assert.falsy(MobMotionBuffer.inWindup(pose, 2.2, 0.6))
			end
			h = MobMotionBuffer.push(h, 1, 3, 0, 0, 0, 0, 1, "Attack", 0)
			local wrapped = MobMotionBuffer.sample(h, 3)
			assert.truthy(MobMotionBuffer.inWindup(wrapped, 3.1, 0.5))
			assert.falsy(MobMotionBuffer.inWindup(wrapped, 3.5, 0.5))
			assert.falsy(MobMotionBuffer.inWindup(wrapped, 2.9, 0.5))
			h = MobMotionBuffer.push(h, 1, 4, 0, 0, 0, 0, 0, "Dead", 0)
			assert.equal(MobMotionBuffer.sample(h, 4).attackObservedAt, nil)
			h = MobMotionBuffer.push(h, 1, 5, 0, 0, 0, 0, 1, "Attack", 0)
			assert.equal(MobMotionBuffer.sample(h, 5).attackObservedAt, 5)
		end
	)

	t.test("push caps history, ignores stale packets, and snaps Dead to Alive respawns", function()
		local history: MobMotionBuffer.History? = nil
		local reset = false
		for index = 1, 10 do
			history, reset = MobMotionBuffer.push(history, 3, index, index * 2, 1, -index, 0.2, 1, "Chase")
		end
		assert.equal(reset, false)
		assert.truthy(history ~= nil)
		local capped = history :: MobMotionBuffer.History
		assert.equal(MobMotionBuffer.MAX_HISTORY_SAMPLES, 8)
		assert.equal(#capped.samples, 8)
		assert.equal(capped.samples[1].time, 3)
		assert.equal(capped.samples[#capped.samples].time, 10)
		assert.equal(capped.revision, 3)

		local beforeCount = #capped.samples
		local beforeTime = capped.samples[#capped.samples].time
		local staleTime, staleReset = MobMotionBuffer.push(capped, 3, beforeTime, 99, 0, 0, 0, 1, "Idle")
		assert.equal(staleReset, false)
		assert.equal(#staleTime.samples, beforeCount)
		assert.equal(staleTime.samples[#staleTime.samples].x, capped.samples[#capped.samples].x)
		assert.equal(#capped.samples, beforeCount)

		local older, olderReset = MobMotionBuffer.push(capped, 2, 100, 4, 0, 0, 0, 1, "Idle")
		assert.equal(olderReset, false)
		assert.equal(older.revision, 3)
		assert.equal(#older.samples, beforeCount)
		assert.equal(capped.revision, 3)

		local bumped, bumpReset = MobMotionBuffer.push(capped, 4, 1, 8, 2, 3, 0.4, 0.5, "Idle")
		assert.equal(bumpReset, true)
		assert.equal(bumped.revision, 4)
		assert.equal(#bumped.samples, 1)
		assert.equal(bumped.samples[1].x, 8)
		assert.equal(#capped.samples, beforeCount)

		local deadHistory, _deadReset = MobMotionBuffer.push(nil, 4, 5, 40, 0, 12, 0, 0, "Dead")
		local respawned, respawnReset = MobMotionBuffer.push(deadHistory, 4, 6, 1, 3, 2, 0.1, 1, "Idle")
		assert.equal(respawnReset, true)
		assert.equal(#respawned.samples, 1)
		assert.equal(respawned.samples[1].x, 1)
		assert.equal(respawned.samples[1].state, "Idle")
		assert.equal(deadHistory.samples[1].x, 40)
		assert.equal(deadHistory.samples[1].state, "Dead")
	end)

	t.test("sample interpolates pose, takes the short yaw arc, and clamps before the first stamp", function()
		local history: MobMotionBuffer.History? = nil
		history = MobMotionBuffer.push(history, 1, 0, 0, 2, 4, math.rad(-170), 1, "Idle")
		history = MobMotionBuffer.push(history, 1, 1, 10, 6, 8, math.rad(170), 0.2, "Chase")
		local stored = history :: MobMotionBuffer.History

		local early = MobMotionBuffer.sample(stored, -4, 0.15)
		assert.truthy(early ~= nil)
		local clamped = early :: MobMotionBuffer.SampledPose
		assert.equal(clamped.x, 0)
		assert.equal(clamped.y, 2)
		assert.equal(clamped.z, 4)
		assert.equal(clamped.state, "Idle")

		local mid = MobMotionBuffer.sample(stored, 0.25, 0.15)
		assert.truthy(mid ~= nil)
		local pose = mid :: MobMotionBuffer.SampledPose
		assert.near(pose.x, 2.5, 1e-6)
		assert.near(pose.y, 3, 1e-6)
		assert.near(pose.z, 5, 1e-6)
		assert.near(pose.hpRatio, 0.8, 1e-6)
		assert.equal(pose.state, "Chase")
		local yawPose = MobMotionBuffer.sample(stored, 0.5, 0.15)
		assert.truthy(yawPose ~= nil)
		local yaw = (yawPose :: MobMotionBuffer.SampledPose).yawRad
		assert.near(angleDistance(yaw, math.pi), 0, 1e-4)
		assert.truthy(angleDistance(yaw, 0) > 1)
		assert.equal(stored.samples[1].x, 0)
		assert.near(stored.samples[1].yawRad, math.rad(-170), 1e-9)
	end)

	t.test("sample extrapolates inside the gap cap and refuses dead or long gaps", function()
		local moving: MobMotionBuffer.History = {
			revision = 1,
			samples = {
				sampleAt(0, 0, 1, 2, 0.3, 1, "Chase"),
				sampleAt(0.2, 2, 1, 6, 0.3, 0.5, "Chase"),
			},
		}
		local inside = MobMotionBuffer.sample(moving, 0.3, 0.15)
		assert.truthy(inside ~= nil)
		local stepped = inside :: MobMotionBuffer.SampledPose
		assert.near(stepped.x, 3, 1e-6)
		assert.near(stepped.y, 1, 1e-6)
		assert.near(stepped.z, 8, 1e-6)
		assert.equal(stepped.yawRad, 0.3)
		assert.equal(stepped.hpRatio, 0.5)
		assert.equal(stepped.state, "Chase")

		local capped = MobMotionBuffer.sample(moving, 5, 0.15)
		local atCap = MobMotionBuffer.sample(moving, 0.35, 0.15)
		assert.truthy(capped ~= nil and atCap ~= nil)
		assert.near((capped :: MobMotionBuffer.SampledPose).x, (atCap :: MobMotionBuffer.SampledPose).x, 1e-6)
		assert.near((capped :: MobMotionBuffer.SampledPose).x, 3.5, 1e-6)

		local gapped: MobMotionBuffer.History = {
			revision = 1,
			samples = {
				sampleAt(0, 0, 0, 0, 0, 1, "Chase"),
				sampleAt(0.5, 10, 0, 0, 0, 1, "Chase"),
			},
		}
		local held = MobMotionBuffer.sample(gapped, 0.8, 0.15)
		assert.truthy(held ~= nil)
		assert.equal((held :: MobMotionBuffer.SampledPose).x, 10)

		local deadLatest: MobMotionBuffer.History = {
			revision = 1,
			samples = {
				sampleAt(0, 0, 0, 0, 0, 0.4, "Chase"),
				sampleAt(0.1, 5, 2, 1, 0.2, 0, "Dead"),
			},
		}
		local deadPose = MobMotionBuffer.sample(deadLatest, 0.4, 0.15)
		assert.truthy(deadPose ~= nil)
		assert.equal((deadPose :: MobMotionBuffer.SampledPose).x, 5)
		assert.equal((deadPose :: MobMotionBuffer.SampledPose).state, "Dead")

		local deadBlend = MobMotionBuffer.sample(deadLatest, 0.05, 0.15)
		assert.truthy(deadBlend ~= nil)
		assert.equal((deadBlend :: MobMotionBuffer.SampledPose).x, 5)
		assert.equal((deadBlend :: MobMotionBuffer.SampledPose).state, "Dead")

		local afterDead: MobMotionBuffer.History = {
			revision = 1,
			samples = {
				sampleAt(0, 0, 0, 0, 0, 0, "Dead"),
				sampleAt(0.1, 4, 0, 0, 0, 1, "Idle"),
			},
		}
		local snapped = MobMotionBuffer.sample(afterDead, 0.4, 0.15)
		assert.truthy(snapped ~= nil)
		assert.equal((snapped :: MobMotionBuffer.SampledPose).x, 4)
		assert.equal((snapped :: MobMotionBuffer.SampledPose).state, "Idle")
	end)

	t.test("rejects nil history and non-finite inputs without mutating the caller", function()
		assert.equal(MobMotionBuffer.sample(nil, 1, 0.15), nil)
		local blank, blankReset = MobMotionBuffer.push(nil, 0 / 0, 1, 1, 1, 1, 0, 1, "Idle")
		assert.equal(blankReset, false)
		assert.equal(blank.revision, 0)
		assert.equal(#blank.samples, 0)
		assert.equal(MobMotionBuffer.lerpAngle(0 / 0, 1, 0.5), 0)
		assert.equal(MobMotionBuffer.lerpAngle(0, math.huge, 0.5), 0)

		local seeded = MobMotionBuffer.push(nil, 1, 1, 3, 4, 5, 0.25, 2, "Idle")
		local original = seeded :: MobMotionBuffer.History
		local originalSamples = original.samples
		local poisoned, accepted = MobMotionBuffer.push(original, math.huge, 2, 9, 9, 9, 0, 1, "Chase")
		assert.equal(accepted, false)
		assert.truthy(poisoned.samples ~= originalSamples)
		assert.equal(#originalSamples, 1)
		assert.equal(originalSamples[1].x, 3)
		assert.equal(original.revision, 1)

		local sanitized, didReset = MobMotionBuffer.push(nil, 1, 2, 0 / 0, math.huge, -math.huge, 0 / 0, -4, "Idle")
		assert.equal(didReset, true)
		assert.equal(sanitized.samples[1].x, 0)
		assert.equal(sanitized.samples[1].y, 0)
		assert.equal(sanitized.samples[1].z, 0)
		assert.equal(sanitized.samples[1].yawRad, 0)
		assert.equal(sanitized.samples[1].hpRatio, 0)

		local emptyHistory: MobMotionBuffer.History = { revision = 2, samples = {} }
		assert.equal(MobMotionBuffer.sample(emptyHistory, 0 / 0, 0.15), nil)
		assert.equal(MobMotionBuffer.sample(emptyHistory, 1, 0.15), nil)
	end)

	t.test("preserves attackSeq without interpolating it", function()
		local history: MobMotionBuffer.History? = nil
		history = MobMotionBuffer.push(history, 1, 0, 0, 0, 0, 0, 1, "Attack", 3)
		history = MobMotionBuffer.push(history, 1, 1, 10, 0, 0, 0, 0.5, "Attack", 9)
		local stored = history :: MobMotionBuffer.History
		assert.equal(stored.samples[1].attackSeq, 3)
		assert.equal(stored.samples[2].attackSeq, 9)

		local mid = MobMotionBuffer.sample(stored, 0.4, 0.15)
		assert.truthy(mid ~= nil)
		assert.equal((mid :: MobMotionBuffer.SampledPose).attackSeq, 9)
		assert.near((mid :: MobMotionBuffer.SampledPose).x, 4, 1e-6)

		local omitted: MobMotionBuffer.History? = nil
		omitted = MobMotionBuffer.push(omitted, 1, 0, 1, 1, 1, 0, 1, "Idle")
		local pose = MobMotionBuffer.sample(omitted, 0, 0.15)
		assert.truthy(pose ~= nil)
		assert.equal((pose :: MobMotionBuffer.SampledPose).attackSeq, 0)

		local extrapolated = MobMotionBuffer.sample(stored, 1.1, 0.15)
		assert.truthy(extrapolated ~= nil)
		assert.equal((extrapolated :: MobMotionBuffer.SampledPose).attackSeq, 9)
	end)

	t.test("isWalking uses XZ speed, ignores yaw and Y, and rejects stationary Chase", function()
		local stationary: MobMotionBuffer.History? = nil
		stationary = MobMotionBuffer.push(stationary, 1, 0, 4, 2, 6, 0, 1, "Chase")
		stationary = MobMotionBuffer.push(stationary, 1, 0.1, 4, 2, 6, 0.4, 1, "Chase")
		assert.falsy(MobMotionBuffer.isWalking(stationary :: MobMotionBuffer.History, 0.05, false))
		assert.falsy(MobMotionBuffer.isWalking(stationary :: MobMotionBuffer.History, 0.05, true))

		local turned: MobMotionBuffer.History? = nil
		turned = MobMotionBuffer.push(turned, 1, 0, 1, 3, 2, 0, 1, "Chase")
		turned = MobMotionBuffer.push(turned, 1, 0.1, 1, 3, 2, math.pi, 1, "Chase")
		assert.falsy(MobMotionBuffer.isWalking(turned :: MobMotionBuffer.History, 0.08, false))

		local hopped: MobMotionBuffer.History? = nil
		hopped = MobMotionBuffer.push(hopped, 1, 0, 0, 0, 0, 0, 1, "Chase")
		hopped = MobMotionBuffer.push(hopped, 1, 0.1, 0, 4, 0, 0, 1, "Chase")
		assert.falsy(MobMotionBuffer.isWalking(hopped :: MobMotionBuffer.History, 0.05, false))

		local moving: MobMotionBuffer.History? = nil
		moving = MobMotionBuffer.push(moving, 1, 0, 0, 0, 0, 0, 1, "Chase")
		moving = MobMotionBuffer.push(moving, 1, 0.1, 0.8, 9, 0, 1.2, 1, "Chase")
		assert.truthy(MobMotionBuffer.isWalking(moving :: MobMotionBuffer.History, 0.05, false))
		assert.equal((moving :: MobMotionBuffer.History).samples[2].y, 9)
	end)

	t.test("isWalking starts at 1.0 stud/s, keeps above 0.5, and ignores jitter", function()
		local startEqual: MobMotionBuffer.History? = nil
		startEqual = MobMotionBuffer.push(startEqual, 1, 0, 0, 0, 0, 0, 1, "Chase")
		startEqual = MobMotionBuffer.push(startEqual, 1, 0.1, 0.1, 0, 0, 0, 1, "Chase")
		assert.truthy(MobMotionBuffer.isWalking(startEqual :: MobMotionBuffer.History, 0.05, false))

		local startBelow: MobMotionBuffer.History? = nil
		startBelow = MobMotionBuffer.push(startBelow, 1, 0, 0, 0, 0, 0, 1, "Chase")
		startBelow = MobMotionBuffer.push(startBelow, 1, 0.1, 0.099, 0, 0, 0, 1, "Chase")
		assert.falsy(MobMotionBuffer.isWalking(startBelow :: MobMotionBuffer.History, 0.05, false))

		local keepEqual: MobMotionBuffer.History? = nil
		keepEqual = MobMotionBuffer.push(keepEqual, 1, 0, 0, 0, 0, 0, 1, "Chase")
		keepEqual = MobMotionBuffer.push(keepEqual, 1, 0.1, 0.05, 0, 0, 0, 1, "Chase")
		assert.falsy(MobMotionBuffer.isWalking(keepEqual :: MobMotionBuffer.History, 0.05, true))
		assert.falsy(MobMotionBuffer.isWalking(keepEqual :: MobMotionBuffer.History, 0.05, false))

		local keepAbove: MobMotionBuffer.History? = nil
		keepAbove = MobMotionBuffer.push(keepAbove, 1, 0, 0, 0, 0, 0, 1, "Chase")
		keepAbove = MobMotionBuffer.push(keepAbove, 1, 0.1, 0.0501, 0, 0, 0, 1, "Chase")
		assert.truthy(MobMotionBuffer.isWalking(keepAbove :: MobMotionBuffer.History, 0.05, true))
		assert.falsy(MobMotionBuffer.isWalking(keepAbove :: MobMotionBuffer.History, 0.05, false))

		local jitter: MobMotionBuffer.History? = nil
		jitter = MobMotionBuffer.push(jitter, 1, 0, 2, 0, 3, 0, 1, "Chase")
		jitter = MobMotionBuffer.push(jitter, 1, 0.1, 2.02, 0, 3.01, 0.2, 1, "Chase")
		assert.falsy(MobMotionBuffer.isWalking(jitter :: MobMotionBuffer.History, 0.04, false))
		assert.falsy(MobMotionBuffer.isWalking(jitter :: MobMotionBuffer.History, 0.04, true))
	end)

	t.test("isWalking handles walk-stop-resume, 10 Hz and 5 Hz samples, and bounded extrapolation", function()
		local history: MobMotionBuffer.History? = nil
		history = MobMotionBuffer.push(history, 1, 0, 0, 0, 0, 0, 1, "Chase")
		history = MobMotionBuffer.push(history, 1, 0.1, 0.8, 0, 0, 0, 1, "Chase")
		assert.truthy(MobMotionBuffer.isWalking(history :: MobMotionBuffer.History, 0.08, false))
		history = MobMotionBuffer.push(history, 1, 0.2, 0.8, 0, 0, 0.3, 1, "Chase")
		assert.falsy(MobMotionBuffer.isWalking(history :: MobMotionBuffer.History, 0.18, true))
		history = MobMotionBuffer.push(history, 1, 0.3, 1.6, 0, 0, 0.3, 1, "Chase")
		assert.truthy(MobMotionBuffer.isWalking(history :: MobMotionBuffer.History, 0.28, false))

		local tenHz: MobMotionBuffer.History? = nil
		tenHz = MobMotionBuffer.push(tenHz, 1, 0, 0, 0, 0, 0, 1, "Chase")
		tenHz = MobMotionBuffer.push(tenHz, 1, 0.1, 0.8, 0, 0, 0, 1, "Chase")
		assert.truthy(MobMotionBuffer.isWalking(tenHz :: MobMotionBuffer.History, 0.06, false))

		local fiveHz: MobMotionBuffer.History? = nil
		fiveHz = MobMotionBuffer.push(fiveHz, 1, 0, 0, 0, 0, 0, 1, "Chase")
		fiveHz = MobMotionBuffer.push(fiveHz, 1, 0.2, 1.6, 0, 0, 0, 1, "Chase")
		assert.truthy(MobMotionBuffer.isWalking(fiveHz :: MobMotionBuffer.History, 0.12, false))

		local held = tenHz :: MobMotionBuffer.History
		assert.truthy(MobMotionBuffer.isWalking(held, 0.1 + MobMotionBuffer.DEFAULT_MAX_EXTRAPOLATION_SEC, false))
		assert.falsy(
			MobMotionBuffer.isWalking(held, 0.1 + MobMotionBuffer.DEFAULT_MAX_EXTRAPOLATION_SEC + 0.001, false)
		)
	end)

	t.test("isWalking returns false for short history, stale time, reset, death, and long gaps", function()
		local empty: MobMotionBuffer.History = { revision = 1, samples = {} }
		assert.falsy(MobMotionBuffer.isWalking(empty, 0, false))

		local one: MobMotionBuffer.History? = nil
		one = MobMotionBuffer.push(one, 1, 1, 0, 0, 0, 0, 1, "Chase")
		assert.falsy(MobMotionBuffer.isWalking(one :: MobMotionBuffer.History, 1, false))
		assert.falsy(MobMotionBuffer.isWalking(one :: MobMotionBuffer.History, 0 / 0, false))

		local moving: MobMotionBuffer.History? = nil
		moving = MobMotionBuffer.push(moving, 1, 0, 0, 0, 0, 0, 1, "Chase")
		moving = MobMotionBuffer.push(moving, 1, 0.1, 1, 0, 0, 0, 1, "Chase")
		local stored = moving :: MobMotionBuffer.History
		assert.falsy(MobMotionBuffer.isWalking(stored, -0.01, false))
		assert.truthy(MobMotionBuffer.isWalking(stored, 0.05, false))

		local stale, staleReset = MobMotionBuffer.push(stored, 1, 0.05, 9, 0, 0, 0, 1, "Idle")
		assert.equal(staleReset, false)
		assert.truthy(MobMotionBuffer.isWalking(stale, 0.05, false))
		assert.equal(#stored.samples, 2)

		local resetHistory, didReset = MobMotionBuffer.push(stored, 2, 1, 4, 0, 0, 0, 1, "Chase")
		assert.equal(didReset, true)
		assert.equal(#resetHistory.samples, 1)
		assert.falsy(MobMotionBuffer.isWalking(resetHistory, 1, true))

		local dead: MobMotionBuffer.History? = nil
		dead = MobMotionBuffer.push(dead, 1, 0, 0, 0, 0, 0, 1, "Chase")
		dead = MobMotionBuffer.push(dead, 1, 0.1, 2, 0, 0, 0, 0, "Dead")
		assert.falsy(MobMotionBuffer.isWalking(dead :: MobMotionBuffer.History, 0.05, true))
		assert.falsy(MobMotionBuffer.isWalking(dead :: MobMotionBuffer.History, 0.1, true))

		local gapped: MobMotionBuffer.History? = nil
		gapped = MobMotionBuffer.push(gapped, 1, 0, 0, 0, 0, 0, 1, "Chase")
		gapped = MobMotionBuffer.push(gapped, 1, 0.36, 4, 0, 0, 0, 1, "Chase")
		assert.falsy(MobMotionBuffer.isWalking(gapped :: MobMotionBuffer.History, 0.2, false))
	end)

	t.test("isWalking covers second-row wait, attack, resume, respawn, and pool reuse", function()
		local history: MobMotionBuffer.History? = nil
		history = MobMotionBuffer.push(history, 1, 0, 0, 0, 0, 0, 1, "Chase")
		history = MobMotionBuffer.push(history, 1, 0.1, 0.8, 0, 0, 0, 1, "Chase")
		assert.truthy(MobMotionBuffer.isWalking(history :: MobMotionBuffer.History, 0.08, false))

		history = MobMotionBuffer.push(history, 1, 0.2, 0.8, 0, 0, 0.7, 1, "Chase")
		history = MobMotionBuffer.push(history, 1, 0.3, 0.8, 0, 0, 1.1, 1, "Chase")
		assert.falsy(MobMotionBuffer.isWalking(history :: MobMotionBuffer.History, 0.26, true))

		history = MobMotionBuffer.push(history, 1, 0.4, 0.8, 0, 0, 1.1, 1, "Attack", 1)
		assert.falsy(MobMotionBuffer.isWalking(history :: MobMotionBuffer.History, 0.36, false))
		history = MobMotionBuffer.push(history, 1, 0.5, 0.8, 0, 0, 1.1, 1, "Attack", 1)
		assert.falsy(MobMotionBuffer.isWalking(history :: MobMotionBuffer.History, 0.46, true))

		history = MobMotionBuffer.push(history, 1, 0.6, 1.6, 0, 0, 0.2, 1, "Chase")
		assert.truthy(MobMotionBuffer.isWalking(history :: MobMotionBuffer.History, 0.56, false))

		history = MobMotionBuffer.push(history, 1, 0.7, 1.6, 0, 0, 0.2, 0, "Dead")
		assert.falsy(MobMotionBuffer.isWalking(history :: MobMotionBuffer.History, 0.66, true))

		local respawned, respawnReset = MobMotionBuffer.push(history, 1, 0.8, 3, 0, 1, 0, 1, "Idle")
		assert.equal(respawnReset, true)
		assert.equal(#respawned.samples, 1)
		assert.falsy(MobMotionBuffer.isWalking(respawned, 0.8, true))

		local reused, reuseReset = MobMotionBuffer.push(nil, 2, 1, 5, 0, 2, 0, 1, "Chase")
		assert.equal(reuseReset, true)
		assert.falsy(MobMotionBuffer.isWalking(reused, 1, true))
		reused = MobMotionBuffer.push(reused, 2, 1.1, 5.8, 0, 2, 0, 1, "Chase")
		assert.truthy(MobMotionBuffer.isWalking(reused, 1.05, false))
	end)
end
