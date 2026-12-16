# TASK-081: R15 Training Dummy 3-Hit Spin Animations & Clockwise Weapon LMB Auto-Train

- **Owner**: Cursor (Solo — Antigravity Review Pending)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: Idle

## 1. Goal (1-2 sentences)
Upgrade the Training Dummy to an R15 wooden rig with 3 sequential hit-spin body reaction animations (triggered on both auto-train and manual LMB hits), make auto-training orbit clockwise around the dummy while executing the equipped weapon's LMB combo with hit SFX, decouple silent per-second Mastery popups from weapon strikes, recolor the floor ring while active, and remove the `'Training Dummy'` overhead label.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Table/ConstDataSheet.xlsx` (then run `scripts/sync-content.ps1`)
- `src/ReplicatedStorage/Shared/Rules/DummyAutoTrainRules.luau`
- `src/ReplicatedStorage/Shared/Rules/DummyReactionRules.luau` (new pure Luau module for 3-stage sequential spin curves)
- `src/ServerScriptService/Server/Adapters/LobbyWhiteboxAdapter.luau`
- `src/ServerScriptService/Server/Domain/IdleSessionDomain.luau`
- `src/ServerScriptService/Server/Adapters/IdleLoopAdapter.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/LobbySignboardController.client.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau`
- `tests/unit/DummyAutoAndIdleCarryDomain.spec.luau`
- `tests/unit/DummyReactionRules.spec.luau` (new unit test)

### Out of Scope (Do NOT touch)
- Plot size (`50x100`), dummy plot position, signboards, spawn location, or offline gold modal (handled in `TASK-080`).
- Cage slot count/locking, cage timers, or companion roaming diff (handled in `TASK-082`).
- Boss/field mob combat hitboxes or `WeaponMoveDataSheet.xlsx` combat stats.

## 3. Reference (Optional — KDS Reuse)
- Follow the pure-Luau pose math pattern in `src/ReplicatedStorage/Shared/Rules/BossPoseRules.luau` and R15 joint hierarchy in `src/StarterPlayer/StarterPlayerScripts/Client/Systems/MobR15AnimFallback.luau`.

## 4. Specification & Data Contracts

### 4.1 `ConstDataSheet.xlsx` Additions
Add these rows and run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1`:
| Key | Value | Type | Desc |
|---|---|---|---|
| `DummyAutoOrbitSpeedDegPerSec` | `45` | `number` | Clockwise angular orbit speed in degrees/sec around Training Dummy during auto-train |
| `DummyAutoOrbitRadiusStuds` | `4.5` | `number` | Common orbit radius in studs around Training Dummy for all weapons during auto-train |
| `DummyAutoMasteryTickSec` | `1` | `number` | Fixed interval in seconds for silent Mastery accrual & UI popup during auto-train |

### 4.2 R15 Wooden Training Dummy (`LobbyWhiteboxAdapter.luau`)
1. **Remove `'Training Dummy'` text**: Delete `addLocalizedBillboard(head, "DummyName", ...)` completely.
2. **Build R15 rig** inside `TrainingDummy` Model (no `Humanoid`; use `AnimationController` + `Animator` so physics/pathfinding overhead stays zero):
   - Anchored `HumanoidRootPart` (invisible, `CanCollide = false`, centered at `(x, 3, z)`) + anchored wooden base `Post` (pedestal underneath).
   - Unanchored, `CanCollide = false`, `Massless = true` R15 wooden parts connected via standard R15 `Motor6D` joints:
     - `LowerTorso` (`Root` to `HumanoidRootPart`)
     - `UpperTorso` (`Waist` to `LowerTorso`)
     - `Head` (`Neck` to `UpperTorso`, Ball/Block wooden head)
     - `LeftUpperArm` (`LeftShoulder`), `LeftLowerArm` (`LeftElbow`), `LeftHand` (`LeftWrist`)
     - `RightUpperArm` (`RightShoulder`), `RightLowerArm` (`RightElbow`), `RightHand` (`RightWrist`)
     - `LeftUpperLeg` (`LeftHip`), `LeftLowerLeg` (`LeftKnee`), `LeftFoot` (`LeftAnkle`)
     - `RightUpperLeg` (`RightHip`), `RightLowerLeg` (`RightKnee`), `RightFoot` (`RightAnkle`)
   - Update `DUMMY_WHITEBOX_PARTS` / `setDummyWhiteboxVisible` so if an authored `TrainingDummy_Lv1..5` prefab is ever mounted, all whitebox R15 parts hide cleanly; otherwise the R15 wooden rig is visible.

### 4.3 Pure 3-Stage Hit-Spin Animation Rules (`DummyReactionRules.luau`)
```luau
export type ReactionStage = 1 | 2 | 3

