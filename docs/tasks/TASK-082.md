# TASK-082: 8-Slot Locked Capture Cages, Overhead Tame Timer & Non-Resetting Companion Roaming

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: Idle

## 1. Goal (1-2 sentences)
Expand the Pen cage queue to 8 slots (`PenEggMaxQueue = 8`) with permanent per-cage `slotIndex` (`1..8`) locking until taming completes, display a live overhead countdown timer above every incubating cage, and refactor `IdleDynamic` visual updates to diff-reconcile by `uid` so existing companions never reset/re-align on cage hatch, Pen upgrade, or Dummy upgrade — while newly hatched companions spawn directly at their opened cage's position.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Table/ConstDataSheet.xlsx` (set `PenEggMaxQueue = 8`, then run `scripts/sync-content.ps1`)
- `src/ReplicatedStorage/Shared/Rules/PenIdleRules.luau`
- `src/ReplicatedStorage/Shared/Rules/PenWorldRules.luau`
- `src/ServerScriptService/Server/Core/DataConfig.luau`
- `src/ServerScriptService/Server/Domain/IdleSessionDomain.luau`
- `src/ServerScriptService/Server/Adapters/IdleLoopAdapter.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/PenWorldController.client.luau`
- `tests/unit/PenIdleRules.spec.luau`
- `tests/unit/PenWorldRules.spec.luau`
- `tests/unit/DataConfig.spec.luau`
- `tests/unit/IdleSessionDomain.spec.luau`
- `tests/unit/DummyAutoAndIdleCarryDomain.spec.luau` (update any hardcoded 4-slot expectation if present)

### Out of Scope (Do NOT touch)
- Plot geometry (`50x100`), `EggSlot_1..8` pad construction, signboards, spawn, or offline gold modal (handled in `TASK-080`).
- R15 Training Dummy or clockwise auto-train combat (handled in `TASK-081`).
- DataStore store name, scope, key prefix, or breaking schema version bump (keep Schema v5 backward compatible).

## 3. Reference (Optional — KDS Reuse)
- Follow existing `Workspace:GetServerTimeNow()` / attribute-driven client update patterns in `PenWorldController.client.luau`.

## 4. Specification & Data Contracts

### 4.1 `ConstDataSheet.xlsx` Change
- Update `PenEggMaxQueue` from `4` to `8`. Run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1`.

### 4.2 Permanent Cage Slot Locking (`PenIdleRules.luau`, `DataConfig.luau`, `IdleSessionDomain.luau`)
```luau
-- PenIdleRules.luau & DataConfig.luau:
export type IncubatingEgg = {
	uid: string,
	eggId: number,
	placedAt: number,
	hatchReadyAt: number,
	slotIndex: number?, -- 1..maxEggQueue; assigned once on placement and never changed until hatched
}
```
1. **Backward-compatible `DataConfig.luau`**:
   - Keep `schemaVersion = 5`.
   - In `isEggEntry(value)`: allow `value.slotIndex == nil or (isPositiveInt(value.slotIndex) and value.slotIndex <= 8)`.
   - In `copyEggList` (and `IdleSessionDomain.copyEggs` / `PenIdleRules.cloneEggs`): preserve `slotIndex` when present.
2. **Lowest-Free-Slot Allocation (`PenIdleRules.assignFreeSlotIndex(eggs, maxEggQueue): number?`)**:
   - Collect occupied `slotIndex` values from `eggs` (for legacy eggs where `slotIndex == nil`, treat their array position or first free slot as occupied so no two cages ever share a slot).
   - Return the lowest integer `s` in `1..maxEggQueue` not occupied, or `nil` if full.
   - `PenIdleRules.placeEgg` assigns `slotIndex = freeSlot`. If `freeSlot == nil` or `#state.eggs >= config.maxEggQueue`, return `false, "EggQueueFull"`.
