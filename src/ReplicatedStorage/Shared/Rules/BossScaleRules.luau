--!strict
local BossScaleRules = {}

function BossScaleRules.factor(raw: any): number
	local n = tonumber(raw)
	return if n and n > 0 and n < math.huge then n else 1
end

function BossScaleRules.pen(isBoss: boolean, grade: any, species: any): number
	return if isBoss then BossScaleRules.factor(grade) * math.clamp(BossScaleRules.factor(species), 0.9, 1.1) else 1
end
return BossScaleRules
