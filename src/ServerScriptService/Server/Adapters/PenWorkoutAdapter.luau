--!strict
-- One server clock and reservation per exercise. The replicated companion token owns its lease.
local RS = game:GetService("ReplicatedStorage")
local Tables = require(RS.Core.TableData)
local Prefabs = require(RS.Shared.Rules.PrefabContractRules)
local Rules = require(RS.Shared.Rules.PenWorkoutRules)
local Selection = require(RS.Shared.Rules.BossCutsceneRules)
local Adapter = {}

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function resolveMaxSlots(plot: Model): number
	local attr = plot:GetAttribute("PenSlots")
	if isFiniteNumber(attr) then
		return attr
	end
	local levelAttr = plot:GetAttribute("PenLevel")
	local penLevel = if isFiniteNumber(levelAttr) then math.floor(levelAttr) else 1
	for _, row in Tables.rows("FacilityUpgradeDataSheet") do
		if row.FacilityType == "Pen" and tonumber(row.Level) == penLevel then
			local slots = tonumber(row.PenSlots)
			if slots ~= nil and isFiniteNumber(slots) then
				return slots
			end
		end
	end
	return 4
end

function Adapter.publish()
	local source = game:GetService("ServerStorage").Prefabs:FindFirstChild("Prop_GymDumbbell")
	if source and source:IsA("Model") and not RS:FindFirstChild("PenDumbbell") then
		local copy = source:Clone()
		copy.Name = "PenDumbbell"
		for _, p in copy:GetDescendants() do
			if p:IsA("BasePart") then
				p.Anchored = true
				p.CanQuery = false
				p.CanTouch = false
				p.CanCollide = false
			end
		end
		copy.Parent = RS
	end
end
function Adapter.cancel(folder: Folder)
	for _, part in folder:GetChildren() do
		if part:GetAttribute("GymPoint") then
			part:SetAttribute("GymPoint", nil)
			part:SetAttribute("GymReady", workspace:GetServerTimeNow() + 30)
		end
	end
end
function Adapter.step(plot: Model?, rng: Random)
	local folder = plot and plot:FindFirstChild("IdleDynamic")
	if not folder or plot == nil then
		return
	end
	local now = workspace:GetServerTimeNow()
	local unlocked = Rules.unlockedStationCount(resolveMaxSlots(plot))
	local occupied: { [number]: boolean } = {}
	local ready = {}
	local uninitialized: { BasePart } = {}
	for _, part in folder:GetChildren() do
		if
			not part:IsA("BasePart")
			or not part:GetAttribute("CompanionUid")
			or Prefabs.inferCategory(part:GetAttribute("PrefabName")) ~= "Boss"
		then
			continue
		end
		local point = part:GetAttribute("GymPoint")
		if
			point ~= nil
			and (
				not isFiniteNumber(point)
				or now >= (part:GetAttribute("GymEnd") or 0)
				or point < 1
				or point > unlocked
				or occupied[point]
			)
		then
			part:SetAttribute("GymPoint", nil)
			point = nil
		end
		if point then
			occupied[point] = true
		else
			local gymReady = part:GetAttribute("GymReady")
			if not isFiniteNumber(gymReady) then
				table.insert(uninitialized, part)
			elseif now >= gymReady then
				table.insert(ready, part)
			end
		end
	end
	if #uninitialized > 0 then
		local delays = Rules.computeInitialDelays(#uninitialized, function()
			return rng:NextNumber()
		end)
		for index, part in uninitialized do
			local hatchedAt = part:GetAttribute("HatchedAt")
			local hatchFloor = if isFiniteNumber(hatchedAt) and hatchedAt > 0 then hatchedAt + 5 else 0
			part:SetAttribute("GymReady", math.max(now + delays[index], hatchFloor))
		end
	end
	while #ready > 0 do
		local part = table.remove(ready, rng:NextInteger(1, #ready)) :: BasePart
		local plan = Rules.pickStation(unlocked, occupied, rng:NextNumber(), rng:NextNumber(), rng:NextNumber())
		if not plan then
			break
		end
		local row = Selection.select(
			Tables.rows("BossCutsceneDataSheet"),
			Tables.rows("BossAnimationDataSheet"),
			plan.situation,
			rng:NextNumber(),
			part:GetAttribute("GymClip")
		)
		local period = if row then tonumber(row.CycleSec) else nil
		if not period or period <= 0 or period >= math.huge then
			continue
		end
		local start = now
		local totalDuration = Rules.approach + plan.durationSec
		local finish = start + totalDuration
		part:SetAttribute("GymStart", start)
		part:SetAttribute("GymPeriod", period)
		part:SetAttribute("GymDuration", totalDuration)
		part:SetAttribute("GymReps", nil)
		part:SetAttribute("GymClip", row.AnimClip)
		part:SetAttribute("GymSfx", row.SfxCue)
		part:SetAttribute("GymEnd", finish)
		part:SetAttribute("GymReady", finish + plan.restSec)
		part:SetAttribute("GymPoint", plan.point)
		occupied[plan.point] = true
	end
end
return Adapter
