# TASK-041: Animation-Synced SFX Timing, Marker Priority, Multi-Hit Debounce & Boss Marker Audio Bridge

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High` *(all pure rules, exact function signatures, audio cue policies, debounce window, and client bridge wiring are explicitly specified below — no architectural guesswork required)*
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE
- **Pillar**: BossAction & HackAndSlash (Phase 4.6 Polish — Playtest Video Fix #1)

## 1. Goal (1-2 sentences)
Ensure every player weapon swing, skill, multi-target cleave impact, and boss attack SFX fires in tight sync **during** the animation rather than late after recovery: prioritize animation `SFX` Keyframe Markers with a lead-in fallback timer, register the 4 new `SoundDataSheet` cues (`BossSwing`, `BossSlam`, `BossRoar`, `Footstep`), add `Skill1`/`Skill2` swing specs, debounce redundant multi-mob broadcast impact SFX, and bridge server boss animation markers to 3D client SFX.

## 2. Scope & Files
### Modify — Pure Logic (`--!strict`, ZERO Roblox globals)
- `src/ReplicatedStorage/Shared/Rules/CombatFeelRules.luau`
  - Extend `SfxCueId` union with `"BossSwing" | "BossSlam" | "BossRoar" | "Footstep"`.
  - Add matching entries to `SFX_POLICIES` (rowIds `30..33`, matching the already-synced `SoundDataSheet.txt`).
  - Add `"Skill1"` and `"Skill2"` to `SWING_SLOTS` and `HEAVY_SWING_SLOTS`, and raise the minimum swing `playbackSpeed` clamp from `0.5` to `0.68` so heavy Greatsword/Hammer swings never sound sluggish or stretched past the animation.
  - Export 3 new pure helper functions (exact signatures & formulas in Section 4.1):
    - `CombatFeelRules.computeSwingCueTimeSec(hitStartSec: number, moveStartSec: number?): number`
    - `CombatFeelRules.shouldPlayBroadcastHitSfx(isLocalAttacker: boolean, isCrit: boolean, alreadyPredicted: boolean, lastLocalImpactAt: number?, now: number, debounceSec: number?): boolean`
    - `CombatFeelRules.resolveBossMarkerCue(markerKind: string?, param: string?): (string?, number?)`

### Modify — Client Adapter
- `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau`
  - **Swing Audio Lead-In + Marker Priority (Zero Double-Fire)**:
    - Track per-attack swing audio state (`swingAudioSerial: number`, `pendingSwingSlot: CombatActionFSM.MoveSlot?`, `pendingSwingCueSec: number?`).
    - On `beginAttackTicks(move)`: arm `pendingSwingSlot = move.moveSlot` and `pendingSwingCueSec = CombatFeelRules.computeSwingCueTimeSec(move.hitStartSec, move.moveStartSec) / attackSpeedMult()`.
    - When an animation `"SFX"` marker fires inside `onMarker`: play the marker's cue immediately AND if `slot ~= nil` and the marker cue is `"SwingLight"` or `"SwingHeavy"` (or any cue during an active attack windup/active window), mark `swingAudioSerial = attackSerial` and clear `pendingSwingSlot` so the fallback timer does NOT double-play the swing.
    - In `RenderStepped` (while `fsmState.phase == "Attacking"` and `pendingSwingSlot ~= nil` and `swingAudioSerial ~= attackSerial`): once `fsmState.phaseElapsed >= pendingSwingCueSec`, play the swing SFX via `playSwingAudio(pendingSwingSlot)` and clear `pendingSwingSlot`.
    - Keep `playSwingVisuals(slot)` (triggered on `onHitStart`) playing the Slash Arc VFX once per `attackSerial`, and call `playSwingAudio(slot)` only if `swingAudioSerial ~= attackSerial` (safety net when `hitStartSec == 0`).
    - Clear `pendingSwingSlot = nil` / `pendingSwingCueSec = nil` inside `forceIdleCombat()` and `switchWeapon()`.
  - **Multi-Hit & RTT Impact SFX Debounce**:
    - Track `lastLocalImpactAt: number? = nil`.
    - Update `lastLocalImpactAt = os.clock()` inside `triggerPredictedImpact(...)` right after playing the predicted hit SFX.
    - In `onHitBroadcast`: replace the raw `if not alreadyPredicted or isCrit then` SFX gate with `CombatFeelRules.shouldPlayBroadcastHitSfx(isLocalAttacker, isCrit, alreadyPredicted, lastLocalImpactAt, os.clock())`. When it returns `true` and `isLocalAttacker` is true, also update `lastLocalImpactAt = os.clock()`.
  - **Boss Animation Marker -> 3D Client SFX Bridge**:
    - Track `observedBossModel: Model? = nil` and `lastObservedBossMarkerSeq: number = 0`.
    - In `RenderStepped`, whenever `liveBoss` changes, reset `observedBossModel = liveBoss` and initialize `lastObservedBossMarkerSeq = (liveBoss:GetAttribute("BossMarkerSeq") as number or 0)` (do NOT replay stale markers from before entering the arena).
    - Whenever `liveBoss ~= nil` and `tonumber(liveBoss:GetAttribute("BossMarkerSeq")) > lastObservedBossMarkerSeq`: update `lastObservedBossMarkerSeq`, read `BossLastMarker` and `BossMarkerParam`, call `CombatFeelRules.resolveBossMarkerCue(markerKind, markerParam)`, and if a cue is returned, call `SoundManager.playCue(cue, { volumeMult = volMult, position = liveBossRoot.Position })`.
    - Reset `observedBossModel = nil` and `lastObservedBossMarkerSeq = 0` inside `cleanup()` and `CharacterAdded`.

### Modify — Tests
- `tests/unit/SoundTableLoader.spec.luau`
  - Add `"BossSwing"`, `"BossSlam"`, `"BossRoar"`, `"Footstep"` to `REQUIRED_KEYS` and verify they resolve as `World3D` `Combat` cues from the synced `SoundDataSheet.txt`.
- `tests/unit/CombatFeelRules.spec.luau`
  - Update `CUES` and row checks to include `"BossSwing"`, `"BossSlam"`, `"BossRoar"`, `"Footstep"`.
  - Update `getSwingAudioSpec` tests for `"Skill1"`, `"Skill2"`, and the new `0.68` minimum `playbackSpeed` clamp.
  - Add unit tests for `computeSwingCueTimeSec`, `shouldPlayBroadcastHitSfx`, and `resolveBossMarkerCue` (happy paths + edge cases).

### Out of Scope (Do NOT touch)
- Any `.xlsx`, `.txt`, or `.csv` files (`SoundDataSheet.xlsx/.txt` and `WildHunter.csv` were already updated & synced).
- `SoundManager.luau`, `ReplicatedFirst`, or `LoadingScreen` (handled separately in `TASK-042`).
- `DungeonRuntimeAdapter.luau` (it already publishes `BossLastMarker`, `BossMarkerParam`, `BossMarkerSeq` on the boss `Model`).
- `VfxManager.luau` and `VfxContractRules.luau`.

## 3. Reference (Optional — KDS Reuse)
- None required; builds directly on WildHunter's `AnimationContractRules` (`SFX` / `Footstep` / `Telegraph` markers) and `DungeonRuntimeAdapter.onBossMarker`.

## 4. Specification & Data Contracts

### 4.1 `src/ReplicatedStorage/Shared/Rules/CombatFeelRules.luau`
```luau
export type SfxCueId =
	"HitLight"
	| "HitHeavy"
	| "HitCrit"
	| "Dodge"
	| "Evade"
	| "BossTelegraph"
	| "BossPartBreak"
	| "BossStun"
	| "BossSwing"
	| "BossSlam"
	| "BossRoar"
	| "Footstep"
	| "CageOpen"
	| "UiClick"
	| "SwingLight"
	| "SwingHeavy"
	| "ChargeTick"
