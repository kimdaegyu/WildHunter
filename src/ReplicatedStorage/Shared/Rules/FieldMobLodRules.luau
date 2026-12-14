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

return FieldMobLodRules
