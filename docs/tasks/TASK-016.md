# TASK-016: M5-F2a Server Pen Roster Actions & 1F Lobby Opt-in PVP Runtime Wiring

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Status**: DONE
- **Pillar**: Idle / BossAction (Milestone M5-F2a — Server Pen Roster Remote Actions, 3D Plot Refresh, Authoritative 1F Lobby PVP Duel Hits & Client PVP Targeting)

## 1. Goal (1-2 sentences)
Wire the pure `IdleSessionDomain` Pen roster transitions into `IdleLoopAdapter` (with rate limiting, `LobbyPvpEnabled` player attribute sync, and optional action feedback fields on `IdleStateSync`), and wire authoritative 1F Lobby Opt-in PVP duels (`HitPlayer`) across `CombatRuntimeAdapter` and `CombatController` using `LobbyPvpRules`.

## 2. Scope & Files
### Modify
- `src/ServerScriptService/Server/Adapters/IdleLoopAdapter.luau`
  - Handle 5 new `IdleAction` remote actions: `"DeployMonster"`, `"RecallMonster"`, `"SwapMonster"`, `"AutoDeployBest"`, `"ReleaseMonster"`.
  - Register all 5 actions in `RequestGate` (`0.25s` cooldown each).
  - Sync `player:SetAttribute("LobbyPvpEnabled", session.pvpEnabled)` on join, `TogglePvp`, and reset on leave/finalize.
  - Ensure `visualSignature` reflects deployed monster UIDs/IDs/grades so 3D Pen tokens refresh immediately after deploy/recall/swap/auto-deploy.
  - Attach optional action-feedback fields (`lastAction`, `actionOk`, `actionReason`, `actionChanged`) on `IdleStateSync` responses triggered by remote actions (omitted/nil on periodic 1s ticks and initial join).
- `src/ServerScriptService/Server/Adapters/CombatRuntimeAdapter.luau`
  - Require `ReplicatedStorage.Shared.Rules.LobbyPvpRules`.
  - Register `HitPlayer = 0.1` in `RequestGate` and route `action == "HitPlayer"` in `onCombatAction`.
  - Track per-player `spawnProtectedUntil[userId]` (`os.clock() + LobbyPvpRules.DEFAULT_CONFIG.spawnProtectionSec`) on `CharacterAdded` (and clear in `forgetPlayer`).
  - Implement authoritative `onHitPlayer(player, payload)` validating weapon cooldown/gauge/rawDamage via `CombatSessionDomain.validateAndResolveHit` and duel eligibility/range/spawn-protection/i-frame/45%-HP-cap via `LobbyPvpRules.resolveHit`, applying `defenderHumanoid:TakeDamage(pvpResult.damage)` and broadcasting `CombatHitBroadcast`.
- `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau`
  - Include eligible 1F Lobby PVP opponents (`player:GetAttribute("LobbyPvpEnabled") == true` and `other:GetAttribute("LobbyPvpEnabled") == true`, alive, within vertical band `<= 80` studs) in `aimContext` (Soft Aim) and `onHitWindow` (`action:FireServer("HitPlayer", { moveSlot = slot, targetUserId = targetPlayer.UserId })`).

### Out of Scope (Do NOT touch)
- Pure rules/domains (`PenIdleRules`, `IdleSessionDomain`, `LobbyPvpRules`, `CombatSessionDomain`, `ResponsiveUiRules`, `DataConfig`).
- `DungeonRuntimeAdapter`, `EquipmentRuntimeAdapter`, `IdleHudController`, `EquipmentHudController`, `DungeonHudController`, `FieldMobController`.
- `PenRosterController` UI (deferred to `TASK-017`), `WildHunter.csv`, `.xlsx` data sheets, or `RemoteNames.luau` (reuses existing `IdleAction`, `IdleStateSync`, `CombatAction`, `CombatHitBroadcast`).

