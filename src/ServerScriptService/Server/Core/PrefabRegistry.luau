--!strict
-- Central drop point for Tripo prefabs: ServerStorage.Prefabs.
-- Validates models against PrefabContractRules, mirrors client-visible categories to
-- ReplicatedStorage.Prefabs, and hands out normalized clones. Every lookup is whitebox-safe:
-- missing prefabs return nil/false and an empty folder never warns.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local PrefabContractRules = require(ReplicatedStorage.Shared.Rules.PrefabContractRules)

local PrefabRegistry = {}

export type CloneOptions = {
	anchored: boolean?,
	massless: boolean?,
	preserveBossHitboxQuery: boolean?,
}

export type AuditEntry = {
	prefabName: string,
	category: PrefabContractRules.PrefabCategory?,
	valid: boolean,
	mirrored: boolean,
	errors: { string },
	warnings: { string },
}

local FOLDER_NAME = "Prefabs"
local MIRROR_ATTRIBUTE = "PrefabRegistryMirror"
local LOG_PREFIX = "[PrefabRegistry] "

local NON_COLLIDING_CATEGORIES: { [string]: boolean } = {
	Weapon = true,
	CaptureCage = true,
	FieldMob = true,
	Boss = true,
}

local initialized = false
local auditReport: { AuditEntry } = {}

local function ensureFolder(parent: Instance): Instance
	local existing = parent:FindFirstChild(FOLDER_NAME)
	if existing ~= nil then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME
	folder.Parent = parent
	return folder
end

local function numberAttribute(instance: Instance, name: string): number?
	local value = instance:GetAttribute(name)
	if value == nil then
		return nil
	end
	if type(value) == "number" then
		return value
	end
	return 0 / 0
end

local function stringAttribute(instance: Instance, name: string): string?
	local value = instance:GetAttribute(name)
	if value == nil then
		return nil
	end
	return tostring(value)
end

local function buildSnapshot(model: Model): PrefabContractRules.PrefabSnapshot
	local attachmentNames: { [string]: boolean } = {}
	local parts: { PrefabContractRules.PartSnapshot } = {}
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("Attachment") then
			attachmentNames[descendant.Name] = true
		elseif descendant:IsA("BasePart") then
			table.insert(parts, {
				name = descendant.Name,
				canCollide = descendant.CanCollide,
				canQuery = descendant.CanQuery,
				hitZone = stringAttribute(descendant, "HitZone"),
				hitZoneMult = numberAttribute(descendant, "HitZoneMult"),
				breakPartId = stringAttribute(descendant, "BreakPartId"),
				breakThresholdRatio = numberAttribute(descendant, "BreakThresholdRatio"),
			})
		end
	end
	local primary = model.PrimaryPart
	return {
		prefabName = model.Name,
		hasPrimaryPart = primary ~= nil,
		primaryPartName = if primary ~= nil then primary.Name else nil,
		attachmentNames = attachmentNames,
		parts = parts,
	}
end

local function stripScripts(root: Instance)
	for _, descendant in root:GetDescendants() do
		if descendant:IsA("LuaSourceContainer") then
			descendant:Destroy()
		end
	end
end

local function findTemplate(prefabName: string): Model?
	if type(prefabName) ~= "string" or prefabName == "" then
		return nil
	end
	local folder = ServerStorage:FindFirstChild(FOLDER_NAME)
	if folder == nil then
		return nil
	end
	local found = folder:FindFirstChild(prefabName)
	if found ~= nil and found:IsA("Model") and found.Archivable then
		return found
	end
	return nil
end

local function mirrorModel(mirrorFolder: Instance, model: Model)
	local stale = mirrorFolder:FindFirstChild(model.Name)
	if stale ~= nil then
		stale:Destroy()
	end
	local copy = model:Clone()
	if copy == nil then
		return
	end
	stripScripts(copy)
	copy:SetAttribute(MIRROR_ATTRIBUTE, true)
	copy.Parent = mirrorFolder
end

local function removeStaleMirrors(mirrorFolder: Instance, mirroredNames: { [string]: boolean })
	for _, child in mirrorFolder:GetChildren() do
		if child:GetAttribute(MIRROR_ATTRIBUTE) == true and not mirroredNames[child.Name] then
			child:Destroy()
		end
	end
end

