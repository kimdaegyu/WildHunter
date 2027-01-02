--!strict
-- Pure 3-tier distance LOD for 100+ field mobs plus RightHand grip CSV parsing.
-- Zero Roblox engine globals so Lune can verify cadence and foot placement.

local FieldMobLodRules = {}

export type LodTier = "Near" | "Mid" | "Far"

export type LodPolicy = {
	tier: LodTier,
	moveStride: number, -- 1 = every frame, 2 = every 2nd frame, 4 = every 4th frame
	animate: boolean, -- true for Near & Mid, false for Far (pauses Animator tracks)
	showBillboard: boolean, -- true only when dist <= BILLBOARD_MAX_DIST (55) or damaged within Near
}

FieldMobLodRules.NEAR_DIST_STUDS = 75
FieldMobLodRules.MID_DIST_STUDS = 140
FieldMobLodRules.BILLBOARD_DIST_STUDS = 55

local DEFAULT_FOOT_OFFSET = 3
local POSE_Y_LIFT = 3

local function isFinite(value: number): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function farPolicy(): LodPolicy
	return {
		tier = "Far",
		moveStride = 4,
		animate = false,
		showBillboard = false,
	}
end

function FieldMobLodRules.resolveLod(distanceStuds: number, isDamaged: boolean?): LodPolicy
	if not isFinite(distanceStuds) or distanceStuds < 0 then
		return farPolicy()
	end

	local tier: LodTier = "Far"
	local moveStride = 4
	local animate = false
	if distanceStuds <= FieldMobLodRules.NEAR_DIST_STUDS then
		tier = "Near"
		moveStride = 1
		animate = true
	elseif distanceStuds <= FieldMobLodRules.MID_DIST_STUDS then
		tier = "Mid"
		moveStride = 2
		animate = true
	end

	local damagedNear = isDamaged == true and tier == "Near"
	return {
		tier = tier,
		moveStride = moveStride,
		animate = animate,
		showBillboard = distanceStuds <= FieldMobLodRules.BILLBOARD_DIST_STUDS or damagedNear,
	}
end

function FieldMobLodRules.shouldStepFrame(frameIndex: number, mobId: number, moveStride: number): boolean
	if not isFinite(frameIndex) or not isFinite(mobId) or not isFinite(moveStride) then
		return false
	end
	local stride = math.floor(moveStride)
	if stride <= 1 then
		return true
	end
	local frame = math.floor(frameIndex)
	local id = math.floor(mobId)
	return (frame + id) % stride == 0
end

-- Parses "x,y,z" CSV string into (x, y, z); invalid/empty/non-finite returns (0, 0, 0).
function FieldMobLodRules.parseVec3Csv(raw: string?): (number, number, number)
	if type(raw) ~= "string" or raw == "" then
		return 0, 0, 0
	end
	local parts: { string } = {}
	for segment in string.gmatch(raw, "[^,]+") do
		table.insert(parts, segment)
	end
	if #parts ~= 3 then
		return 0, 0, 0
	end
	local x = tonumber(parts[1])
	local y = tonumber(parts[2])
	local z = tonumber(parts[3])
	if x == nil or y == nil or z == nil or not isFinite(x) or not isFinite(y) or not isFinite(z) then
		return 0, 0, 0
	end
	return x, y, z
end

-- Computes root Y so feet touch floorY: (poseY - 3) + footOffset (default footOffset = 3).
function FieldMobLodRules.resolveMobRootY(poseY: number, footOffset: number?): number
	local y = if isFinite(poseY) then poseY else 0
	local offset = DEFAULT_FOOT_OFFSET
	if footOffset ~= nil and isFinite(footOffset) then
		offset = footOffset
	end
	return (y - POSE_Y_LIFT) + offset
end

function FieldMobLodRules.resolveMobFootY(poseY: number, footOffset: number?): number
	return FieldMobLodRules.resolveMobRootY(poseY, footOffset)
end

FieldMobLodRules.MAX_SHOTS = 128
FieldMobLodRules.EMPTY_SHOT_KEY = ""
FieldMobLodRules.LANDING_SHOT_KEY = "__landing"
FieldMobLodRules.SHOT_ACCENT_HEX = { "95E640", "C593FF", "FFB329", "FF543A", "F049D5" }

export type ShotVfxPolicy = {
	tier: LodTier,
	showBody: boolean,
	showDisk: boolean,
	showTail: boolean,
	showTrail: boolean,
}

export type ShotCleanupLedger = {
	capacity: number,
	active: number,
	retained: number,
	destroyed: number,
	released: number,
}

local function clampCapacity(capacity: number): number
	if not isFinite(capacity) or capacity < 1 then
		return FieldMobLodRules.MAX_SHOTS
	end
	return math.floor(capacity)
end

function FieldMobLodRules.floorBand(floor: number): number
	if not isFinite(floor) or floor < 1 then
		return 1
	end
	local band = math.floor((math.floor(floor) - 1) / 3) + 1
	if band < 1 then
		return 1
	end
	if band > 5 then
		return 5
	end
	return band
end

function FieldMobLodRules.shotAccentHex(floor: number): string
	return FieldMobLodRules.SHOT_ACCENT_HEX[FieldMobLodRules.floorBand(floor)]
end

function FieldMobLodRules.shotPoolKey(path: string?): string
	if type(path) ~= "string" or path == "" then
		return FieldMobLodRules.EMPTY_SHOT_KEY
	end
	return path
