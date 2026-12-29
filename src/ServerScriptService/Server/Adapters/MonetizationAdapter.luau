--!strict
-- Thin MarketplaceService monetization adapter:
-- 1) 5-tier Permanent Step-Up EXP Gamepass reconciliation & sequential purchase grant
-- 2) 30-Day Personal Monthly Boost DevProduct idempotent ProcessReceipt with DocumentService flush
-- 3) Rate-limited client purchase prompt RemoteEvent (1.0s RequestGate).

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MonetizationConfig = require(ReplicatedStorage.Shared.Config.MonetizationConfig)
local RemoteNames = require(ReplicatedStorage.Shared.Config.RemoteNames)
local MonetizationRules = require(ReplicatedStorage.Shared.Rules.MonetizationRules)
local IdleSessionDomain = require(script.Parent.Parent.Domain.IdleSessionDomain)
local RequestGate = require(script.Parent.Parent.Domain.RequestGate)
local IdleLoopAdapter = require(script.Parent.IdleLoopAdapter)

local MonetizationAdapter = {}

local started = false
local requestGate: RequestGate.RequestGate<number>? = nil
local actionEvent: RemoteEvent? = nil
local stateEvent: RemoteEvent? = nil
local actionConnection: RBXScriptConnection? = nil
local gamePassConnection: RBXScriptConnection? = nil
local removingConnection: RBXScriptConnection? = nil
local sessionReadyDisconnect: (() -> ())? = nil
local busyReceipts: { [string]: boolean } = {}
local monthlyGrantListeners: { (number) -> () } = {}

function MonetizationAdapter.onMonthlyBoostGranted(listener: (number) -> ()): () -> ()
	table.insert(monthlyGrantListeners, listener)
	local active = true
	return function()
		if not active then
			return
		end
		active = false
		local idx = table.find(monthlyGrantListeners, listener)
		if idx ~= nil then
			table.remove(monthlyGrantListeners, idx)
		end
	end
end

local function ensureRemote(parent: Instance, name: string): RemoteEvent
	local existing = parent:FindFirstChild(name)
	if existing ~= nil and existing:IsA("RemoteEvent") then
		return existing
	end
	if existing ~= nil then
		existing:Destroy()
	end
	local remote = Instance.new("RemoteEvent")
	remote.Name = name
	remote.Parent = parent
	return remote
end

local function ensureRemotes(): (RemoteEvent, RemoteEvent)
	local existing = ReplicatedStorage:FindFirstChild(RemoteNames.Folder)
	local folder: Folder
	if existing ~= nil and existing:IsA("Folder") then
		folder = existing
	else
		if existing ~= nil then
			existing:Destroy()
		end
		folder = Instance.new("Folder")
		folder.Name = RemoteNames.Folder
		folder.Parent = ReplicatedStorage
	end
	return ensureRemote(folder, RemoteNames.MonetizationAction), ensureRemote(folder, RemoteNames.MonetizationStateSync)
end

local function pushState(player: Player, action: string, ok: boolean, reason: string?)
	local remote = stateEvent
	if remote == nil or player.Parent == nil then
		return
	end
	local profile = IdleLoopAdapter.getProfile(player.UserId)
	local tier = if profile ~= nil then profile.expPassTier else 0
	local expiresAt = if profile ~= nil then profile.monthlyBoostExpiresAt else 0
	local now = os.time()
	IdleLoopAdapter.syncAttributes(player.UserId)
	remote:FireClient(player, {
		action = action,
		ok = ok,
		reason = reason,
		expPassTier = tier,
		monthlyBoostExpiresAt = expiresAt,
		monthlyRemainingDays = MonetizationRules.getMonthlyBoostRemainingDays(expiresAt, now),
		totalExpMultiplier = MonetizationRules.getTotalExpMultiplier(tier, expiresAt, now),
		eliteBossDropMultiplier = MonetizationRules.getEliteBossDropMultiplier(expiresAt, now),
		nextStepUpTier = MonetizationRules.getNextStepUpTier(tier),
	})
end

local function findTierByGamePassId(gamePassId: number): MonetizationRules.StepUpTier?
	if type(gamePassId) ~= "number" or gamePassId <= 0 or gamePassId ~= math.floor(gamePassId) then
		return nil
	end
	for _, tier in ipairs(MonetizationRules.getStepUpTiers()) do
		if tier.gamePassId == gamePassId then
			return tier
		end
	end
	return nil
end

