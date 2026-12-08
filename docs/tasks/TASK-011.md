# TASK-011: M5-D2 Field Mob Swarm Runtime Adapter, Client Interpolation & AoE Cleave Loop

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Status**: DONE
- **Pillar**: HackAndSlash (Milestone M5-D2 — Playable B1F–B15F Mob Swarm, Binary Motion Sync, AoE Cleave & Egg/Loot Feedback)

## 1. Goal (1-2 sentences)
Wire `FieldMobDomain` + `MobMotionCodec` (`TASK-010`) into the live dungeon server and client so B1F–B15F field mobs run server-authoritatively with zero server Workspace part overhead, replicate via `UnreliableRemoteEvent` (`MobMotionSync`) into a pure `MobMotionBuffer` 60fps client interpolator, and respond to multi-target weapon cleaves (`HitMobs`) with Hunter EXP, dropped eggs auto-placed into open Pen slots, and 3D floating loot feedback.

## 2. Scope & Files
### Create
- `src/ReplicatedStorage/Shared/Util/MobMotionBuffer.luau` (100% pure Luau `--!strict` snapshot history, shortest-arc yaw interpolation, and bounded velocity extrapolation ported from KDS `UnitMotionBuffer`)
- `src/StarterPlayer/StarterPlayerScripts/Client/FieldMobController.client.luau` (thin client receiver for `UnreliableRemoteEvent` `MobMotionSync` + `FieldLootNotify`, client-only whitebox/prefab mob pool under `Workspace.WildHunterFieldMobs`, stud-scaled name/HP `BillboardGui`, hit-flash, and 3D floating loot popups)
- `tests/unit/MobMotionBuffer.spec.luau`

### Modify
- `src/ReplicatedStorage/Shared/Config/RemoteNames.luau` — add `MobMotionSync = "MobMotionSync"` and `FieldLootNotify = "FieldLootNotify"`.
- `src/ReplicatedStorage/Shared/Config/CombatTableLoader.luau` & `tests/unit/CombatTableLoader.spec.luau` — add pure `CleaveSpec` type and `CombatTableLoader.cleaveSpecFor(weaponType, moveSlot): CleaveSpec`.
- `src/ServerScriptService/Server/Adapters/IdleLoopAdapter.luau` — export `grantDroppedEgg(userId: number, eggId: number): boolean` using `IdleSessionDomain.placeEgg`.
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau` — integrate per-floor `FieldMobDomain` swarms, sync party HP scaling from `runtime.session.fieldMobScaling`, step swarm at 10Hz, apply `MobAttackEvent` (respecting dodge i-frames), broadcast `MobMotionCodec` packets over `UnreliableRemoteEvent`, and export `applyPlayerMobCleave` + `getPlayerFloor`.
- `src/ServerScriptService/Server/Adapters/CombatRuntimeAdapter.luau` — register `HitMobs` in `RequestGate` and validate/forward multi-target field cleave attacks via `CombatSessionDomain.validateAndResolveHit` -> `DungeonRuntimeAdapter.applyPlayerMobCleave`.
- `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau` — include alive local mobs in `Workspace.WildHunterFieldMobs` inside `aimContext()` and fire `CombatAction("HitMobs", { moveSlot, dirX, dirZ })` in `onHitWindow()` when field mobs are in cleave range.
- `src/localization/WildHunter.csv` (then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly` to regenerate `WildHunter.rojo.csv` and `src/ReplicatedStorage/Core/LocalizationKeys.luau`).

### Out of Scope (Do NOT touch)
- `DataConfig.PlayerProfile` schema migration (`schemaVersion = 2`), persistent material/egg inventory tables, Crafting / 8-Part Armor / Accessory modals (`TASK-012` / M5-E).
- `.xlsx` data sheets, atlas PNGs, or existing pure rule/domain files (`FieldMobDomain.luau`, `MobMotionCodec.luau`, `DungeonRuntimeDomain.luau`, `BossCombatFSM.luau`, `DungeonSessionRules.luau`, `ResponsiveUiRules.luau`).
- Existing Style 1 HUD layouts (`IdleHudController`, `DungeonHudController`, `ResponsiveUiRules`). Keep loot feedback as 3D stud-scaled world `BillboardGui` popups so zero 2D HUD rects change.

