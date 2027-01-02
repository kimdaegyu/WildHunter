--!strict
-- Central drop point for Tripo prefabs: ServerStorage.Prefabs.
-- Validates models against PrefabContractRules, mirrors client-visible categories to
-- ReplicatedStorage.Prefabs, and hands out normalized clones. Every lookup is whitebox-safe:
-- missing prefabs return nil/false and an empty folder never warns.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local PrefabContractRules = require(ReplicatedStorage.Shared.Rules.PrefabContractRules)

local PrefabRegistry = {}
local Life = require(ReplicatedStorage.Shared.Rules.ResourceLifecycleRules)
local mirrors = Life.new()
local copies: { [string]: Instance } = {}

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
local TEMP_FOLDER_NAME = "Temp"
local MIRROR_ATTRIBUTE = "PrefabRegistryMirror"
local LOG_PREFIX = "[PrefabRegistry] "

local NON_COLLIDING_CATEGORIES: { [string]: boolean } = {
	Weapon = true,
	MobWeapon = true,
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

local function firstBoneMeshPart(model: Model): MeshPart?
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("MeshPart") then
			for _, child in descendant:GetDescendants() do
				if child:IsA("Bone") then
					return descendant
				end
			end
		end
	end
	return nil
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
		hasHumanoidRigDescription = model:FindFirstChildOfClass("HumanoidRigDescription") ~= nil,
		hasAnimationController = model:FindFirstChildWhichIsA("AnimationController") ~= nil,
		hasHumanoid = model:FindFirstChildOfClass("Humanoid") ~= nil,
	}
end

local function stripScripts(root: Instance)
	if root:IsA("LuaSourceContainer") then
		root:Destroy()
		return
	end
	for _, descendant in root:GetDescendants() do
		if descendant:IsA("LuaSourceContainer") then
			descendant:Destroy()
		end
	end
end

local function findTemplate(prefabPath: string): Instance?
	if type(prefabPath) ~= "string" or prefabPath == "" then
		return nil
	end
	local folder = ServerStorage:FindFirstChild(FOLDER_NAME)
	if folder == nil then
		return nil
	end
	local current: Instance = folder
	local walked = false
	for segment in string.gmatch(prefabPath, "[^/]+") do
		local nextChild = current:FindFirstChild(segment)
		if nextChild == nil then
			return nil
		end
		current = nextChild
		walked = true
	end
	if not walked then
		return nil
	end
	if (current:IsA("Model") or current:IsA("BasePart")) and current.Archivable then
		return current
	end
	return nil
end

local function mirrorInstance(mirrorFolder: Instance, source: Instance)
	local stale = mirrorFolder:FindFirstChild(source.Name)
	if stale ~= nil then
		stale:Destroy()
	end
	local copy = source:Clone()
	if copy == nil then
		return
	end
	stripScripts(copy)
	copy:SetAttribute(MIRROR_ATTRIBUTE, true)
	copy.Parent = mirrorFolder
end

local function removeStaleMirrors(
	mirrorFolder: Instance,
	mirroredNames: { [string]: boolean },
	mirroredFolders: { [string]: boolean }?
)
	for _, child in mirrorFolder:GetChildren() do
		if
			PrefabContractRules.shouldDestroyStaleMirror(
				child:IsA("Folder"),
				child:GetAttribute(MIRROR_ATTRIBUTE) == true,
				child.Name,
				mirroredNames,
				mirroredFolders
			)
		then
			if mirroredFolders ~= nil and child.Name == TEMP_FOLDER_NAME then
				continue
			end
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
	if category == "Boss" and model:FindFirstChildOfClass("HumanoidRigDescription") ~= nil then
		local skinned = firstBoneMeshPart(model)
		if skinned ~= nil then
			model.PrimaryPart = skinned
			return
		end
		local fallback = model:FindFirstChildWhichIsA("BasePart", true)
		if fallback ~= nil then
			model.PrimaryPart = fallback
		end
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

