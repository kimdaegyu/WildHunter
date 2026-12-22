--!strict
local Rules = {}
Rules.approach = 16
function Rules.pick(curlBusy: boolean, squatBusy: boolean, kind: number, spot: number, count: number, rest: number)
	if curlBusy and squatBusy then
		return nil
	end
	local curl = squatBusy or (not curlBusy and kind < 0.5)
	local function index(r: number, n: number): number
		return math.clamp(math.floor(r * n), 0, n - 1)
	end
	return {
		situation = if curl then "PenDumbbell" else "PenSquat",
		point = if curl then 1 + index(spot, 4) else 5 + index(spot, 3),
		reps = if curl then 5 + index(count, 6) else 10 + index(count, 11),
		rest = 30 + index(rest, 31),
	}
end
function Rules.phase(now: number, start: number, period: number, reps: number): (string, number, number)
	if period <= 0 or now >= start + period * reps then
		return "Done", 0, 0
	end
	if now < start then
		return "Approach", 0, 0
	end
	local elapsed = (now - start) / period
	return "Exercise", math.floor(elapsed) + 1, elapsed % 1
end
return Rules