local function reconcileOwnedGamePasses(player: Player)
	local userId = player.UserId
	local profile = IdleLoopAdapter.getProfile(userId)
	if profile == nil or player.Parent == nil then
		return
	end
	local highestOwned = profile.expPassTier
	for _, entry in ipairs(MonetizationRules.getStepUpTiers()) do
		if entry.gamePassId > 0 and entry.tier > highestOwned then
			local ok, owns =
				pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, userId, entry.gamePassId)
			if ok and owns == true and entry.tier > highestOwned then
				highestOwned = entry.tier
			end
		end
	end
	if player.Parent == nil then
		return
	end
	local latest = IdleLoopAdapter.getProfile(userId)
	if latest == nil then
		return
	end
	if highestOwned > latest.expPassTier then
		local nextProfile = IdleSessionDomain.cloneProfile(latest)
		nextProfile.expPassTier = highestOwned
		IdleLoopAdapter.updateProfile(userId, nextProfile)
	end
	pushState(player, "Reconcile", true, nil)
end

local function onGamePassPurchaseFinished(player: Player, gamePassId: number, wasPurchased: boolean)
	if player.Parent == nil or wasPurchased ~= true then
		return
	end
	local matchedTier = findTierByGamePassId(gamePassId)
	if matchedTier == nil then
		return
	end
	local profile = IdleLoopAdapter.getProfile(player.UserId)
	if profile == nil then
		return
	end
	local targetTier = matchedTier.tier
	if targetTier <= profile.expPassTier then
		pushState(player, "GamePassGrant", true, nil)
		return
	end
	-- Enforce sequential Step-Up or reconcile highest owned tier cleanly.
	if targetTier ~= profile.expPassTier + 1 then
		local ok, owns = pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, player.UserId, gamePassId)
		if not (ok and owns == true) then
			pushState(player, "GamePassGrant", false, "NonSequentialTier")
			return
		end
	end
	local nextProfile = IdleSessionDomain.cloneProfile(profile)
	nextProfile.expPassTier = math.max(profile.expPassTier, targetTier)
	if not IdleLoopAdapter.updateProfile(player.UserId, nextProfile) then
		pushState(player, "GamePassGrant", false, "ProfileUpdateFailed")
		return
	end
	IdleLoopAdapter.flushDocument(player.UserId)
	pushState(player, "GamePassGrant", true, nil)
end

local function processReceipt(receiptInfo: { [string]: any }): Enum.ProductPurchaseDecision
	local playerId = receiptInfo.PlayerId
	local productId = receiptInfo.ProductId
	local purchaseId = if receiptInfo.PurchaseId ~= nil then tostring(receiptInfo.PurchaseId) else ""
	if
		type(playerId) ~= "number"
		or playerId ~= playerId
		or type(productId) ~= "number"
		or productId ~= productId
		or purchaseId == ""
	then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	local player = Players:GetPlayerByUserId(playerId)
	if player == nil or player.Parent == nil then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local profile = IdleLoopAdapter.getProfile(playerId)
	if profile == nil then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	if busyReceipts[purchaseId] == true then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	busyReceipts[purchaseId] = true

	local function finish(decision: Enum.ProductPurchaseDecision): Enum.ProductPurchaseDecision
		busyReceipts[purchaseId] = nil
		return decision
	end

	-- Already recorded in profile ledger: confirm save without granting twice.
	if profile.processedReceipts[purchaseId] ~= nil then
		if IdleLoopAdapter.flushDocument(playerId) then
			return finish(Enum.ProductPurchaseDecision.PurchaseGranted)
		end
		return finish(Enum.ProductPurchaseDecision.NotProcessedYet)
	end

	local monthlyCfg = MonetizationConfig.MonthlyBoost
	if monthlyCfg.devProductId <= 0 or productId ~= monthlyCfg.devProductId then
		return finish(Enum.ProductPurchaseDecision.NotProcessedYet)
	end

	local now = os.time()
	local recorded, nextLedger = MonetizationRules.recordReceiptIdempotent(
		profile.processedReceipts,
		purchaseId,
		now,
		MonetizationConfig.ReceiptLedgerMaxEntries
	)
	if not recorded then
		if IdleLoopAdapter.flushDocument(playerId) then
			return finish(Enum.ProductPurchaseDecision.PurchaseGranted)
		end
		return finish(Enum.ProductPurchaseDecision.NotProcessedYet)
	end

	local nextProfile = IdleSessionDomain.cloneProfile(profile)
	nextProfile.processedReceipts = nextLedger
	nextProfile.monthlyBoostExpiresAt =
		MonetizationRules.extendMonthlyBoost(profile.monthlyBoostExpiresAt, now, monthlyCfg.durationDays)

	if not IdleLoopAdapter.updateProfile(playerId, nextProfile) then
		return finish(Enum.ProductPurchaseDecision.NotProcessedYet)
	end
	local saved = IdleLoopAdapter.flushDocument(playerId)
	if not saved then
		warn("[Monetization] DocumentService flush failed for purchaseId=" .. purchaseId .. "; deferring retry")
		return finish(Enum.ProductPurchaseDecision.NotProcessedYet)
	end

	pushState(player, "MonthlyBoostGranted", true, nil)
	for _, listener in table.clone(monthlyGrantListeners) do
		local ok, err = pcall(listener, playerId)
		if not ok then
			warn("[Monetization] MonthlyBoost listener error: " .. tostring(err))
		end
	end
	return finish(Enum.ProductPurchaseDecision.PurchaseGranted)