end

export type ShotStyle = {
	accentHex: string?,
	trailStuds: number,
	widthScale: number,
}

local SHOT_STYLE_BY_PATH: { [string]: ShotStyle } = {
	["MonsterWeapon/ShotProtein"] = {
		accentHex = "61EEFF",
		trailStuds = 3.8,
		widthScale = 1.25,
	},
	["MonsterWeapon/ShotBolt"] = {
		accentHex = "FFBE46",
		trailStuds = 6,
		widthScale = 1.05,
	},
	["MonsterWeapon/ShotKettlebell"] = {
		accentHex = "FF536D",
		trailStuds = 3,
		widthScale = 1.15,
	},
}

local FALLBACK_SHOT_STYLE: ShotStyle = {
	accentHex = nil,
	trailStuds = 0,
	widthScale = 1,
}

function FieldMobLodRules.shotStyle(path: string?, reduced: boolean): ShotStyle
	local authored = SHOT_STYLE_BY_PATH[FieldMobLodRules.shotPoolKey(path)]
	if authored == nil then
		return {
			accentHex = FALLBACK_SHOT_STYLE.accentHex,
			trailStuds = FALLBACK_SHOT_STYLE.trailStuds,
			widthScale = FALLBACK_SHOT_STYLE.widthScale,
		}
	end
	local trailStuds = authored.trailStuds
	if reduced == true then
		trailStuds *= 0.5
	end
	return {
		accentHex = authored.accentHex,
		trailStuds = trailStuds,
		widthScale = authored.widthScale,
	}
end

function FieldMobLodRules.shotResetKey(path: string?, floor: number): string
	return FieldMobLodRules.shotPoolKey(path) .. "#" .. tostring(FieldMobLodRules.floorBand(floor))
end

export type ShotCloneState = "Unknown" | "Ready" | "Missing"
export type ShotAcquireStep = "Reject" | "Reuse" | "Clone" | "CreateFallback"

export type ShotAcquirePlan = {
	step: ShotAcquireStep,
	key: string,
}

local function parkedAmount(count: number): number
	if not isFinite(count) or count < 0 then
		return 0
	end
	return math.floor(count)
end

-- Shared by FieldShotPool.acquire: missing/invalid prefabs reuse EMPTY_SHOT_KEY before creating.
function FieldMobLodRules.resolveShotAcquire(
	path: string?,
	destroyed: boolean,
	parkedRequested: number,
	cloneState: ShotCloneState,
	parkedFallback: number
): ShotAcquirePlan
	if destroyed then
		return {
			step = "Reject",
			key = FieldMobLodRules.EMPTY_SHOT_KEY,
		}
	end
	local requestedKey = FieldMobLodRules.shotPoolKey(path)
	if parkedAmount(parkedRequested) > 0 then
		return {
			step = "Reuse",
			key = requestedKey,
		}
	end
	if requestedKey ~= FieldMobLodRules.EMPTY_SHOT_KEY and cloneState == "Unknown" then
		return {
			step = "Clone",
			key = requestedKey,
		}
	end
	if requestedKey ~= FieldMobLodRules.EMPTY_SHOT_KEY and cloneState == "Ready" then
		return {
			step = "Clone",
			key = requestedKey,
		}
	end
	if parkedAmount(parkedFallback) > 0 then
		return {
			step = "Reuse",
			key = FieldMobLodRules.EMPTY_SHOT_KEY,
		}
	end
	return {
		step = "CreateFallback",
		key = FieldMobLodRules.EMPTY_SHOT_KEY,
	}
end

function FieldMobLodRules.resolveShotVfx(distanceStuds: number): ShotVfxPolicy
	local lod = FieldMobLodRules.resolveLod(distanceStuds, false)
	return {
		tier = lod.tier,
		showBody = true,
		showDisk = true,
		showTail = lod.tier == "Near",
		showTrail = lod.tier ~= "Far",
	}
end

function FieldMobLodRules.canActivateShot(activeCount: number, capacity: number): boolean
	if not isFinite(activeCount) or activeCount < 0 then
		return false
	end
	return math.floor(activeCount) < clampCapacity(capacity)
end

function FieldMobLodRules.shouldRetainShot(retainedCount: number, capacity: number): boolean
	if not isFinite(retainedCount) or retainedCount < 0 then
		return false
	end
	return math.floor(retainedCount) < clampCapacity(capacity)
end

function FieldMobLodRules.newShotLedger(capacity: number): ShotCleanupLedger
	return {
		capacity = clampCapacity(capacity),
		active = 0,
		retained = 0,
		destroyed = 0,
		released = 0,
	}
end

function FieldMobLodRules.ledgerAcquire(ledger: ShotCleanupLedger): boolean
	if ledger.active >= ledger.capacity then
		return false
	end
	ledger.active += 1
	return true
end

function FieldMobLodRules.ledgerRelease(ledger: ShotCleanupLedger): "Retain" | "Destroy"
	if ledger.active > 0 then
		ledger.active -= 1
	end
	ledger.released += 1
	if ledger.retained < ledger.capacity then
		ledger.retained += 1
		return "Retain"
	end
	ledger.destroyed += 1
	return "Destroy"
end

function FieldMobLodRules.ledgerTeardown(ledger: ShotCleanupLedger)
	ledger.destroyed += ledger.active + ledger.retained
	ledger.active = 0
	ledger.retained = 0
end

return FieldMobLodRules
