# TASK-035B: MHW Boss 4-Part Runtime, 3D Volume Overlap Hits, Multi-Hit Ticks & Restraint-Seal VFX

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Claude Sonnet 5.5` *(multi-actor server/client sync across `DungeonRuntimeAdapter`, `CombatRuntimeAdapter`, `CombatController`, `VfxManager`, and `DungeonHudController` — live 3D `GetPartBoundsInBox` overlap detection, multi-hit tick sequencing, 3-part restraint-seal VFX shatter without mesh shrinking, and visceral PartBreak stagger package)*
- **Status**: DONE (verify.ps1 exit 0 — STOP GATE reached; do not start TASK-036 until art/animation + Studio playtest)
- **Pillar**: BossAction / HackAndSlash (Phase 4.5-B of `docs/ROADMAP_V1.md` — **Final Ticket Before Studio Art & Animation STOP GATE**)

## 1. Goal (1-2 sentences)
Wire the pure MHW 4-part boss combat rules shipped in `TASK-035` into live Roblox server adapters and client controllers: 3D volume overlap (`Workspace:GetPartBoundsInBox`) + `BossHitboxRules.selectBestPart` (1-hit-1-part with multi-part `Leg` support), multi-hit tick sequencing (`attackSerial` + `hitIndex`), 3 visually distinct restraint-seal VFX (`VFX_Seal_HeadCrown` orbiting forehead ring, `VFX_Seal_BackChains` dorsal X-chains, `VFX_Seal_TailShackle` tail shackle) that shatter cleanly **without shrinking part `Size`**, visceral `PartBreak` stagger feel (hitstop + shatter VFX + SFX + heavy shake + banner + party-wide rewards), and optional procedural `LowerTorso` tail `Motor6D` sway.

## 2. Scope & Files
### Modify — Pure Contract & Localization (Minimal)
- `src/ReplicatedStorage/Shared/Rules/PrefabContractRules.luau`
  - Allow non-breakable boss hitbox parts (`BreakThresholdRatio == 0`, such as `Part_LegL` / `Part_LegR` tagged `BreakPartId = "Leg"`) without raising an error in `validateBossParts`, while still rejecting `< 0`, `> 1`, or `NaN`, and verifying the boss has at least one breakable part (`ratio > 0`).
- `src/localization/WildHunter.csv` (+ regenerated `src/ReplicatedStorage/Core/LocalizationKeys.luau` via `scripts/sync-content.ps1 -LocOnly`)
  - Append 4 EN+KO keys (keep legacy `Boss.Part.Horn`/`Wing` intact for backward compatibility):
    - `Boss.Part.Head` (`Head` / `머리`)
    - `Boss.Part.Back` (`Back` / `등`)
    - `Boss.Part.Leg` (`Leg` / `다리`)
    - `Boss.Phase.PartBreak` (`SEAL BROKEN` / `구속 파괴`)

### Modify — Server Adapters
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`
  - **4-Part Multi-Hitbox Support**:
    - Change `FloorVisual.breakParts` from `{ [string]: BreakVisual }` to `{ [string]: { BreakVisual } }` so multiple `BasePart`s sharing a `BreakPartId` (e.g., `Part_LegL` and `Part_LegR` both tagged `BreakPartId = "Leg"`) are all tracked instead of overwriting each other.
    - Update whitebox boss (`PART_ORDER = { "Head", "Back", "Tail", "Leg" }` + `BREAK_OFFSETS`):
      - `Part_Head` (`BreakPartId = "Head"`): forward crouched height `~4.6` studs (ground melee reachable)
      - `Part_Back` (`BreakPartId = "Back"`): elevated dorsal height `~6.6` studs (out of standing melee reach; exposed when `KnockedDown`)
      - `Part_Tail` (`BreakPartId = "Tail"`): rear lower height `~2.4` studs
      - `Part_LegL` & `Part_LegR` (`BreakPartId = "Leg"`): lower legs at `~1.5` studs (`BreakThresholdRatio = 0`, no seal VFX)
    - In `adoptPrefab`: collect ALL descendants matching each `config.breakPartId` into `visual.breakParts[config.breakPartId]`; ensure `CanCollide = false`, `CanQuery = true`, `Anchored = false` (except `HumanoidRootPart` anchored by `placeBoss`), `Massless = true`.
  - **Restraint-Seal VFX Without Mesh Shrinking (`reconcileBreaks`)**:
    - **DELETE** the legacy `entry.part.Size = entry.baseSize * 0.45` and `entry.part.Transparency = 0.72` shrinking code (never resize rigged R15/welded parts!).
    - For every breakable part (`config.breakThresholdRatio > 0`, `config.breakFxStyle ~= "None"`):
      - Look for an artist-authored child named `BreakFx` under the part (or clone `ReplicatedStorage/Assets/VFX/<VfxContractRules.resolveBossSealVfx(style)>` if present); if neither exists, attach a clean procedural whitebox `BreakFx` container welded to the part with unmistakable visual distinction even in hunched gorilla posture:
        - `HeadCrown`: glowing bright **gold/violet orbiting ring** positioned in front of/around forehead (`Weld`/`Motor6D` rotated smoothly each step).
        - `BackChains`: heavy dark **crimson/obsidian X-shaped cross-bars + rune sparks** across the upper back.
        - `TailShackle`: **cyan/violet shackle ring + drifting dark mist** encircling the tail.
      - In `reconcileBreaks`: when `alive == false` or `runtime.broken == true`, disable all `ParticleEmitter` / `Beam` / `PointLight` and hide ornamental `BasePart`s (`Transparency = 1`) inside `BreakFx`; when `alive == true` and `not runtime.broken`, restore their base `Enabled` / `Transparency`.
  - **Optional Procedural R15 Tail `Motor6D` Sway**:
    - During `adoptPrefab`, scan for any `Motor6D` whose name contains `"Tail"` (case-insensitive) and record its rest `C0`; on heartbeat while boss is alive (not `Dead`), apply a gentle procedural yaw sway (`math.sin(t * 2.6) * rad(14)` in Idle/Walk, amplified during `TailSweep` `Active` phase). Zero-op if no tail `Motor6D` exists (whitebox-safe).
  - **Weakened Pattern Range & Party-Wide Break Rewards**:
    - In `damageTelegraph` / telegraph visual spawning: honor `event.effectiveHitboxRange` (when present on `FloorStepEvent`) so breaking `Head`/`Back` visibly shrinks `LungingBite` / `AshRoarSlam` reach as well as damage.
    - In `applyPlayerBossHit`:
      - Award `outcome.bonusDrop` to **ALL** `outcome.breakRecipientUserIds` (fallback `{ player.UserId }` if empty) — fixing the single-recipient bug!
      - Pass `isWeakPoint`, `brokenPartId = outcome.brokenPartId`, `triggeredPartBreakStagger = outcome.triggeredPartBreakStagger`, `partId = cmd.partId` into `broadcastHit` (`CombatHitBroadcast`).
  - **Closest Multi-Part Position Validation (`getBossHitTarget`)**:
    - Update `getBossHitTarget(userId, partId, attackerPos?)` to search all parts in `visual.breakParts[partId]` and return the nearest part's world position (so hitting `Part_LegL` or `Part_LegR` validates distance accurately against whichever leg was actually struck).