3. **Slot Immutability Until Completion**:
   - Once placed, an incubating cage's `slotIndex` MUST NOT change when other cages are placed or hatched, and no action may swap, move, or cancel an incubating cage before `now >= egg.hatchReadyAt`.
   - When `hatchEgg` removes an egg (e.g. `slotIndex = 1`), remaining eggs (`slotIndex = 2, 3, ...`) retain their exact `slotIndex` values; the next placed cage fills `slotIndex = 1`.
   - On `IdleSessionDomain.onJoin`, normalize any legacy `penEggs` entries with `slotIndex == nil` by assigning free slots `1..maxEggQueue` deterministically in array order so existing players seamlessly lock into fixed slots.
4. **Return hatched slot index**:
   - `PenIdleRules.hatchEgg` (and `IdleSessionDomain.hatchEgg`) can expose the hatched egg's `slotIndex` (either via 4th return or on the adapter before committing) so `IdleLoopAdapter` knows **which `EggSlot_<slotIndex>` pad** the newly hatched monster came from!

### 4.3 Live Overhead Taming Countdown Timer (`PenWorldRules.luau` + `IdleLoopAdapter.luau` + `PenWorldController.client.luau`)
```luau
-- PenWorldRules.luau pure formatter:
function PenWorldRules.formatRemainingTime(remainingSec: number): string
```
1. **Formatting rules (`PenWorldRules.formatRemainingTime`)**:
   - Clamp NaN / negative / `<= 0` to `""` (caller displays localized `Common.Ready`).
   - Round up (`math.ceil(remainingSec)`) so `0.2s` displays `0:01` / `1s` instead of `0s` while still locked:
     - `>= 3600s`: `string.format("%d:%02d:%02d", h, m, s)`
     - `>= 60s`: `string.format("%d:%02d", m, s)`
     - `< 60s`: `string.format("%ds", s)` (e.g. `45s`, `9s`).
2. **Server Attributes on Cage (`IdleLoopAdapter.luau`)**:
   - On each cage core `BasePart` (inside `IdleDynamic`), set:
     - `CageUid = egg.uid`
     - `EggId = egg.eggId`
     - `CageSlotIndex = slotIndex`
     - `EggNameKey = eggNames[egg.eggId] or ""`
     - `HatchReadyAt = egg.hatchReadyAt` (unix timestamp in seconds)
     - `IsCageReady = ready` (boolean)
   - Keep `Nameplate` (`BillboardGui`) with `Label` (`TextLabel`) directly above the cage (`UI_Overhead` or `StudsOffset = Vector3.new(0, 2.3, 0)`, `MaxDistance = 80`).
3. **Client Live Countdown (`PenWorldController.client.luau`)**:
   - Track cage `CaptureCage` models inside `IdleDynamic` (for both own plot and nearby visible plots within `CULL_DISTANCE`).
   - On a `0.5s` accumulator in `Heartbeat`, read `HatchReadyAt` and compute `remaining = hatchReadyAt - Workspace:GetServerTimeNow()`.
   - Update `Nameplate.Label.Text` to:
     - If `remaining > 0`: `<LocalizedCageName>\n<formatRemainingTime(remaining)>`
     - If `remaining <= 0`: `<LocalizedCageName>\n<Localized(Common.Ready)>`
   - Zero per-second server property replication needed!

### 4.4 Diff-Reconciled `IdleDynamic` & Spawn-at-Cage Roaming (`IdleLoopAdapter.luau` + `PenWorldController.client.luau`)
**Root Cause Being Fixed**: Currently `IdleLoopAdapter.refreshVisuals` calls `folder:ClearAllChildren()` whenever `penLevel`, `dummyLevel`, `activeWeaponType`, `penEggs`, or `penMonsters` changes — destroying and recreating every `Companion` Part in grid rows.

