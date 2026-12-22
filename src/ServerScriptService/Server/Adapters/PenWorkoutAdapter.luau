--!strict
-- One server clock and reservation per exercise. The replicated companion token owns its lease.
local RS = game:GetService("ReplicatedStorage")
local Tables = require(RS.Core.TableData)
local Prefabs = require(RS.Shared.Rules.PrefabContractRules)
local Rules = require(RS.Shared.Rules.PenWorkoutRules)
local Selection = require(RS.Shared.Rules.BossCutsceneRules)
local Adapter = {}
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
	if not folder then
		return
	end
	local now = workspace:GetServerTimeNow()
	local curl, squat = false, false
	local ready = {}
	for _, part in folder:GetChildren() do
		if
			not part:IsA("BasePart")
			or not part:GetAttribute("CompanionUid")
			or Prefabs.inferCategory(part:GetAttribute("PrefabName")) ~= "Boss"
		then
			continue
		end
		local point = part:GetAttribute("GymPoint")
		if point and now >= part:GetAttribute("GymEnd") then
			part:SetAttribute("GymPoint", nil)
			point = nil
		end
		if point then
			if point <= 4 then
				curl = true
			else
				squat = true
			end
		elseif now >= (part:GetAttribute("GymReady") or ((part:GetAttribute("HatchedAt") or 0) + 5)) then
			table.insert(ready, part)
		end
	end
	while #ready > 0 and not (curl and squat) do
		local part = table.remove(ready, rng:NextInteger(1, #ready)) :: BasePart
		local plan = Rules.pick(curl, squat, rng:NextNumber(), rng:NextNumber(), rng:NextNumber(), rng:NextNumber())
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
		local start = now + Rules.approach
		local finish = start + period * plan.reps
		part:SetAttribute("GymStart", start)
		part:SetAttribute("GymPeriod", period)
		part:SetAttribute("GymReps", plan.reps)
		part:SetAttribute("GymClip", row.AnimClip)
		part:SetAttribute("GymSfx", row.SfxCue)
		part:SetAttribute("GymEnd", finish)
		part:SetAttribute("GymReady", finish + plan.rest)
		part:SetAttribute("GymPoint", plan.point)
		if plan.point <= 4 then
			curl = true
		else
			squat = true
		end
	end
end
return Adapter