```

- New `SFX_POLICIES` entries (matching `SoundDataSheet.txt` IDs `30..33`):
  - `BossSwing = { cueId = "BossSwing", rowId = 30, priority = 64, cooldownSec = 0.12, volumeScale = 0.85 }`
  - `BossSlam = { cueId = "BossSlam", rowId = 31, priority = 78, cooldownSec = 0.15, volumeScale = 0.95 }`
  - `BossRoar = { cueId = "BossRoar", rowId = 32, priority = 82, cooldownSec = 0.35, volumeScale = 0.90 }`
  - `Footstep = { cueId = "Footstep", rowId = 33, priority = 12, cooldownSec = 0.14, volumeScale = 0.32 }`

- `CombatFeelRules.getSwingAudioSpec(weaponType: string?, moveSlot: string?): SwingAudioSpec?` updates:
  - Add `"Skill1"` and `"Skill2"` to `SWING_SLOTS` and `HEAVY_SWING_SLOTS`.
  - Move modifiers for new slots:
    - `Skill1`: `speedMult = 0.86`, `volumeMult = 0.85`
    - `Skill2`: `speedMult = 0.78`, `volumeMult = 0.95`
  - Update `playbackSpeed` clamp from `[0.5, 1.6]` to **`[0.68, 1.6]`** so slow/heavy Greatsword & Hammer moves stay crisp and aligned with animation motion (`math.clamp(baseSpeed * speedMult, 0.68, 1.6)`).

- New pure functions:
```luau
-- Computes when the fallback swing whoosh SFX should fire during an attack windup (before HitStart).
-- Rules:
--   * Non-finite or <= 0 hitStartSec -> returns 0.
--   * Default lead time = hitStartSec * 0.50.
--   * If moveStartSec is finite, > 0, and < hitStartSec:
--       lead time = math.max(moveStartSec, hitStartSec * 0.45)
--   * Final result clamped to [0, hitStartSec].
function CombatFeelRules.computeSwingCueTimeSec(hitStartSec: number, moveStartSec: number?): number