## 3. Reference (KDS Pinpoint Reuse)
- From `docs/kds-index.md`: `D:\KDefenceSimulator\src\ReplicatedStorage\Shared\Util\UnitMotionBuffer.luau` — port the bounded snapshot history (`MAX_HISTORY_SAMPLES`), out-of-order timestamp guard, revision reset, linear interpolation, and gap-bounded velocity extrapolation pattern into 100% pure Luau (`MobMotionBuffer.luau`, no `CFrame` or `game` calls).

## 4. Mandatory Harness Rules
- **Pure Logic Boundary**: `MobMotionBuffer.luau` and `CombatTableLoader.luau` MUST remain 100% pure Luau with `--!strict` (ZERO `game`, `workspace`, `Players`, `RunService`, `Instance`, `task`, `CFrame`, `Vector3`).
- **Server Zero-Part Mob Architecture**: `DungeonRuntimeAdapter.luau` MUST NOT create any Workspace `Part`/`Model` for field mobs. Server holds pure `FieldMobDomain.FloorMobSwarmState` only and streams `MobMotionCodec` buffers over `UnreliableRemoteEvent` (`Remotes.MobMotionSync`) exclusively to players currently on that floor.
- **Responsive UI & 3D World Labels (`docs/UI_GUIDELINES.md`)**:
  - Every `BillboardGui` in `FieldMobController.client.luau` (mob nameplate/HP bar & 3D floating loot text) MUST use stud-based `UDim2.fromScale(studsW, studsH)` — NEVER pixel offsets — and set `AutoLocalize = false`.
  - Use `UIThemeTokens` / `UITheme.color(...)` for loot/HP/alert colors rather than arbitrary ad-hoc hex values where tokens exist.
- **Asset Spec (`docs/ASSET_SPEC.md`)**:
  - Check `ReplicatedStorage:FindFirstChild("Prefabs")` -> `monster.prefabName` (`Mob_MossSlime`, `Mob_FangBoar`, `Mob_CaveStalker`) first; if absent, build clean anchored client-only whitebox silhouettes with `PrimaryPart = HumanoidRootPart` (`CanCollide = false`, `CanQuery = false`), `Attachment` `UI_Overhead`, and attributes `MobId`, `MonsterId`, `Alive`, `Floor`.
- **Zero Hardcoded UI Strings**:
  - Add the 4 EN + KO rows from Section 5.8 to `src/localization/WildHunter.csv` and run `scripts/sync-content.ps1 -LocalizationOnly`.

## 5. Specification & Data Contracts

### 5.1 `src/ReplicatedStorage/Shared/Util/MobMotionBuffer.luau` (100% Pure Luau)
```luau
export type MobVisualState = "Dead" | "Idle" | "Chase" | "Attack"

export type Sample = {
	time: number,
	x: number,
	y: number,
	z: number,
	yawRad: number,
	hpRatio: number,
	state: MobVisualState,
}

export type History = {
	revision: number,
	samples: { Sample },
}

export type SampledPose = {
	x: number,
	y: number,
	z: number,
	yawRad: number,
	hpRatio: number,
	state: MobVisualState,
}
```
Constants:
- `MobMotionBuffer.MAX_HISTORY_SAMPLES = 8`
- `MobMotionBuffer.DEFAULT_INTERP_DELAY_SEC = 0.12`
- `MobMotionBuffer.DEFAULT_MAX_EXTRAPOLATION_SEC = 0.15`
- `MobMotionBuffer.MAX_VELOCITY_SAMPLE_GAP_SEC = 0.35`

Required pure functions (immutable: never mutate caller `history` tables):
1. `MobMotionBuffer.lerpAngle(fromRad: number, toRad: number, alpha: number): number`
   - Wraps delta `(toRad - fromRad)` into `(-pi, pi]` and interpolates along the shortest arc (`alpha` clamped `[0, 1]`; non-finite inputs fall back safely to `0`).