-- Rojo live-sync of .rbxmx/.rbxm models can drop Model.PrimaryPart Ref links on reconnect.
-- Restore unambiguous PrimaryPart targets before auditing/mirroring so prefabs stay valid.
local function restorePrimaryPartIfDropped(model: Model, category: PrefabContractRules.PrefabCategory)
	if model.PrimaryPart ~= nil then
		return
	end
	if category == "Boss" or category == "FieldMob" or category == "TrainingDummy" then
		local root = model:FindFirstChild("HumanoidRootPart")
		if root ~= nil and root:IsA("BasePart") then
			model.PrimaryPart = root
		end
		return
	end
	local singlePart: BasePart? = nil
	for _, child in model:GetChildren() do
		if child:IsA("BasePart") then
			if singlePart ~= nil then
				return
			end
			singlePart = child
		end
	end
	if singlePart ~= nil then
		model.PrimaryPart = singlePart
	end
end

local function auditModel(model: Model): AuditEntry
	local category = PrefabContractRules.inferCategory(model.Name)
	local entry: AuditEntry = {
		prefabName = model.Name,
		category = category,
		valid = true,
		mirrored = false,
		errors = {},
		warnings = {},
	}
	-- PlayerPlotTemplate is owned by LobbyWhiteboxAdapter and has no artist contract to validate.
	if category == nil or category == "PlayerPlot" then
		return entry
	end
	restorePrimaryPartIfDropped(model, category)
	local result = PrefabContractRules.validatePrefabSnapshot(category, buildSnapshot(model))
	entry.valid = result.valid
	entry.errors = result.errors
	entry.warnings = result.warnings
	for _, message in result.errors do
		warn(string.format("%s%s (%s) error: %s", LOG_PREFIX, model.Name, category, message))
	end
	for _, message in result.warnings do
		warn(string.format("%s%s (%s) warning: %s", LOG_PREFIX, model.Name, category, message))
	end
	return entry
end

function PrefabRegistry.init(): { AuditEntry }
	if initialized then
		return auditReport
	end
	initialized = true

	local serverFolder = ensureFolder(ServerStorage)
	local mirrorFolder = ensureFolder(ReplicatedStorage)
	local report: { AuditEntry } = {}
	local mirroredNames: { [string]: boolean } = {}

	local children = serverFolder:GetChildren()
	table.sort(children, function(a: Instance, b: Instance)
		return a.Name < b.Name
	end)
	for _, child in children do
		if child:IsA("Model") then
			local okAudit, entry = pcall(auditModel, child)
			if okAudit then
				local category = entry.category
				if category ~= nil and PrefabContractRules.shouldMirrorToClient(category) then
					local okMirror = pcall(mirrorModel, mirrorFolder, child)
					entry.mirrored = okMirror
					mirroredNames[child.Name] = okMirror
				end
				table.insert(report, entry)
			else
				warn(LOG_PREFIX .. "failed to audit " .. child.Name)
			end
		end
	end
	removeStaleMirrors(mirrorFolder, mirroredNames)

	auditReport = report
	return auditReport
end

function PrefabRegistry.has(prefabName: string): boolean
	return findTemplate(prefabName) ~= nil
end

local function normalize(model: Model, category: PrefabContractRules.PrefabCategory?, options: CloneOptions?)
	local anchored = if options ~= nil then options.anchored else nil
	local massless = if options ~= nil then options.massless else nil
	local preserveBossQuery = options == nil or options.preserveBossHitboxQuery ~= false
	local forceNonColliding = category ~= nil and NON_COLLIDING_CATEGORIES[category] == true

	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			if anchored ~= nil then
				descendant.Anchored = anchored
			end
			if massless ~= nil then
				descendant.Massless = massless
			end
			if forceNonColliding then
				descendant.CanCollide = false
				descendant.CanTouch = false
				if
					category == "Boss"
					and preserveBossQuery
					and (descendant:GetAttribute("HitZone") ~= nil or descendant:GetAttribute("BreakPartId") ~= nil)
				then
					descendant.CanQuery = true
				end
			end
		end
	end
end

function PrefabRegistry.clone(
	prefabName: string,
	category: PrefabContractRules.PrefabCategory?,
	options: CloneOptions?
): Model?
	local ok, result = pcall(function(): Model?
		local template = findTemplate(prefabName)
		if template == nil then
			return nil
		end
		local copy = template:Clone()
		if copy == nil then
			return nil
		end
		normalize(copy, category or PrefabContractRules.inferCategory(prefabName), options)
		return copy
	end)
	if ok then
		return result
	end
	warn(LOG_PREFIX .. "clone failed for " .. tostring(prefabName))
	return nil
end

function PrefabRegistry.getAuditReport(): { AuditEntry }
	return auditReport
end

return PrefabRegistry