export type ReactionState = {
	nextStage: ReactionStage,     -- cycles 1 -> 2 -> 3 -> 1
	activeStage: ReactionStage?,
	elapsedSec: number,
	durationSec: number,
}

export type JointEulerDeg = { pitch: number, yaw: number, roll: number }
export type DummyPoseSample = {
	lowerTorso: JointEulerDeg,
	upperTorso: JointEulerDeg,
	head: JointEulerDeg,
	leftUpperArm: JointEulerDeg,
	rightUpperArm: JointEulerDeg,
}
```
1. **Sequential 3 reactions** (works identically in Studio & Live via client `Motor6D.Transform`, and optionally checks uploaded `Dummy_HitSpin_01..03` clips via `AnimationDriver` first):
   - **Stage 1 (`durationSec = 0.55`)**: Left-to-right horizontal body spin (fast clockwise yaw spin up to `+360°` on `LowerTorso`/`UpperTorso` with arms flaring outward, damped spring settle back to `0°`).
   - **Stage 2 (`durationSec = 0.55`)**: Right-to-left counter-spin (fast counter-clockwise yaw spin up to `-360°` with opposite arm flare and head lag, damped settle back to `0°`).
   - **Stage 3 (`durationSec = 0.65`)**: Heavy overhead stagger-spin (torso pitches backward `-35°` while spinning `+360°` on `UpperTorso`, arms thrown up, crisp rebound back to `0°`).
2. `DummyReactionRules.triggerHit(state): ReactionState` advances `activeStage = state.nextStage`, resets `elapsedSec = 0`, and sets `nextStage = (state.nextStage % 3) + 1`.
3. `DummyReactionRules.step(state, dt): (ReactionState, DummyPoseSample)` returns zeroed pose when inactive/finished and finite clamped angles for any `dt` (guarding NaN/Inf/negative `dt`).
4. **Trigger sources**: Fire on **both** auto-train weapon strike hits AND manual LMB hits on the player's own `TrainingDummy` (local immediate visual response in `LobbySignboardController` / `CombatController` via a shared player attribute e.g. `DummyHitReactSerial`).

### 4.4 Pure Auto-Train Orbit & Decoupled Mastery Rules (`DummyAutoTrainRules.luau`)
Extend `DummyAutoConfig` & `DummyAutoState` while keeping existing callers/tests backward compatible:
```luau
export type DummyAutoConfig = {
	autoRadiusStuds: number,
	exitOffsetRightStuds: number,
	attackIntervalSec: number,       -- legacy / fallback mastery tick interval
	reentryCooldownSec: number,
	orbitSpeedDegPerSec: number?,    -- default 45 (clockwise when viewed from +Y)
	orbitRadiusStuds: number?,       -- default 4.5 (clamped <= autoRadiusStuds - 0.5)
	masteryTickSec: number?,         -- default 1.0
}
```
1. **Clockwise Orbit Math (`DummyAutoTrainRules.stepOrbitAngle(angleRad, dt, orbitSpeedDegPerSec)` & `computeOrbitPosition(dummyPos, angleRad, radius)`):**
   - Viewed from above (`+Y` looking down at XZ plane in Roblox right-handed coordinates, where `+X` is right and `+Z` is down): increasing `angleRad` (`+radPerSec * dt`) moves `(cos θ, sin θ)` clockwise! Verify with unit test: `θ = 0 -> (+r, 0)`, `θ = π/2 -> (0, +r)`, `θ = π -> (-r, 0)`, `θ = 3π/2 -> (0, -r)` (East -> South -> West -> North = clockwise!).
   - On zone entry, initialize `orbitAngleRad = math.atan2(playerPos.z - dummyPos.z, playerPos.x - dummyPos.x)` so there is no snap jump on entry.
   - Clamp orbit radius to `math.min(orbitRadius, math.max(1.5, autoRadiusStuds - 0.5))` so the player stays strictly inside the auto-train zone.
2. **WASD ignored while auto-training (Exit ONLY via Space / Jump)**:
   - Update `DummyAutoTrainRules.step` (or add a boolean option / flag `lockPositionWhileTraining`): once `isTraining == true`, movement stays locked on the clockwise orbit until `exitByJump` (Space / Touch Jump) is invoked, carrying cage starts, character dies, or player leaves lobby.
   - On the client (`LobbySignboardController`), while `isTraining == true`, bind/sink WASD movement keys (`ContextActionService` high priority) or set `Humanoid.WalkSpeed = 0` (restoring previous WalkSpeed cleanly on exit/cleanup!) and drive `charRoot.CFrame = CFrame.lookAt(orbitPos, Vector3.new(dummyPos.x, orbitPos.Y, dummyPos.z))` each `Heartbeat`.
3. **Weapon-Driven LMB Combo & SFX vs Silent Per-Second Mastery**:
   - **Visual LMB Attack Cycle** (`CombatController.client.luau`):
     - While `DummyAutoTraining == true`, cycle the currently equipped weapon's `Normal1 -> Normal2 -> Normal3 -> Normal1` clips from `WeaponMoveDataSheet` (respecting `attackSpeedMult()` and each move's `comboWindowSec` / `recoveryEndSec`).
     - **CRITICAL**: Suppress `AttackMoveDist` forward lunge while `DummyAutoTraining == true` so the character never lunges off the clockwise orbit.
     - At each move's hit timing (`HitStart` KeyframeMarker or `move.hitStartSec` fallback):
       - Play weapon hit SFX (`SoundManager.playCue(if move.impactType == "Heavy" then "HitHeavy" else "HitLight", dummyPos)`) + optional swing SFX (`SwingLight` / `SwingHeavy`) + hit spark VFX at the dummy.
       - Increment `DummyHitReactSerial` so the R15 dummy plays the next reaction in the `1 -> 2 -> 3` rotation sequence.
     - If the player switches weapons (`1`–`4`) while auto-training, reset combo index to `Normal1` and immediately continue attacking with the new weapon.
   - **Per-Second Silent Mastery Tick** (`LobbySignboardController.client.luau` + `IdleLoopAdapter.luau`):
     - Every `DummyAutoMasteryTickSec` (`1.0s`), send `HitDummy` (`{ weaponType = weaponType, autoTrain = true }`) to the server and spawn the floating `+X` Mastery UI popup **with ZERO SFX** (remove `SoundManager.playCue("HitLight")` from the mastery tick!).
     - Ensure server `IdleLoopAdapter` & `IdleSessionDomain.buildSnapshot` compute `dummyMasteryPerSec` consistently with `DummyAutoMasteryTickSec = 1.0` so all 4 weapons earn identical Mastery/sec regardless of LMB animation speed.
4. **Active Floor Ring Color (`DummyAutoRing`)**:
   - Idle color: existing Cyan `Color3.fromRGB(6, 182, 212)`.
   - Auto-training active color: Gold/Amber `Color3.fromRGB(251, 191, 36)` (and slightly brighter `Transparency = 0.55`).
   - Restore to Cyan immediately upon Space/Jump exit, death, or cleanup.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/DummyReactionRules.spec.luau` verifies `1 -> 2 -> 3 -> 1` cycling, peak spin angles in each stage, return to `0°` after `durationSec`, and NaN/negative `dt` guards.