2. `MobMotionBuffer.push(history: History?, revision: number, sampleTime: number, x: number, y: number, z: number, yawRad: number, hpRatio: number, state: MobVisualState): (History, boolean)`
   - Rejects non-finite `revision` or `sampleTime` (returns existing `history` copy or empty `{ revision = 0, samples = {} }`, `false`).
   - If `history ~= nil and revision < history.revision`, ignores stale packet and returns `(copyHistory(history), false)`.
   - Resets history (`reset = true`) when `history == nil`, `revision > history.revision`, or when the previous latest sample was `"Dead"` and the incoming `state ~= "Dead"` (clean respawn snap without sliding across the dungeon!).
   - Otherwise, if `latest ~= nil and sampleTime <= latest.time`, ignores out-of-order/duplicate packet and returns `(copyHistory(history), false)`.
   - Appends sanitized sample (non-finite `x/y/z/yawRad` -> `0`, `hpRatio` clamped `[0, 1]`), trims oldest entries so `#samples <= MAX_HISTORY_SAMPLES`, and returns `(nextHistory, reset)`.
3. `MobMotionBuffer.sample(history: History?, renderTime: number, maxExtrapolationSec: number?): SampledPose?`
   - Returns `nil` if `history == nil`, `#history.samples == 0`, or `renderTime` is non-finite.
   - If `renderTime <= samples[1].time`, returns `samples[1]` pose.
   - If `renderTime` lies between `samples[i - 1]` and `samples[i]`:
     - If `right.state == "Dead"`, returns `right` immediately without blending a living pose into a dead one.
     - Otherwise linearly interpolates `x, y, z, hpRatio`, uses `MobMotionBuffer.lerpAngle(left.yawRad, right.yawRad, alpha)`, and uses `right.state`.
   - Beyond `latest.time`:
     - If `latest.state == "Dead"` or `#samples < 2`, returns `latest` pose without extrapolating.
     - Computes `dt = latest.time - previous.time`. If `dt <= 0` or `dt > MAX_VELOCITY_SAMPLE_GAP_SEC` or `previous.state == "Dead"`, returns `latest` pose without extrapolating.
     - Otherwise extrapolates `x, y, z` linearly by `duration = math.clamp(renderTime - latest.time, 0, maxExtrap)` (`maxExtrap` defaults to `DEFAULT_MAX_EXTRAPOLATION_SEC`, clamped `>= 0`), keeping `latest.yawRad`, `latest.hpRatio`, `latest.state`.

### 5.2 `CombatTableLoader.luau` Additive Helper (`cleaveSpecFor`)
```luau
export type CleaveSpec = {
	range: number,
	halfAngleDeg: number,
	maxTargets: number,
}
```
- `CombatTableLoader.cleaveSpecFor(weaponType: CombatActionFSM.WeaponType, moveSlot: CombatActionFSM.MoveSlot): CleaveSpec`
  - Returns deterministic weapon-tuned hack-and-slash cleave geometry (`maxTargets = 8`):
    - `"Greatsword"`: `range = 14`, `halfAngleDeg = if moveSlot == "Special" or moveSlot == "Skill2" then 180 else 75`
    - `"Hammer"`: `range = 13`, `halfAngleDeg = if moveSlot == "Special" or moveSlot == "Charge2" or moveSlot == "Skill2" then 180 else 70`
    - `"DualBlades"`: `range = 11`, `halfAngleDeg = if moveSlot == "Special" or moveSlot == "Skill1" then 180 else 60`
    - `"Staff"`: `range = 32`, `halfAngleDeg = if moveSlot == "Special" or moveSlot == "Skill2" then 180 else 55`
    - Any unknown weapon falls back safely to `{ range = MELEE_REACH, halfAngleDeg = 70, maxTargets = 8 }`.

### 5.3 `RemoteNames.luau` Extension
- Add:
  - `MobMotionSync = "MobMotionSync"` (`UnreliableRemoteEvent`, Server -> Client, payload: `buffer` from `MobMotionCodec.encode`)
  - `FieldLootNotify = "FieldLootNotify"` (`RemoteEvent`, Server -> Client)

### 5.4 `IdleLoopAdapter.luau` Export (`grantDroppedEgg`)
- `IdleLoopAdapter.grantDroppedEgg(userId: number, eggId: number): boolean`
  - Looks up active non-closed session and `idleConfig`.
  - Calls `IdleSessionDomain.placeEgg(session.profile, config, eggId, newUid("egg"), os.time())`.
  - If placed (`ok == true`), commits updated profile, calls `pushState(session)`, and returns `true`.
  - If session/config missing, invalid `eggId`, or Pen egg slots are full, leaves profile untouched and returns `false`.