-- Decides whether a server CombatHitBroadcast should play impact SFX on this client.
-- Prevents late RTT duplicate booms when a single cleave hits multiple mobs or overlaps local prediction.
-- Default debounceSec = 0.12 (clamped >= 0; non-finite -> 0.12).
-- Rules:
--   * Non-local attacker (witnessing another player's hit): always returns true.
--   * Local attacker:
--       - If alreadyPredicted == true and isCrit ~= true -> returns false.
--       - If isCrit == true -> returns true (upgrade local normal hit to crit punch), UNLESS
--         lastLocalImpactAt is finite and (now - lastLocalImpactAt) < (debounceSec * 0.35) and alreadyPredicted ~= true
--         (prevents 3 simultaneous multi-mob crits in the same cleave from stacking 3 loud thunder SFX).
--       - Otherwise (alreadyPredicted == false, isCrit ~= true):
--         returns false if lastLocalImpactAt is finite, now is finite, and (now - lastLocalImpactAt) >= 0 and (now - lastLocalImpactAt) < debounceSec;
--         returns true otherwise.
function CombatFeelRules.shouldPlayBroadcastHitSfx(
	isLocalAttacker: boolean,
	isCrit: boolean,
	alreadyPredicted: boolean,
	lastLocalImpactAt: number?,
	now: number,
	debounceSec: number?
): boolean

-- Resolves a boss animation Keyframe Marker (from BossLastMarker / BossMarkerParam attributes)
-- into a SoundManager cue key and optional volumeMult.
-- Rules:
--   * markerKind == "SFX":
--       - Trims param; if non-empty returns (trimmedParam, 1.0), else (nil, nil).
--   * markerKind == "Footstep":
--       - Trims param; returns (if non-empty then trimmedParam else "Footstep", 0.55).
--   * markerKind == "HitStart":
--       - Trims param (case-insensitive check):
--           - contains "slam" or "roar" -> ("BossSlam", 1.0)
--           - otherwise -> ("BossSwing", 0.9)
--   * markerKind == "Telegraph":
--       - Trims param (case-insensitive check):
--           - contains "roar" -> ("BossRoar", 0.95)
--           - otherwise -> (nil, nil) -- DungeonHudController already plays BossTelegraph on phase transition.
--   * Any other / nil / empty markerKind -> returns (nil, nil).
function CombatFeelRules.resolveBossMarkerCue(markerKind: string?, param: string?): (string?, number?)
```

### 4.2 Edge Cases to Handle
1. **Zero or negative `hitStartSec` / `NaN` / `math.huge`**: `computeSwingCueTimeSec` returns `0` without throwing.
2. **Repeated `SFX` marker + fallback timer in the same attack**: `swingAudioSerial == attackSerial` guarantees at most **one** automatic swing whoosh per attack serial; explicit non-swing `SFX` markers (e.g., `"ChargeTick"`, `"BossRoar"`) still play immediately.
3. **Attack interrupted by Dodge / CC / Cage Carry / Weapon Switch**: `pendingSwingSlot` and `pendingSwingCueSec` are cleared immediately so a cancelled attack never plays a ghost swing SFX later.
4. **Boss respawn or entering arena mid-fight**: initializing `lastObservedBossMarkerSeq` to the boss's current `BossMarkerSeq` attribute on first detection prevents playing stale audio from a previous attack.
5. **Local-register limit in `CombatController.client.luau`**: pack any new small state variables or constants cleanly (e.g., inside a single `local audioState = { ... }` table) to stay well below Luau's 200 local-register limit.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `SoundTableLoader.spec.luau` verifies `BossSwing`, `BossSlam`, `BossRoar`, and `Footstep` resolve cleanly from `SoundDataSheet.txt` (`World3D`, `Combat`, `Enabled == true`).
- [ ] `CombatFeelRules.spec.luau` covers `BossSwing`/`BossSlam`/`BossRoar`/`Footstep` policies, `Skill1`/`Skill2` swing specs, `0.68` min playback speed clamp, `computeSwingCueTimeSec`, `shouldPlayBroadcastHitSfx`, and `resolveBossMarkerCue` (including `NaN`/`Inf`/empty/case-insensitive edge cases).
- [ ] `CombatController.client.luau` fires fallback swing audio at `computeSwingCueTimeSec(...)` (prioritizing `SFX` markers with zero double-fire), debounces multi-mob broadcast hit SFX via `shouldPlayBroadcastHitSfx`, and bridges boss `BossMarkerSeq` updates to 3D `SoundManager.playCue`.
- [ ] Zero Roblox engine globals inside `Shared/Rules/`.
- [ ] Targeted and full verification exit `0`:
  - `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Sound`
  - `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter CombatFeel`
  - `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1`

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-041.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope (Excel/.txt/.csv files, SoundManager.luau, ReplicatedFirst, DungeonRuntimeAdapter.luau, or VFX files).
Keep CombatController.client.luau under Luau's 200 local-register limit by grouping new audio tracking fields in one table.
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Sound`, `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter CombatFeel`, and then `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until all exit 0, then report changed files and test summary concisely.
```