- [x] `tests/unit/DummyAutoAndIdleCarryDomain.spec.luau` verifies clockwise orbit direction (East -> South -> West -> North), orbit radius clamping inside `autoRadiusStuds`, Space-only exit while orbiting, decoupled 1-second mastery tick rate across all 4 weapons, and all existing tests pass.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1` succeeds cleanly.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + `lune`).
- [x] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-081.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope (do not alter plot geometry from TASK-080 or cage slot/roaming diff from TASK-082).
After editing ConstDataSheet.xlsx, run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1`.
Then run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, and report changed files and test summary concisely.
```

## 7. Completion Note
- `verify.ps1`: `PASS 578/578 (74 files)`. Content sync OK. Localization stays `382 keys`.
- R15 wooden dummy (no Humanoid; `AnimationController`), overhead name removed, clockwise orbit at 4.5 studs / 45 deg/s, WASD locked, Space/Jump exit, silent 1s mastery tick, gold ring while training, `DummyHitReactSerial` 3-stage spin.
- `IdleSessionDomain.spec.luau` expectation now uses `resolveMasteryTickSec` so the snapshot rate follows `DummyAutoMasteryTickSec` instead of the legacy 0.85s swing interval.
- Studio: delete a previously saved `ServerStorage.Prefabs.PlayerPlotTemplate` before play so the R15 rig is rebuilt. Uploaded `Dummy_HitSpin_01..03` clips are optional; otherwise the client drives `Motor6D.Transform`.
