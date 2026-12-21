--!strict
-- Thin decorative ground patches. Local XZ uses the same yaw as CFrame.Angles(0, yaw, 0):
-- world offset = (lx * cos(yaw) + lz * sin(yaw), -lx * sin(yaw) + lz * cos(yaw)).
-- Strip long axis is local +Z (from a toward b). Wedge right angle is local (-w/2, -d/2).
-- Disc outline samples local (r*cos θ, r*sin θ). Callers inject each surface baseY.

local GroundPatchRules = {}

export type Point = { x: number, z: number }

export type PatchRole = "Path" | "Rim" | "Patch"

export type Patch = {
	shape: "Disc" | "Strip" | "Wedge",
	role: PatchRole,
	x: number,
	z: number,
	w: number,
	d: number,
	yaw: number,
	topY: number,
	thickness: number,
}

local THICKNESS = 0.05
local LAYER_STEP = 0.035
local MIN_SPAN = 0.1
local DISC_SAMPLES = 16

local function isFinite(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function isPositive(value: any): boolean
	return isFinite(value) and (value :: number) > 0
end

local function isLayer(layer: any): boolean
	if not isFinite(layer) then
		return false
	end
	local n = layer :: number
	return n >= 1 and n <= 3 and n == math.floor(n)
end

local function isRole(role: any): boolean
	return role == "Path" or role == "Rim" or role == "Patch"
end

local function readPoint(point: any): (number?, number?)
	if type(point) ~= "table" then
		return nil, nil
	end
	local record = point :: any
	if not isFinite(record.x) or not isFinite(record.z) then
		return nil, nil
	end
	return record.x :: number, record.z :: number
end

local function topYFor(baseY: any, layer: any): number?
	if not isFinite(baseY) or not isLayer(layer) then
		return nil
	end
	return (baseY :: number) + LAYER_STEP * (layer :: number)
end

local function rotate(lx: number, lz: number, yaw: number): (number, number)
	local cosine = math.cos(yaw)
	local sine = math.sin(yaw)
	return lx * cosine + lz * sine, -lx * sine + lz * cosine
end

local function makePatch(
	shape: "Disc" | "Strip" | "Wedge",
	role: any,
	x: number,
	z: number,
	w: number,
	d: number,
	yaw: number,
	baseY: any,
	layer: any
): Patch?
	local topY = topYFor(baseY, layer)
	if topY == nil or not isRole(role) or not isPositive(w) or not isPositive(d) or not isFinite(yaw) then
		return nil
	end
	return {
		shape = shape,
		role = role :: PatchRole,
		x = x,
		z = z,
		w = w,
		d = d,
		yaw = yaw,
		topY = topY,
		thickness = THICKNESS,
	}
end

function GroundPatchRules.segment(
	a: Point,
	b: Point,
	width: number,
	baseY: number,
	layer: number,
	role: PatchRole
): Patch?
	local ax, az = readPoint(a)
	local bx, bz = readPoint(b)
	if ax == nil or az == nil or bx == nil or bz == nil or not isPositive(width) then
		return nil
	end
	local dx = (bx :: number) - (ax :: number)
	local dz = (bz :: number) - (az :: number)
	local distSq = dx * dx + dz * dz
	if distSq < MIN_SPAN * MIN_SPAN then
		return nil
	end
	local dist = math.sqrt(distSq)
	return makePatch(
		"Strip",
		role,
		((ax :: number) + (bx :: number)) * 0.5,
		((az :: number) + (bz :: number)) * 0.5,
		width,
		dist,
		math.atan2(dx, dz),
		baseY,
		layer
	)
end

function GroundPatchRules.cap(p: Point, diameter: number, baseY: number, layer: number, role: PatchRole): Patch?
	local x, z = readPoint(p)
	if x == nil or z == nil or not isPositive(diameter) then
		return nil
	end
	return makePatch("Disc", role, x :: number, z :: number, diameter, diameter, 0, baseY, layer)
end

function GroundPatchRules.corner(
	p: Point,
	w: number,
	d: number,
	yaw: number,
	baseY: number,
	layer: number,
	role: PatchRole
): Patch?
	local x, z = readPoint(p)
	if x == nil or z == nil or not isPositive(w) or not isPositive(d) or not isFinite(yaw) then
		return nil
	end
	return makePatch("Wedge", role, x :: number, z :: number, w, d, yaw, baseY, layer)
end

function GroundPatchRules.footprint(patch: Patch): { Point }
	if type(patch) ~= "table" then
		return {}
	end
	local record = patch :: any
	if
		not isFinite(record.x)
		or not isFinite(record.z)
		or not isFinite(record.w)
		or not isFinite(record.d)
		or not isFinite(record.yaw)
	then
		return {}
	end
	local w = record.w :: number
	local d = record.d :: number
	local yaw = record.yaw :: number
	if w <= 0 or d <= 0 then
		return {}
	end
	local points: { Point } = {}
	local function push(lx: number, lz: number)
		local ox, oz = rotate(lx, lz, yaw)
		table.insert(points, {
			x = (record.x :: number) + ox,
			z = (record.z :: number) + oz,
		})
	end
	if record.shape == "Strip" then
		local halfW = w * 0.5
		local halfD = d * 0.5
		push(-halfW, -halfD)
		push(halfW, -halfD)
		push(halfW, halfD)
		push(-halfW, halfD)
	elseif record.shape == "Wedge" then
		local halfW = w * 0.5
		local halfD = d * 0.5
		push(-halfW, -halfD)
		push(halfW, -halfD)
		push(-halfW, halfD)
	elseif record.shape == "Disc" then
		local radius = w * 0.5
		local step = (2 * math.pi) / DISC_SAMPLES
		for index = 0, DISC_SAMPLES - 1 do
			local theta = index * step
			push(radius * math.cos(theta), radius * math.sin(theta))
		end
	end
	return points
end

return GroundPatchRules