## 3. Architecture & Safety Constraints
- Every modified file MUST remain `--!strict` and pass `stylua` + `selene` with zero warnings.
- **No Unvalidated Remote Payloads**: Validate every UID string (`type(v) == "string" and #v > 0 and #v <= 80`) and `targetUserId` (finite positive integer) before calling domain/rules.
- **No Cooldown/Gauge Burn on Rejected PVP Hits**: In `CombatRuntimeAdapter.onHitPlayer`, only commit `states[player.UserId] = combatResult.nextState` and refresh `attackUntil` when `pvpResult.accepted == true` (hit landed or evaded by i-frame). If `LobbyPvpRules.resolveHit` rejects (`NotInLobby`, `AttackerPvpOff`, `DefenderPvpOff`, `OutOfRange`, `SpawnProtected`, etc.), leave attacker state untouched.
- **Single Source of Truth for PVP Range & i-Frames**: Pass `targetPos = { x = root.Position.X, z = root.Position.Z }` and `targetHasIFrame = false` to `CombatSessionDomain.validateAndResolveHit` (matching `onHitMobs`), then pass `weaponRangeStuds = CombatTableLoader.reachFor(state.weaponType)` and `defender.hasIFrame = CombatRuntimeAdapter.isPlayerInvulnerable(targetPlayer.UserId, now)` to `LobbyPvpRules.resolveHit`.

## 4. Specification & Contracts

### 4.1 `src/ServerScriptService/Server/Adapters/IdleLoopAdapter.luau`
1. **New `RequestGate` Actions**:
   ```luau
   DeployMonster = 0.25,
   RecallMonster = 0.25,
   SwapMonster = 0.25,
   AutoDeployBest = 0.25,
   ReleaseMonster = 0.25,
   ```
2. **Remote Payload & Dispatch in `applyRemote(session, action, payload)`**:
   Define helper `readUid(value: unknown): string?` returning `value` iff `type(value) == "string" and #value > 0 and #value <= 80`.
   - `"DeployMonster"`:
     - `uid = readUid(payload.monsterUid)` -> if nil, return.
     - `ok, nextOrReason = IdleSessionDomain.deployMonster(session.profile, config, uid)`.
     - If `ok and type(nextOrReason) == "table"` -> `commitProfile(session, nextOrReason)`.
   - `"RecallMonster"`:
     - `uid = readUid(payload.monsterUid)` -> if nil, return.
     - `ok, nextOrReason = IdleSessionDomain.recallMonster(session.profile, uid)`.
     - If `ok and type(nextOrReason) == "table"` -> `commitProfile(session, nextOrReason)`.
   - `"SwapMonster"`:
     - `deployedUid = readUid(payload.deployedUid)`, `inventoryUid = readUid(payload.inventoryUid)` -> if either nil, return.
     - `ok, nextOrReason = IdleSessionDomain.swapMonster(session.profile, deployedUid, inventoryUid)`.
     - If `ok and type(nextOrReason) == "table"` -> `commitProfile(session, nextOrReason)`.
   - `"AutoDeployBest"`:
     - `ok, nextOrReason, changed = IdleSessionDomain.autoDeployBest(session.profile, config)`.
     - If `ok and type(nextOrReason) == "table" and changed == true` -> `commitProfile(session, nextOrReason)`.
   - `"ReleaseMonster"`:
     - `uid = readUid(payload.monsterUid)` -> if nil, return.
     - `ok, nextOrReason = IdleSessionDomain.releaseMonster(session.profile, uid)`.
     - If `ok and type(nextOrReason) == "table"` -> `commitProfile(session, nextOrReason)`.