1. **Remove `folder:ClearAllChildren()` from `IdleLoopAdapter.refreshVisuals`**:
   - Maintain an `IdleDynamic` folder that persists across updates (only cleared on plot release / disconnect).
   - Remove `session.activeWeaponType` from triggering companion/cage rebuilds!
   - **Reconcile Facilities**:
     - Call `LobbyWhiteboxAdapter.setPlotPenTier` ONLY when `penLevel` changed.
     - Call `LobbyWhiteboxAdapter.setPlotDummyTier` ONLY when `dummyLevel` changed.
     - Neither call may touch `IdleDynamic` children.
   - **Reconcile Capture Cages (keyed by `egg.uid`)**:
     - Destroy cage models whose `CageUid` is no longer in `session.profile.penEggs` (and disconnect their `HatchPrompt` connections).
     - For existing cages whose `CageUid` is still present:
       - Do NOT destroy or recreate the cage model!
       - Only update `IsCageReady` / upgrade glow / attach `HatchPrompt` when transitioning from `not ready -> ready`.
     - For new `egg.uid` entries:
       - Build cage at `EggSlot_<egg.slotIndex>` (falling back to slot index if pad missing) and store `CageUid`, `HatchReadyAt`, `CageSlotIndex`, `EggNameKey`, `IsCageReady`.
   - **Reconcile Deployed Companions (keyed by `monster.uid`)**:
     - Destroy `Companion` Parts whose `CompanionUid` is no longer in `session.profile.penMonsters`.
     - For existing `Companion` Parts whose `CompanionUid` is still in `session.profile.penMonsters`:
       - **Do NOT destroy, recreate, or reset `CFrame`!**
       - Only update `GoldPerSec` attribute if `penLevel` changed (so floating gold tick amounts update live while the companion keeps roaming uninterrupted).
     - For **newly deployed** `monster.uid` entries:
       - If this monster just hatched from a cage in slot `hatchedSlotIndex`, spawn its `Companion` Part at that `EggSlot_<hatchedSlotIndex>` pad's CFrame (`+ Vector3.new(0, COMPANION_BASE_HEIGHT, 0)`), clamped inside pen bounds!
       - Otherwise (e.g., initial join load or manual Deploy from Roster), spawn at a deterministic/spread starting position inside the pen bounds (never resetting any already-roaming companions).
2. **Client Safety (`PenWorldController.client.luau`)**:
   - Because existing `Companion` Parts are no longer removed/re-added on hatch or upgrade, `plot.companions[part].agent` naturally preserves exact `(x, z, yaw, state, targetX, targetZ)` continuously!
   - Ensure `PenWorldController` skips `CaptureCage` models when iterating `companions`, and tracks cage models separately for the overhead countdown timer.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/PenIdleRules.spec.luau` verifies 8-slot capacity (`PenEggMaxQueue = 8`), lowest-free-slot assignment, slot immutability when earlier cages hatch (e.g., hatch slot 1 while slots 2 & 3 stay at 2 & 3; next cage takes slot 1), and rejection when all 8 slots are occupied.
- [x] `tests/unit/DataConfig.spec.luau` verifies `ProfileEgg` with `slotIndex = 1..8` and legacy `slotIndex = nil` both pass `DataConfig.check`, while invalid `slotIndex` (`0`, `9`, `1.5`, `NaN`) fails.
- [x] `tests/unit/PenWorldRules.spec.luau` verifies `formatRemainingTime` for `0`, negative, `NaN`, `0.1`, `45`, `60`, `125`, `3661` seconds.
- [x] `tests/unit/IdleSessionDomain.spec.luau` verifies legacy `penEggs` without `slotIndex` are assigned deterministic unique slots on `onJoin`, and `hatchEgg` preserves remaining eggs' `slotIndex` values.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1` succeeds cleanly.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + `lune`).
- [x] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.

## 7. Result
- `PenEggMaxQueue` is 8. Incubating cages keep `slotIndex` until hatch. Legacy nil slots are filled on `onJoin`. Schema stays v5.
- Overhead tame text is client-side from `HatchReadyAt` every 0.5s. `IdleDynamic` reconciles cages and companions by uid, so existing companions are not rebuilt on hatch or facility upgrade. A newly hatched companion spawns at its cage pad.
- `sync-content.ps1` OK. `verify.ps1` `PASS 582/582 (74 files)`. `tests/sim/IdleProgression.spec.luau` expectation moved from 4 to 8 so the sheet check matches the new queue.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-082.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope (do not alter plot geometry from TASK-080 or R15 dummy/orbit combat from TASK-081).
After editing ConstDataSheet.xlsx, run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1`.
Then run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, and report changed files and test summary concisely.
```