### 5.5 `DungeonRuntimeAdapter.luau` Field Swarm Wiring
- Create/ensure `UnreliableRemoteEvent` `Remotes.MobMotionSync` and `RemoteEvent` `Remotes.FieldLootNotify` alongside existing dungeon remotes.
- Maintain `swarms: { [number]: FieldMobDomain.FloorMobSwarmState } = {}` lazily created via `FieldMobDomain.createFloorSwarm(floorCfg, data)` whenever a floor is entered or stepped.
- **Party HP Scaling Sync (Single Source of Truth)**:
  - Derive the current field HP multiplier directly from `runtime.session.fieldMobScaling`:
    - `local effectiveCount = runtime.session.fieldMobScaling.effectivePlayerCount`
    - `local mult = floorCfg.hpMults[effectiveCount] or 1`
  - Whenever `swarm.hpMultiplier ~= mult`, update `swarms[floorNumber] = FieldMobDomain.syncPartyHpMultiplier(swarm, mult)`. (This automatically inherits both immediate scale-up and the 10-second delayed scale-down already tracked by `DungeonSessionRules`!)
- **10Hz Heartbeat Step (`stepFloor(floorNumber, dt)`)**:
  - Collect `{ FieldMobDomain.FieldPlayerInput }` for all players in `world.playerFloor` on `floorNumber` (reading `HumanoidRootPart.Position` X/Z and `isAlive(player)`).
  - Step `local nextSwarm, mobAttacks = FieldMobDomain.stepSwarm(swarm, floorCfg, data, fieldPlayers, now, dt, rngFn)` and store `swarms[floorNumber] = nextSwarm`.
  - For each `attack` in `mobAttacks`: if `not isInvulnerable(attack.targetUserId, now)` and player's `Humanoid.Health > 0`, apply `humanoid:TakeDamage(attack.damage)`.
  - Broadcast `MobMotionCodec.encode(floorNumber, Workspace:GetServerTimeNow(), FieldMobDomain.toMotionEntries(nextSwarm))` via `mobMotionEvent:FireClient(player, packet)` ONLY to players currently on `floorNumber`.
- **Exports for `CombatRuntimeAdapter`**:
  ```luau
  export type PlayerMobCleave = {
  	attackerX: number,
  	attackerZ: number,
  	dirX: number,
  	dirZ: number,
  	range: number,
  	halfAngleDeg: number,
  	maxTargets: number,
  	damage: number,
  	isCritical: boolean,
  	moveSlot: string,
  }
  ```
  - `DungeonRuntimeAdapter.getPlayerFloor(userId: number): number?`
  - `DungeonRuntimeAdapter.applyPlayerMobCleave(player: Player, cmd: PlayerMobCleave): boolean`
    - Resolves `floorNumber = world.playerFloor[player.UserId]`, `floorCfg`, and `swarm` (ensuring swarm exists).
    - Calls `FieldMobDomain.applyPlayerCleave(swarm, floorCfg, data, { userId = player.UserId, attackerX = cmd.attackerX, attackerZ = cmd.attackerZ, dirX = cmd.dirX, dirZ = cmd.dirZ, range = cmd.range, halfAngleDeg = cmd.halfAngleDeg, damage = cmd.damage, maxTargets = cmd.maxTargets }, os.clock(), rngFn)`.
    - Stores `swarms[floorNumber] = outcome.nextSwarm`.
    - If `#outcome.hits == 0`, returns `false`.
    - For each `hit` in `outcome.hits`, fires `CombatHitBroadcast:FireAllClients(...)` at `(hit.x, hit.y + 2.2, hit.z)` with `damage = hit.appliedDamage`, `isCritical = cmd.isCritical`, `moveSlot = cmd.moveSlot`.
    - If `outcome.killedCount > 0`:
      - Calls `IdleLoopAdapter.grantHunterExp(player.UserId, outcome.totalHunterExp)` when `outcome.totalHunterExp > 0`.
      - For each `eggId` in `outcome.droppedEggIds`, calls `IdleLoopAdapter.grantDroppedEgg(player.UserId, eggId)` and partitions into `placedEggIds: { number }` vs `penFullEggIds: { number }`.
      - Picks anchor position `(firstKilledHit.x, firstKilledHit.y, firstKilledHit.z)` and fires `FieldLootNotify:FireClient(player, { x = ..., y = ..., z = ..., hunterExp = outcome.totalHunterExp, placedEggIds = placedEggIds, penFullEggIds = penFullEggIds, items = outcome.droppedItems })`.
    - Immediately pushes a fresh `MobMotionSync` packet to players on `floorNumber` so hit HP ratios and kills reflect immediately.
    - Returns `true`.