end

local function onClientAction(player: Player, action: unknown, payload: unknown)
	if player.Parent == nil or type(action) ~= "string" or requestGate == nil then
		return
	end
	if requestGate:check(player.UserId, action) ~= true then
		return
	end
	if payload ~= nil and type(payload) ~= "table" then
		pushState(player, action, false, "BadPayload")
		return
	end

	local profile = IdleLoopAdapter.getProfile(player.UserId)
	if profile == nil then
		pushState(player, action, false, "NoSession")
		return
	end

	if action == "RequestSync" then
		pushState(player, action, true, nil)
		return
	elseif action == "PromptStepUpPass" then
		local nextTier = MonetizationRules.getNextStepUpTier(profile.expPassTier)
		if nextTier == nil then
			pushState(player, action, false, "MaxTierReached")
			return
		end
		if nextTier.gamePassId <= 0 then
			pushState(player, action, false, "ProductNotConfigured")
			return
		end
		local ok = pcall(MarketplaceService.PromptGamePassPurchase, MarketplaceService, player, nextTier.gamePassId)
		pushState(player, action, ok, if ok then nil else "PromptFailed")
		return
	elseif action == "PromptMonthlyBoost" then
		local productId = MonetizationConfig.MonthlyBoost.devProductId
		if productId <= 0 then
			pushState(player, action, false, "ProductNotConfigured")
			return
		end
		local ok = pcall(MarketplaceService.PromptProductPurchase, MarketplaceService, player, productId)
		pushState(player, action, ok, if ok then nil else "PromptFailed")
		return
	end
end

function MonetizationAdapter.init()
	if started then
		return
	end
	started = true

	actionEvent, stateEvent = ensureRemotes()
	requestGate = RequestGate.new({
		Actions = {
			RequestSync = 0.5,
			PromptStepUpPass = 1.0,
			PromptMonthlyBoost = 1.0,
		},
		Capacity = 6,
		RefillPerSecond = 2,
		MaxActionLength = 32,
		Clock = os.clock,
	})

	actionConnection = actionEvent.OnServerEvent:Connect(onClientAction)
	gamePassConnection = MarketplaceService.PromptGamePassPurchaseFinished:Connect(onGamePassPurchaseFinished)

	MarketplaceService.ProcessReceipt = function(receiptInfo: { [string]: any })
		local purchaseId = if type(receiptInfo) == "table" and receiptInfo.PurchaseId ~= nil
			then tostring(receiptInfo.PurchaseId)
			else ""
		local ok, decision = pcall(processReceipt, receiptInfo)
		if purchaseId ~= "" then
			busyReceipts[purchaseId] = nil
		end
		if not ok then
			warn("[Monetization] ProcessReceipt error: " .. tostring(decision))
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		return decision
	end

	sessionReadyDisconnect = IdleLoopAdapter.onSessionReady(function(player: Player)
		task.spawn(reconcileOwnedGamePasses, player)
	end)

	removingConnection = Players.PlayerRemoving:Connect(function(player: Player)
		if requestGate ~= nil then
			requestGate:forget(player.UserId)
		end
	end)

	game:BindToClose(function()
		if actionConnection ~= nil then
			actionConnection:Disconnect()
			actionConnection = nil
		end
		if gamePassConnection ~= nil then
			gamePassConnection:Disconnect()
			gamePassConnection = nil
		end
		if removingConnection ~= nil then
			removingConnection:Disconnect()
			removingConnection = nil
		end
		if sessionReadyDisconnect ~= nil then
			sessionReadyDisconnect()
			sessionReadyDisconnect = nil
		end
	end)
end

return MonetizationAdapter
