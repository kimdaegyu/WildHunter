--!strict

local LobbyBroadcastRules = {}

export type DropKind = "Accessory" | "CaptureCage" | "Item" | "Weapon" | "Armor"

export type DropBroadcastCandidate = {
	playerName: string,
	dropKind: DropKind,
	itemNameKey: string,
	gradeId: number,
	floorNumber: number,
}

export type DropBroadcastEntry = DropBroadcastCandidate

local function finiteNumber(value: unknown): number?
	if type(value) == "number" and value > -math.huge and value < math.huge then
		return value
	end
	return nil
end

local function trimNonEmpty(value: unknown): string?
	if type(value) ~= "string" then
		return nil
	end
	local trimmed = string.match(value, "^%s*(.-)%s*$")
	return if trimmed ~= "" then trimmed else nil
end

function LobbyBroadcastRules.sanitizeMinGrade(value: number?): number
	local finite = finiteNumber(value)
	return if finite ~= nil then math.clamp(math.floor(finite), 1, 5) else 4
end

function LobbyBroadcastRules.shouldBroadcast(gradeId: number, minGrade: number?): boolean
	local grade = finiteNumber(gradeId)
	return grade ~= nil and grade >= LobbyBroadcastRules.sanitizeMinGrade(minGrade) and grade <= 5 and grade % 1 == 0
end

function LobbyBroadcastRules.buildBroadcasts(
	candidates: { DropBroadcastCandidate },
	minGrade: number?
): { DropBroadcastEntry }
	local byGrade: { { DropBroadcastEntry } } = { {}, {}, {}, {}, {} }
	local threshold = LobbyBroadcastRules.sanitizeMinGrade(minGrade)
	for _, candidate in candidates do
		if type(candidate) ~= "table" or not LobbyBroadcastRules.shouldBroadcast(candidate.gradeId, threshold) then
			continue
		end
		local kind = candidate.dropKind
		if
			kind ~= "Accessory"
			and kind ~= "CaptureCage"
			and kind ~= "Item"
			and kind ~= "Weapon"
			and kind ~= "Armor"
		then
			continue
		end
		local playerName = trimNonEmpty(candidate.playerName)
		local itemNameKey = trimNonEmpty(candidate.itemNameKey)
		if playerName ~= nil and itemNameKey ~= nil then
			table.insert(byGrade[candidate.gradeId], {
				playerName = playerName,
				dropKind = kind,
				itemNameKey = itemNameKey,
				gradeId = candidate.gradeId,
				floorNumber = math.max(1, math.floor(finiteNumber(candidate.floorNumber) or 1)),
			})
		end
	end

	local entries: { DropBroadcastEntry } = {}
	for grade = 5, threshold, -1 do
		for _, entry in byGrade[grade] do
			table.insert(entries, entry)
		end
	end
	return entries
end

return LobbyBroadcastRules
