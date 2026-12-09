--!strict
-- Pure BGM zone routing and boss/idle progression cue detection.
-- Snapshots are read-only. Callers own playback.

export type BgmKey = "BgmLobby" | "BgmDungeon" | "BgmBoss"

export type BossPartSnapshot = {
	partId: string,
	broken: boolean,
}

export type BossAudioSnapshot = {
	monsterId: number,
	phase: string,
	parts: { BossPartSnapshot },
}

export type BossTransitionResult = {
	sfxCues: { string },
	feedbackEvents: { string },
}

export type IdleAudioSnapshot = {
	penLevel: number,
	dummyLevel: number,
	eggCount: number,
	totalMonsterCount: number,
	offlineEarned: number?,
}

local AudioZoneRules = {}

local function isLobbyFloor(activeFloor: number?): boolean
	if type(activeFloor) ~= "number" then
		return true
	end
	if activeFloor ~= activeFloor or activeFloor <= -math.huge or activeFloor >= math.huge then
		return true
	end
	return activeFloor < 1
end

function AudioZoneRules.resolveBgmKey(activeFloor: number?, inBossZone: boolean?, bossPhase: string?): BgmKey
	if isLobbyFloor(activeFloor) then
		return "BgmLobby"
	end
	if inBossZone == true and bossPhase ~= nil and bossPhase ~= "" and bossPhase ~= "Dead" then
		return "BgmBoss"
	end
	return "BgmDungeon"
end

local function emptyBossTransition(): BossTransitionResult
	return {
		sfxCues = {},
		feedbackEvents = {},
	}
end

function AudioZoneRules.detectBossTransitionCues(
	prev: BossAudioSnapshot?,
	nextSnapshot: BossAudioSnapshot?
): BossTransitionResult
	if prev == nil or nextSnapshot == nil or prev.monsterId ~= nextSnapshot.monsterId then
		return emptyBossTransition()
	end

	local brokenBefore: { [string]: boolean } = {}
	for _, part in prev.parts do
		if part.broken then
			brokenBefore[part.partId] = true
		end
	end

	local sfxCues: { string } = {}
	local feedbackEvents: { string } = {}
	for _, part in nextSnapshot.parts do
		if part.broken and brokenBefore[part.partId] ~= true then
			table.insert(sfxCues, "BossPartBreak")
			table.insert(feedbackEvents, "BossPartBreak")
			break
		end
	end

	if nextSnapshot.phase ~= prev.phase then
		if nextSnapshot.phase == "Telegraph" then
			table.insert(sfxCues, "BossTelegraph")
		elseif nextSnapshot.phase == "Stunned" then
			table.insert(sfxCues, "BossStun")
			table.insert(feedbackEvents, "BossStun")
		elseif nextSnapshot.phase == "KnockedDown" then
			table.insert(sfxCues, "BossKnockdown")
			table.insert(feedbackEvents, "BossKnockdown")
		end
	end

	return {
		sfxCues = sfxCues,
		feedbackEvents = feedbackEvents,
	}
end

local function offlineRewardDue(earned: number?, alreadyLatched: boolean?): boolean
	if alreadyLatched == true then
		return false
	end
	if type(earned) ~= "number" then
		return false
	end
	return earned == earned and earned > 0 and earned < math.huge
end

function AudioZoneRules.detectIdleTransitionCues(
	prev: IdleAudioSnapshot?,
	nextSnapshot: IdleAudioSnapshot?,
	offlineAlreadyLatched: boolean?
): { string }
	if nextSnapshot == nil then
		return {}
	end

	local cues: { string } = {}
	if prev ~= nil then
		if nextSnapshot.penLevel > prev.penLevel or nextSnapshot.dummyLevel > prev.dummyLevel then
			table.insert(cues, "Upgrade")
		end
		if nextSnapshot.totalMonsterCount > prev.totalMonsterCount and nextSnapshot.eggCount < prev.eggCount then
			table.insert(cues, "CageOpen")
		end
	end
	if offlineRewardDue(nextSnapshot.offlineEarned, offlineAlreadyLatched) then
		table.insert(cues, "Reward")
	end
	return cues
end

return AudioZoneRules