### 5.6 `CombatRuntimeAdapter.luau` & `CombatController.client.luau` (`HitMobs`)
- **`CombatRuntimeAdapter.luau`**:
  - Add `HitMobs = 0.1` to `RequestGate` actions and dispatch `elseif action == "HitMobs" then onHitMobs(player, body)`.
  - `onHitMobs(player, payload)`:
    - Rejects if player is not on a dungeon floor (`DungeonRuntimeAdapter.getPlayerFloor(player.UserId) == nil`), invalid `moveSlot`, or missing `HumanoidRootPart`.
    - Resolves facing `(dirX, dirZ)` from payload if both finite and `dirX^2 + dirZ^2 > 1e-6`, otherwise falls back to `root.CFrame.LookVector` XZ.
    - Runs `CombatSessionDomain.validateAndResolveHit(state, data, { weaponType = state.weaponType, moveSlot = slot, attackerPos = { x = root.Position.X, z = root.Position.Z }, targetPos = { x = root.Position.X, z = root.Position.Z }, masteryPoints = ..., targetDefense = 0, targetHasIFrame = false, now = now, critRoll = rng:NextNumber() })`.
    - If `not result.accepted or result.evaded`, returns.
    - Updates `states[userId] = result.nextState`, `attackUntil[userId] = now + recovery`, refreshes weapon grip visual, reads `spec = CombatTableLoader.cleaveSpecFor(state.weaponType, slot)`, and calls `DungeonRuntimeAdapter.applyPlayerMobCleave(player, ...)`.
- **`CombatController.client.luau`**:
  - Add helper `collectLiveFieldMobs(rootPos: Vector3?)` scanning `Workspace:FindFirstChild("WildHunterFieldMobs")` for models with `model:GetAttribute("Alive") == true`, `PrimaryPart` (or `HumanoidRootPart`), and `math.abs(mobRoot.Position.Y - rootPos.Y) <= 80`.
  - Include those mobs in `aimContext(root)` so Soft Aim Assist naturally turns toward nearby field mobs.
  - In `onHitWindow(slot)`:
    - Keep `Boss_AshWyvern` check first (when in boss reach -> `HitBoss`).
    - Next, check if any live field mob in `Workspace.WildHunterFieldMobs` is within `CombatTableLoader.cleaveSpecFor(weaponType, slot).range + 4`; if so, fire `action:FireServer("HitMobs", { moveSlot = slot, dirX = facing.x, dirZ = facing.z })` and return.
    - Otherwise fall through to `HitDummy`.

### 5.7 `src/StarterPlayer/StarterPlayerScripts/Client/FieldMobController.client.luau`
- Creates client-only folder `Workspace.WildHunterFieldMobs` (replaces any stale folder on start; destroys on `script.Destroying`).
- Loads monster/item/egg metadata from `TableData` (`DungeonTableLoader.build(...)`, `ItemDataSheet`, `EggDataSheet`).
- Listens to:
  1. `Remotes.MobMotionSync` (`UnreliableRemoteEvent`): decodes with `MobMotionCodec.decode(packet)`. If `floor ~= activeFloor`, clears previous mob models & histories and increments `revision`. Pushes every decoded `MobMotionEntry` into `histories[entry.mobId]` via `MobMotionBuffer.push(...)`.
  2. `Remotes.DungeonStateSync` (`RemoteEvent`): when `payload.activeFloor == nil` (returned to Lobby) or `payload.activeFloor ~= activeFloor`, clears active mob models & histories immediately.
  3. `Remotes.FieldLootNotify` (`RemoteEvent`): spawns pooled stud-scaled 3D floating loot `BillboardGui` popups (`UDim2.fromScale(6.2, 1.35)`, `MaxDistance = 90`, `AutoLocalize = false`) stacked vertically above `(payload.x, payload.y + 3, payload.z)` for EXP (`Loot_ExpGain`), each item (`Loot_ItemGain`), placed egg (`Loot_EggToPen`), and pen-full egg (`Loot_EggPenFull`).