- `src/ServerScriptService/Server/Adapters/CombatRuntimeAdapter.luau`
  - Forward optional `attackSerial` and `hitIndex` from `HitBoss` / `HitMobs` / `HitDummy` payloads into `CombatSessionDomain.validateAndResolveHit`.
  - Relax `RequestGate` for multi-hit ticks belonging to the same `attackSerial` (or allow `0.06s` minimum interval on hit actions while `CombatSessionDomain` authoritatively rejects duplicate `(attackSerial, hitIndex)` and out-of-range `hitIndex`).
  - Forward `attackerPos = root.Position` to `dungeonAdapter().getBossHitTarget(player.UserId, partId, root.Position)`.

### Modify — Client Systems & Controllers
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/VfxManager.luau`
  - Add whitebox presets in `PRESETS` for `VFX_Seal_HeadCrown`, `VFX_Seal_BackChains`, `VFX_Seal_TailShackle` (respecting `VfxContractRules` budgets).
- `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau`
  - **3D Volume Overlap Boss Part Detection (1 Hit = 1 Part)**:
    - Replace 2D XZ `nearestBreakPart` with `detectOverlappedBossPart(boss, bossRoot, root, facing, move)`:
      - Compute the move's 3D strike box centered in front of `root` using `move.hitboxRange` / `move.hitboxWidthDeg` (and height span covering grounded R15 swings `Y - 1.5` to `Y + 4.5` studs, with vertical reach expanded for ranged `Staff` / aerial moves).
      - Run `Workspace:GetPartBoundsInBox(boxCFrame, boxSize, overlapParams)` filtered strictly to `boss` descendants (`FilterType.Include`).
      - Collect every overlapped `BasePart` carrying a string `BreakPartId` attribute into `{ BossHitboxRules.PartHitCandidate }` (reading `HitZone`, `BreakThresholdRatio > 0`, and broken state via boss part attributes / HUD state).
      - Call `BossHitboxRules.selectBestPart(candidates, attackerPos3D, attackDir3D, strikeCenter3D)` -> returns **at most 1 winning `partId`**.
      - If no `BreakPartId` part overlapped, check whether the box touched the boss body (`bossRoot` / torso within reach) and send `partId = nil` (body 1.0x hit); if completely out of range, do not fire `HitBoss`.
  - **Multi-Hit Tick Scheduling (`attackSerial` + `hitIndex = 1..HitCount`)**:
    - On each `MoveStarted:<slot>` event: increment `attackSerial`, compute `pendingHitTicks = BossHitboxRules.computeHitTickTimes(move.hitStartSec, move.hitEndSec, move.hitCount or 1)` (scaled by attack speed), and reset `nextTickIndex = 1`.
    - During `Attacking`, as each scheduled tick time is crossed (with `HitStart` marker firing tick 1 if animation-driven): invoke `onHitWindow(slot, attackSerial, hitIndex)` so a 3-hit advancing move (e.g., 1.0s whirlwind every `0.333s` or `DualBlades` `Special` 4-hit / `Greatsword` `Charge3` 2-hit) **re-evaluates the live 3D overlapped boss part at each tick's position** and sends `{ moveSlot, attackSerial, hitIndex, partId, chargeDamageMult }`.
  - **Visceral `PartBreak` Stagger Feel Package**:
    - In `CombatHitBroadcast` listener: read `isWeakPoint`, `brokenPartId`, `triggeredPartBreakStagger`.
    - Pass `isWeakPoint` and `isPartBreak = brokenPartId ~= nil` into `VfxContractRules.resolveHitVfx(isCritical, isWeakPoint, isPartBreak)`.
    - When `brokenPartId ~= nil`:
      - Play `VFX_Boss_PartBreak` at impact position, play `SoundManager.playCue("BossPartBreak")`, apply heavy hitstop (`CombatFeelRules.getHitstopForSeconds(0.10, settings.reducedVfx)`), trigger `CameraShakeDriver.triggerPreset("Heavy")` (or `"Ultra"` if `triggeredPartBreakStagger`), and show a bold localized break popup above impact.
- `src/StarterPlayer/StarterPlayerScripts/Client/DungeonHudController.client.luau`
  - Update `PART_ORDER = { "Head", "Back", "Tail" }` and `PART_KEYS` to use `Boss_Part_Head`, `Boss_Part_Back`, `Boss_Part_Tail` (keeping `Horn`/`Wing` fallback mappings so legacy snapshots never crash; omit non-breakable `Leg` from the break-badge strip).
  - Handle `boss.phase == "PartBreak"` in phase badge (`LocalizationKeys.Boss_Phase_PartBreak`, gold/amber highlight) and trigger the `BossPartBreak` callout banner with the localized broken part name.

### Modify — Existing Unit Tests
- `tests/unit/PrefabContractRules.spec.luau`: add assertions verifying `BreakThresholdRatio == 0` (non-breakable `Leg`) passes validation when the boss also has a breakable part (`Head`), while negative / `> 1` / `NaN` still fail.

### Out of Scope (Do NOT touch)
- Excel data sheets (`*.xlsx` / `*.txt`) — already finalized in `TASK-035`.
- Pure combat core files (`BossHitboxRules.luau`, `BossCombatFSM.luau`, `DungeonRuntimeDomain.luau`, `CombatSessionDomain.luau`) — already verified in `TASK-035`.
- Phase 5 Production UI Modals (`TASK-036`–`TASK-038`).

## 3. Architecture & Safety Constraints
- **Zero Mesh Shrinking**: `DungeonRuntimeAdapter` MUST NEVER mutate `part.Size` on break. Only toggle `BreakFx` visibility/emitters so R15 `Motor6D`/`WeldConstraint` rigs stay 100% intact.
- **No Unbounded Loops / Memory Leaks**: `OverlapParams` reused (not allocated every frame); any procedural `BreakFx` parts are welded/parented cleanly inside the boss model and destroyed with it; tail sway checks `motor.Parent ~= nil`.
- **Whitebox & Mobile Safe**: Missing `ReplicatedStorage/Assets/VFX/VFX_Seal_*` prefabs fall back silently to lightweight procedural `BreakFx` (respecting `Reduced VFX` settings on client VFX bursts).
- **Localization Rule**: Never hardcode `"Head"`/`"Back"`/`"Leg"`/`"SEAL BROKEN"` strings in UI; sync `WildHunter.csv` via `scripts/sync-content.ps1 -LocOnly`.

## 4. Specification & Key Data Contracts

### 4.1 `CombatAction` (`"HitBoss"` / `"HitMobs"` / `"HitDummy"`) Additive Payload Fields
```luau
{
	moveSlot = slot,
	chargeDamageMult = chargeDamageMult,
	attackSerial = attackSerial, -- positive integer per attack activation
	hitIndex = hitIndex,         -- 1 .. move.hitCount
	partId = partId,             -- winning single partId from BossHitboxRules.selectBestPart (or nil for body)
}
```

### 4.2 `CombatHitBroadcast` Additive Fields
```luau
{
	-- existing fields preserved unchanged
	partId = cmd.partId,
	isWeakPoint = isWeakPoint,                     -- true if hit part's active mult > 1.25 (e.g. Head 1.5x or broken Back 1.25x)
	brokenPartId = outcome.brokenPartId,           -- "Head" | "Back" | "Tail" | nil
	triggeredPartBreakStagger = outcome.triggeredPartBreakStagger,
}
```

### 4.3 Boss Part Broken Attribute Sync (for Client `BossHitboxRules` Tie-Breaker)
- Whenever `reconcileBreaks` runs on the server, set `part:SetAttribute("PartBroken", isBroken)` on every `BasePart` in `visual.breakParts[partId]` so `CombatController`'s 3D overlap scan reads live `isBroken` directly from the replicated `BasePart` without extra Remote traffic!

## 5. Edge Cases to Verify
1. **Non-Breakable `Leg` Prefab Validation**: `PrefabContractRules.validatePrefabSnapshot("Boss", ...)` accepts `Part_LegL` & `Part_LegR` with `BreakPartId = "Leg"` and `BreakThresholdRatio = 0` alongside breakable `Head`, with zero errors/warnings.
2. **Multi-Part Array Tracking**: `DungeonRuntimeAdapter` stores BOTH `Part_LegL` and `Part_LegR` under `visual.breakParts["Leg"]` and validates `getBossHitTarget` against whichever leg is closer to the attacker.
3. **1-Hit-1-Part Guarantee**: Wide Greatsword swings overlapping `Head`, `Back`, `Tail`, and `Leg` send exactly ONE `HitBoss` request per tick with the single winner from `BossHitboxRules.selectBestPart`.
4. **Multi-Hit Re-Evaluation**: A move with `HitCount = 2` (Greatsword `Charge3`) or `HitCount = 4` (DualBlades `Special`) fires `hitIndex = 1..HitCount` with the same `attackSerial`, re-sampling overlapped parts at each tick without being dropped by `RequestGate`.
5. **No Resize on Break & Clean Respawn Restore**: Breaking `Head`/`Back`/`Tail` disables `BreakFx` without touching `part.Size`, grants break rewards to every participant in `breakRecipientUserIds`, and restores `BreakFx` cleanly on boss respawn or arena reset.
6. **Zero Regression**: `scripts/sync-content.ps1 -LocOnly` + `scripts/verify.ps1` exits `0` (`stylua` + `selene` + Excel/Loc/Atlas checks + all 377+ Lune tests).

## 6. Acceptance Criteria (Automated Tests Only)
- [ ] `PrefabContractRules.luau` & `tests/unit/PrefabContractRules.spec.luau` updated and passing for non-breakable (`BreakThresholdRatio == 0`) boss parts.
- [ ] `WildHunter.csv` updated with `Boss.Part.Head`, `Boss.Part.Back`, `Boss.Part.Leg`, `Boss.Phase.PartBreak` and synced via `scripts/sync-content.ps1 -LocOnly`.
- [ ] `DungeonRuntimeAdapter.luau`, `CombatRuntimeAdapter.luau`, `CombatController.client.luau`, `VfxManager.luau`, and `DungeonHudController.client.luau` updated with `--!strict`, passing `stylua` + `selene`.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0`.
- [ ] **STOP GATE REACHED**: Once `TASK-035B` passes `verify.ps1`, **STOP further coding (do NOT start `TASK-036`)** and notify the user to produce the B1F Tripo 3D models + Blender tail split + R15 Avatar Auto-Setup + NoCapMoCap animations and perform a live Roblox Studio boss-combat playtest.
