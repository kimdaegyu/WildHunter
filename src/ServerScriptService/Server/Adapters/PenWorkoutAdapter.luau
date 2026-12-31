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

local function resolvePenLevel(plot: Model): number
	local levelAttr = plot:GetAttribute("PenLevel")
	if isFiniteNumber(levelAttr) and levelAttr >= 1 then
		return math.floor(levelAttr)
	end
	return 1
end

local function resolveMaxSlots(plot: Model): number
	local attr = plot:GetAttribute("PenSlots")
	if isFiniteNumber(attr) then
		return attr
	end
	local penLevel = resolvePenLevel(plot)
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
			part:SetAttribute("GymProp", nil)
			part:SetAttribute("GymEnterSec", nil)
			part:SetAttribute("GymHangSec", nil)
			part:SetAttribute("GymExitSec", nil)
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
	local penLevel = resolvePenLevel(plot)
	local unlocked = Rules.unlockedStationCount(resolveMaxSlots(plot))
	local floorAttr = plot:GetAttribute("HighestClearedFloor")
	local highestClearedFloor = if isFiniteNumber(floorAttr) then math.max(0, math.floor(floorAttr)) else 0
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
		local pointValid = isFiniteNumber(point)
			and Rules.isStationSelectable(point, unlocked, highestClearedFloor, penLevel)
		if point ~= nil and (not pointValid or now >= (part:GetAttribute("GymEnd") or 0) or occupied[point]) then
			part:SetAttribute("GymPoint", nil)
			part:SetAttribute("GymProp", nil)
			part:SetAttribute("GymEnterSec", nil)
			part:SetAttribute("GymHangSec", nil)
			part:SetAttribute("GymExitSec", nil)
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
	local animRows = Tables.rows("BossAnimationDataSheet")
	local function findClipMeta(clipName: string, defaultCycle: number?): (number, string)
		local fallback = if defaultCycle ~= nil and defaultCycle > 0 then defaultCycle else 2.2
		for _, row in animRows do
			if row.AnimClip == clipName then
				local cycle = tonumber(row.CycleSec)
				local sfx = if type(row.SfxCue) == "string" and row.SfxCue ~= "" then row.SfxCue else "BossSwing"
				if cycle ~= nil and cycle > 0 and cycle < math.huge then
					return cycle, sfx
				end
				return fallback, sfx
			end
		end
		return fallback, "BossSwing"
	end
	while #ready > 0 do
		local part = table.remove(ready, rng:NextInteger(1, #ready)) :: BasePart
		local plan = Rules.pickStation(
			unlocked,
			occupied,
			rng:NextNumber(),
			rng:NextNumber(),
			rng:NextNumber(),
			highestClearedFloor,
			penLevel
		)
		if not plan then
			break
		end
		local clipName, propType = Rules.pickClipForStation(plan.kind, highestClearedFloor, rng:NextNumber())
		if plan.kind == "Barbell" and clipName == "" then
			clipName = "Boss_Gym_Exercise_OverheadSquat"
			propType = "Barbell"
		elseif plan.kind == "PullUp" and clipName == "" then
			clipName = Rules.PULL_UP_CLIP_LOOP
			propType = "PullUpBar"
		end
		local period, sfxCue = findClipMeta(clipName, if plan.kind == "PullUp" then 2.2 else nil)
		if clipName == "" then
			local row = Selection.select(
				Tables.rows("BossCutsceneDataSheet"),
				animRows,
				plan.situation,
				rng:NextNumber(),
				part:GetAttribute("GymClip")
			)
			if row then
				clipName = row.AnimClip
				sfxCue = row.SfxCue or "BossSwing"
				local c = tonumber(row.CycleSec)
				if c and c > 0 and c < math.huge then
					period = c
				end
			end
		end
		local start = now
		local enterSec: number? = nil
		local hangSec: number? = nil
		local exitSec: number? = nil
		local totalDuration = Rules.approach + plan.durationSec
		if plan.kind == "PullUp" then
			local resolvedEnter = findClipMeta(Rules.PULL_UP_CLIP_ENTER, Rules.PULL_UP_ENTER_SEC)
			local resolvedExit = findClipMeta(Rules.PULL_UP_CLIP_EXIT, Rules.PULL_UP_EXIT_SEC)
			enterSec = resolvedEnter
			hangSec = Rules.PULL_UP_HANG_PAUSE_SEC
			exitSec = resolvedExit
			totalDuration = Rules.approach
				+ resolvedEnter
				+ Rules.PULL_UP_HANG_PAUSE_SEC
				+ plan.durationSec
				+ resolvedExit
		end
		local finish = start + totalDuration
		part:SetAttribute("GymStart", start)
		part:SetAttribute("GymPeriod", period)
		part:SetAttribute("GymDuration", totalDuration)
		part:SetAttribute("GymEnterSec", enterSec)
		part:SetAttribute("GymHangSec", hangSec)
		part:SetAttribute("GymExitSec", exitSec)
		part:SetAttribute("GymReps", nil)
		part:SetAttribute("GymClip", clipName)
		part:SetAttribute("GymProp", propType)
		part:SetAttribute("GymSfx", sfxCue)
		part:SetAttribute("GymEnd", finish)
		part:SetAttribute("GymReady", finish + plan.restSec)
		part:SetAttribute("GymPoint", plan.point)
		occupied[plan.point] = true
	end
end
return Adapter