- `RunService.RenderStepped` loop:
  - Evaluates `renderTime = Workspace:GetServerTimeNow() - MobMotionBuffer.DEFAULT_INTERP_DELAY_SEC`.
  - For each tracked `mobId`, samples `MobMotionBuffer.sample(history, renderTime, MobMotionBuffer.DEFAULT_MAX_EXTRAPOLATION_SEC)`:
    - If `pose.state == "Dead"` or `pose.hpRatio <= 0`: marks model `Alive = false` and parks/hides it cleanly (or detaches from `WildHunterFieldMobs`).
    - Otherwise ensures visual model (prefab from `ReplicatedStorage.Prefabs[prefabName]` if available, else distinct whitebox silhouettes for `Mob_MossSlime` / `Mob_FangBoar` / `Mob_CaveStalker`), sets attributes `MobId`, `MonsterId`, `Alive = true`, `Floor = activeFloor`, pivots smoothly to `CFrame.new(pose.x, pose.y, pose.z) * CFrame.Angles(0, pose.yawRad, 0)` (plus subtle Attack scale/lunge nudge and brief hit-flash when `pose.hpRatio` drops), and updates the stud-scaled overhead `BillboardGui` (`UDim2.fromScale(4.8, 1.3)`, `MaxDistance = 75`) localized monster name + HP bar fill.
  - Updates floating loot popups (rise + fade over `1.1s`) and refreshes localized monster names on `Localization.onChanged`.

### 5.8 Localization Keys to Add (`src/localization/WildHunter.csv`)
Append these exact EN + KO rows and run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly`:
```csv
Loot.ExpGain,+{amount} EXP,,,+{amount} EXP
Loot.ItemGain,+{count} {name},,,+{count} {name}
Loot.EggToPen,{name} -> Pen!,,,{name} 울타리 배치!
Loot.EggPenFull,{name} (Pen Full),,,{name} (울타리 가득 참)
```

## 6. Edge Cases to Cover in Tests
1. `tests/unit/MobMotionBuffer.spec.luau`:
   - `push` caps history at `MAX_HISTORY_SAMPLES` (8), ignores out-of-order (`sampleTime <= latest.time`) and older-revision packets, resets cleanly on `revision` bump, and resets cleanly on `Dead -> Alive` respawn so a respawned mob snaps to home instead of lerping across the map.
   - `sample` interpolates `x/y/z/hpRatio` linearly between adjacent snapshots, wraps `yawRad` along the shortest arc across `±pi` (`-170 deg -> +170 deg` passes through `180 deg`, NOT `0 deg`), and clamps to `samples[1]` before the earliest timestamp.
   - `sample` extrapolates position up to `maxExtrapolationSec` when `latest.time - previous.time <= MAX_VELOCITY_SAMPLE_GAP_SEC`, stops extrapolating past the cap, refuses to extrapolate across a long packet gap (`> 0.35s`), and never extrapolates `"Dead"` mobs.
   - Handles `nil` history, `NaN`/`Inf` inputs, and verifies caller `History` immutability.
2. `tests/unit/CombatTableLoader.spec.luau`:
   - Verifies `cleaveSpecFor` for all 4 weapons (`Greatsword`, `Hammer`, `DualBlades`, `Staff`), confirming `range` matches weapon reach, 360° finishers (`halfAngleDeg == 180`), positive `maxTargets`, and safe fallback for unknown weapon names.

## 7. Acceptance Criteria (Automated Tests Only)
- [ ] `MobMotionBuffer.luau` and `CombatTableLoader.luau` are 100% pure Luau with `--!strict` (zero Roblox globals).
- [ ] `DungeonRuntimeAdapter.luau` creates ZERO server Workspace parts for field mobs and replicates swarms strictly via `UnreliableRemoteEvent` (`MobMotionSync`) + `MobMotionCodec`.
- [ ] All `BillboardGui`s in `FieldMobController.client.luau` use stud-based `UDim2.fromScale(...)` and `AutoLocalize = false`, with all player-facing text resolved through `LocalizationKeys`.
- [ ] `tests/unit/MobMotionBuffer.spec.luau` and updated `tests/unit/CombatTableLoader.spec.luau` cover every happy path and edge case above.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + `content-check` + `lune`).