local function auditModelWithCategory(
	model: Model,
	category: PrefabContractRules.PrefabCategory?,
	prefabPath: string
): AuditEntry
	local entry: AuditEntry = {
		prefabName = prefabPath,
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
		warn(string.format("%s%s (%s) error: %s", LOG_PREFIX, prefabPath, category, message))
	end
	for _, message in result.warnings do
		warn(string.format("%s%s (%s) warning: %s", LOG_PREFIX, prefabPath, category, message))
	end
	return entry
end

local function auditModel(model: Model): AuditEntry
	return auditModelWithCategory(model, PrefabContractRules.inferCategory(model.Name), model.Name)
end

local function isStageFolderName(name: string): boolean
	return string.match(name, "^Stage%d+$") ~= nil or name == "Tutorial"
end

local function ensureMirrorSubfolder(mirrorFolder: Instance, name: string): Folder
	local existing = mirrorFolder:FindFirstChild(name)
	if existing ~= nil and existing:IsA("Folder") then
		existing:SetAttribute(MIRROR_ATTRIBUTE, true)
		return existing
	end
	if existing ~= nil then
		existing:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = name
	folder:SetAttribute(MIRROR_ATTRIBUTE, true)
	folder.Parent = mirrorFolder
	return folder
end

-- ReplicatedStorage is shared across players. Keep one script-stripped model per
-- path while a pen, reveal, pending request or active room still references it.
function PrefabRegistry.setMirrors(owner: string, desired: { [string]: boolean })
	local wanted: { [string]: boolean } = {}
	for path, enabled in desired do
		if not enabled then
			continue
		end
		local folder = path:match("^([^/]+)/[^/]+$")
		if not folder or not isStageFolderName(folder) then
			continue
		end
		local resolved = path
		local source = findTemplate(path)
		if not source then
			resolved = PrefabContractRules.resolveStageFallbackPath(path) or path
			source = findTemplate(resolved)
		end
		if source and source:IsA("Model") then
			wanted[resolved] = true
		end
	end
	local delta = Life.replace(mirrors, owner, wanted)
	for _, path in delta.release do
		local copy = copies[path]
		if copy then
			copy:Destroy()
			copies[path] = nil
		end
	end
	for _, path in delta.acquire do
		local source = findTemplate(path)
		if not source or not source.Parent then
			continue
		end
		local parent = ensureMirrorSubfolder(ensureFolder(ReplicatedStorage), source.Parent.Name)
		local ok = pcall(mirrorInstance, parent, source)
		if ok then
			copies[path] = parent:FindFirstChild(source.Name)
		end
	end
	return wanted
end

local function normalizePart(part: BasePart, category: PrefabContractRules.PrefabCategory?, options: CloneOptions?)
	local anchored = if options ~= nil then options.anchored else nil
	local massless = if options ~= nil then options.massless else nil
	local forceNonColliding = category ~= nil and NON_COLLIDING_CATEGORIES[category] == true
	if anchored ~= nil then
		part.Anchored = anchored
	end
	if massless ~= nil then
		part.Massless = massless
	end
	if forceNonColliding then
		part.CanCollide = false
		part.CanTouch = false
	end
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

local function inferCloneCategory(
	prefabPath: string,
	category: PrefabContractRules.PrefabCategory?
): PrefabContractRules.PrefabCategory?
	if category ~= nil then
		return category
	end
	local fromPath = PrefabContractRules.inferCategory(prefabPath)
	if fromPath ~= nil then
		return fromPath
	end
	local leaf = string.match(prefabPath, "([^/]+)$")
	if leaf == nil then
		return nil
	end
	return PrefabContractRules.inferCategory(leaf)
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
	local mirroredFolders: { [string]: boolean } = {}
	for _, child in children do
		if child:IsA("Folder") and isStageFolderName(child.Name) then
			mirroredFolders[child.Name] = true
			local stageMirror = ensureMirrorSubfolder(mirrorFolder, child.Name)
			local stageMirrored: { [string]: boolean } = {}
			local stageChildren = child:GetChildren()
			table.sort(stageChildren, function(a: Instance, b: Instance)
				return a.Name < b.Name
			end)
			for _, stageChild in stageChildren do
				if stageChild:IsA("Model") then
					local prefabPath = child.Name .. "/" .. stageChild.Name
					local category = PrefabContractRules.inferCategory(prefabPath)
					local okAudit, entry = pcall(auditModelWithCategory, stageChild, category, prefabPath)
					if okAudit then
						entry.mirrored = false -- acquired on demand by setMirrors
						table.insert(report, entry)
					else
						warn(LOG_PREFIX .. "failed to audit " .. prefabPath)
					end
				end
			end
			removeStaleMirrors(stageMirror, stageMirrored)
		elseif child:IsA("Folder") and (child.Name == "GymProps" or child.Name == "GymGear") then
			mirroredFolders[child.Name] = true
			local propMirror = ensureMirrorSubfolder(mirrorFolder, child.Name)
			local propMirrored: { [string]: boolean } = {}
			for _, propChild in child:GetChildren() do
				if propChild:IsA("Model") or propChild:IsA("BasePart") then
					local okMirror = pcall(mirrorInstance, propMirror, propChild)
					propMirrored[propChild.Name] = okMirror
				end
			end
			removeStaleMirrors(propMirror, propMirrored)
		elseif child:IsA("Folder") and (child.Name == "UserWeapon" or child.Name == "MonsterWeapon") then
			mirroredFolders[child.Name] = true
			local weaponMirror = ensureMirrorSubfolder(mirrorFolder, child.Name)
			local weaponMirrored: { [string]: boolean } = {}
			local weaponChildren = child:GetChildren()
			table.sort(weaponChildren, function(a: Instance, b: Instance)
				return a.Name < b.Name
			end)
			for _, weaponChild in weaponChildren do
				if weaponChild:IsA("Model") or weaponChild:IsA("BasePart") then
					local prefabPath = child.Name .. "/" .. weaponChild.Name
					if weaponChild:IsA("Model") then
						local category: PrefabContractRules.PrefabCategory = if child.Name == "UserWeapon"
							then "Weapon"
							else "MobWeapon"
						local okAudit, entry = pcall(auditModelWithCategory, weaponChild, category, prefabPath)
						if okAudit then
							local okMirror = pcall(mirrorInstance, weaponMirror, weaponChild)
							entry.mirrored = okMirror
							weaponMirrored[weaponChild.Name] = okMirror
							table.insert(report, entry)
						else
							warn(LOG_PREFIX .. "failed to audit " .. prefabPath)
						end
					else
						local okMirror = pcall(mirrorInstance, weaponMirror, weaponChild)
						weaponMirrored[weaponChild.Name] = okMirror
					end
				end
			end
			removeStaleMirrors(weaponMirror, weaponMirrored)
		elseif child:IsA("Model") then
			local okAudit, entry = pcall(auditModel, child)
			if okAudit then
				local category = entry.category
				if category ~= nil and PrefabContractRules.shouldMirrorToClient(category) then
					local okMirror = pcall(mirrorInstance, mirrorFolder, child)
					entry.mirrored = okMirror
					mirroredNames[child.Name] = okMirror
				end
				table.insert(report, entry)
			else
				warn(LOG_PREFIX .. "failed to audit " .. child.Name)
			end
		elseif child:IsA("BasePart") then
			local category = PrefabContractRules.inferCategory(child.Name)
			if category ~= nil and PrefabContractRules.shouldMirrorToClient(category) then
				local okMirror = pcall(mirrorInstance, mirrorFolder, child)
				mirroredNames[child.Name] = okMirror
			end
		end
	end
	removeStaleMirrors(mirrorFolder, mirroredNames, mirroredFolders)

	local tempSource = serverFolder:FindFirstChild(TEMP_FOLDER_NAME)
	local tempMirror = mirrorFolder:FindFirstChild(TEMP_FOLDER_NAME)
	if tempSource ~= nil then
		if tempMirror == nil or not tempMirror:IsA("Folder") then
			if tempMirror ~= nil then
				tempMirror:Destroy()
			end
			local folder = Instance.new("Folder")
			folder.Name = TEMP_FOLDER_NAME
			folder.Parent = mirrorFolder
			tempMirror = folder
		end
		local tempMirrored: { [string]: boolean } = {}
		local tempChildren = tempSource:GetChildren()
		table.sort(tempChildren, function(a: Instance, b: Instance)
			return a.Name < b.Name
		end)
		for _, child in tempChildren do
			if child:IsA("Model") or child:IsA("BasePart") then
				local okMirror = pcall(mirrorInstance, tempMirror, child)
				tempMirrored[child.Name] = okMirror
			end
		end
		removeStaleMirrors(tempMirror, tempMirrored)
	elseif tempMirror ~= nil then
		tempMirror:Destroy()
	end

	auditReport = report
	return auditReport
end

function PrefabRegistry.has(prefabName: string): boolean
	return findTemplate(prefabName) ~= nil
end

function PrefabRegistry.cloneInstance(
	prefabPath: string,
	category: PrefabContractRules.PrefabCategory?,
	options: CloneOptions?
): Instance?
	local ok, result = pcall(function(): Instance?
		local template = findTemplate(prefabPath)
		if template == nil then
			return nil
		end
		local copy = template:Clone()
		if copy == nil then
			return nil
		end
		stripScripts(copy)
		local resolved = inferCloneCategory(prefabPath, category)
		if copy:IsA("Model") then
			normalize(copy, resolved, options)
		elseif copy:IsA("BasePart") then
			normalizePart(copy, resolved, options)
			for _, descendant in copy:GetDescendants() do
				if descendant:IsA("BasePart") then
					normalizePart(descendant, resolved, options)
				end
			end
		end
		return copy
	end)
	if ok then
		return result
	end
	warn(LOG_PREFIX .. "clone failed for " .. tostring(prefabPath))
	return nil
end

function PrefabRegistry.clone(
	prefabName: string,
	category: PrefabContractRules.PrefabCategory?,
	options: CloneOptions?
): Model?
	local copy = PrefabRegistry.cloneInstance(prefabName, category, options)
	if copy ~= nil and copy:IsA("Model") then
		return copy
	end
	if copy ~= nil then
		copy:Destroy()
	end
	return nil
end

function PrefabRegistry.getAuditReport(): { AuditEntry }
	return auditReport
end

return PrefabRegistry