3. **Optional Action Feedback on `IdleStateSync`**:
   - Extend internal `pushState(session, feedback?)` where `feedback` is optional:
     ```luau
     type ActionFeedback = {
     	action: string,
     	ok: boolean,
     	reason: string?,
     	changed: boolean?,
     }
     ```
   - When `feedback ~= nil`, attach to the outgoing snapshot table (without mutating `IdleSessionDomain`'s contract):
     - `lastAction = feedback.action`
     - `actionOk = feedback.ok`
     - `actionReason = feedback.reason`
     - `actionChanged = feedback.changed`
   - Pass `feedback` from the 5 roster actions in `applyRemote`. Periodic `tickSessions` and `onPlayerAdded` call `pushState(session)` with `nil` feedback so existing `IdleHudController` behavior is unchanged.
4. **PVP Attribute Sync**:
   - In `onPlayerAdded` (once `session` is created): `player:SetAttribute("LobbyPvpEnabled", session.pvpEnabled)`.
   - In `togglePvp`: after flipping `session.pvpEnabled`, call `session.player:SetAttribute("LobbyPvpEnabled", session.pvpEnabled)`.
   - In `finalize`: if `session.player.Parent ~= nil`, `session.player:SetAttribute("LobbyPvpEnabled", false)`.
5. **3D Pen Visual Signature**:
   - Verify `visualSignature(session, now)` includes every deployed monster's `uid`, `monsterId`, and `gradeId` (in order) so `refreshVisuals` rebuilds Pen companion tokens immediately whenever monsters are deployed, recalled, swapped, or auto-deployed.

### 4.2 `src/ServerScriptService/Server/Adapters/CombatRuntimeAdapter.luau`
1. **Spawn Protection State**:
   - Module state: `local spawnProtectedUntil: { [number]: number } = {}`.
   - In `watchPlayer(player)`: inside `CharacterAdded` (and immediately if `player.Character ~= nil` when `watchPlayer` runs), set:
     `spawnProtectedUntil[player.UserId] = os.clock() + LobbyPvpRules.DEFAULT_CONFIG.spawnProtectionSec`.
   - In `forgetPlayer(player)`: clear `spawnProtectedUntil[userId] = nil`.
2. **Authoritative `onHitPlayer(player: Player, payload: { [string]: any })`**:
   - Validate `combatData ~= nil`, `moveSlot` via `isSlot(moveSlot)`, and `targetUserId` (finite positive integer, `targetUserId ~= player.UserId`).
   - Resolve `targetPlayer = Players:GetPlayerByUserId(targetUserId)` (return if nil or `targetPlayer.Parent == nil`).
   - Resolve both characters' `Humanoid` and `HumanoidRootPart` (return if missing).
   - Resolve bridges:
     - `attackerBridge = IdleLoopAdapter.getCombatBridge(player.UserId)`
     - `defenderBridge = IdleLoopAdapter.getCombatBridge(targetPlayer.UserId)`
     - Return if either is nil.
   - Determine lobby membership via `dungeonAdapter().getPlayerFloor(userId) == nil`.
   - Also reject if vertical separation `math.abs(attackerRoot.Position.Y - defenderRoot.Position.Y) > 80` (extra safety guard against cross-floor hits).
   - Build `attackerPart: LobbyPvpRules.PvpParticipant` and `defenderPart: LobbyPvpRules.PvpParticipant`:
     - `inLobby = dungeonAdapter().getPlayerFloor(uid) == nil`
     - `pvpEnabled = bridge.pvpEnabled`
     - `alive = humanoid.Health > 0 and humanoid:GetState() ~= Enum.HumanoidStateType.Dead`
     - `pos = { x = root.Position.X, z = root.Position.Z }`
     - `maxHp = humanoid.MaxHealth`, `currentHp = humanoid.Health`
     - `hasIFrame = CombatRuntimeAdapter.isPlayerInvulnerable(targetPlayer.UserId, now)` (for defender)
     - `spawnProtectedUntil = spawnProtectedUntil[targetPlayer.UserId]` (for defender)
   - Fast pre-check `LobbyPvpRules.canDuel(attackerPart, defenderPart)` -> if false, return early before running combat resolution.
   - Resolve attacker raw damage via `CombatSessionDomain.validateAndResolveHit`:
     - `weaponType = state.weaponType`
     - `moveSlot = slot`
     - `attackerPos = { x = attackerRoot.Position.X, z = attackerRoot.Position.Z }`
     - `targetPos = { x = attackerRoot.Position.X, z = attackerRoot.Position.Z }`
     - `masteryPoints = IdleLoopAdapter.getActiveMastery(player.UserId, state.weaponType)`
     - `targetDefense = 0`
     - `targetHasIFrame = false`
     - `now = now`
     - `critRoll = rng:NextNumber()`
     - `equipmentStats = if combatCtx ~= nil then combatCtx.equipmentStats else nil`
     - If `not combatResult.accepted`, return.
   - Resolve final PVP hit via `LobbyPvpRules.resolveHit({ attacker = attackerPart, defender = defenderPart, rawDamage = combatResult.damage, isCritical = combatResult.isCritical, weaponRangeStuds = CombatTableLoader.reachFor(state.weaponType), now = now }, LobbyPvpRules.DEFAULT_CONFIG)`.
   - If `not pvpResult.accepted`, return (do NOT mutate `states[player.UserId]`).
   - Commit attacker state:
     - `states[player.UserId] = combatResult.nextState`
     - Update `attackUntil[player.UserId] = now + recovery` and `refreshWeaponVisual(player, now)`.
   - Apply damage if `not pvpResult.evaded and pvpResult.damage > 0`:
     - `defenderHumanoid:TakeDamage(pvpResult.damage)`
   - Broadcast via `hitEvent:FireAllClients(...)`:
     ```luau
     {
     	attackerUserId = player.UserId,
     	targetUserId = targetPlayer.UserId,
     	pvp = true,
     	x = defenderRoot.Position.X,
     	y = defenderRoot.Position.Y + 2.4,
     	z = defenderRoot.Position.Z,
     	fx = flat.X,
     	fz = flat.Z,
     	damage = pvpResult.damage,
     	isCritical = pvpResult.isCritical,
     	evaded = pvpResult.evaded,
     	moveSlot = moveSlot,
     }
     ```
3. **Wire `HitPlayer`**:
   - Add `elseif action == "HitPlayer" then onHitPlayer(player, body)` in `onCombatAction`.
   - Add `HitPlayer = 0.1` to `RequestGate` `Actions` table in `CombatRuntimeAdapter.init()`.

### 4.3 `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau`
1. **Helper `collectLobbyPvpTargets(rootPos: Vector3?): { { player: Player, root: BasePart } }`**:
   - Returns empty table if `rootPos == nil` or `player:GetAttribute("LobbyPvpEnabled") ~= true`.
   - Iterates `Players:GetPlayers()`: skips `other == player`, skips if `other:GetAttribute("LobbyPvpEnabled") ~= true`.
   - Checks `other.Character` has alive `Humanoid` (`Health > 0`) and `HumanoidRootPart` (`BasePart`) within vertical distance `math.abs(otherRoot.Position.Y - rootPos.Y) <= 80`.
   - Collects matching `{ player = other, root = otherRoot }`.
2. **Soft Aim (`aimContext`)**:
   - Append each collected PVP target to `targets` with `id = "PvpPlayer_" .. tostring(entry.player.UserId)`, `pos = { x = entry.root.Position.X, z = entry.root.Position.Z }`, `alive = true`.
3. **Hit Window (`onHitWindow`)**:
   - Preserve existing priority order for dungeon PvE: Boss -> Field Mobs -> **Lobby PVP Opponent** -> Training Dummy.
   - For Lobby PVP Opponent: find nearest candidate from `collectLobbyPvpTargets(root.Position)` within `CombatTableLoader.reachFor(weaponType) + 4` horizontal studs. If found, fire:
     `action:FireServer("HitPlayer", { moveSlot = slot, targetUserId = nearest.player.UserId })`
     and `return`.

## 5. Edge Cases to Verify
- Malformed `IdleAction` payloads (nil/empty/over-80-char UIDs, non-string UIDs) are silently ignored without throwing or mutating profile state.
- `AutoDeployBest` when already optimal does NOT call `commitProfile` unnecessarily, yet still responds via `pushState` with `actionOk = true, actionChanged = false`.
- `CombatRuntimeAdapter.onHitPlayer` rejects self-hit, offline/non-existent `targetUserId`, NaN/Inf/float `targetUserId`, either player in a dungeon floor, either player with `pvpEnabled == false`, dead attacker/defender, spawn-protected defender, and out-of-range attacks without consuming attacker gauge/cooldowns.
- Dodging defender (`isPlayerInvulnerable == true`) receives 0 damage (`evaded = true`), while attacker's swing still completes normally.

## 6. Acceptance Criteria (Automated Tests Only)
- [x] `IdleLoopAdapter.luau` wires all 5 Pen roster actions with `RequestGate`, `LobbyPvpEnabled` attribute sync, 3D visual signature refresh, and optional action feedback on `IdleStateSync`.
- [x] `CombatRuntimeAdapter.luau` wires `HitPlayer` using `LobbyPvpRules.resolveHit` + 3s spawn protection + `isPlayerInvulnerable` i-frames + `CombatHitBroadcast`.
- [x] `CombatController.client.luau` includes eligible 1F Lobby PVP opponents in Soft Aim and fires `HitPlayer` within weapon reach.
- [x] All modified files are `--!strict`, zero hardcoded player-facing strings added, and clean teardown is preserved.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + `content-check` + `lune`).
