# TASK-113: Pre-Rolled Beast Grade on Capture Cage Acquisition & 5-Grade 3D Cage Visuals

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: Idle

## 1. Goal (1-2 sentences)
Roll each Capture Cage's target beast `rolledGradeId` (`1..5`) at the moment of acquisition (Boss drop, F7 cheat, or starter placement), persist it backward-compatibly through Carry -> Cage Bag -> 1F Pen Pad -> Hatch, expose the true 5-grade cage appearance (`CaptureCage_G1..G5` + grade aura/smoke/light/nameplate tint) everywhere in 3D, and emit `hatchedResult` on `IdleStateSync` so `TASK-115` can play the hatch cutscene.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/CageCarryRules.luau` *(add optional `rolledGradeId: number?` to `CarriedCage` & `StoredCage`, accept/validate optional `rolledGradeId` in `startCarry` and preserve it in `storeCarriedCage` / `takeStoredCage`; add `resolveCageVisualGrade(rolledGradeId, fallbackGradeId): number`)*
- `src/ReplicatedStorage/Shared/Rules/PenIdleRules.luau` *(add optional `rolledGradeId: number?` to `IncubatingEgg`; accept optional `rolledGradeId` in `placeEgg`; in `hatchEgg`, use valid `egg.rolledGradeId` `1..5` directly instead of re-rolling `gradeWeights`, keeping legacy fallback when `rolledGradeId == nil`)*
- `src/ServerScriptService/Server/Core/DataConfig.luau` *(add optional `rolledGradeId: number?` to `ProfileCarriedCage`, `ProfileStoredCage`, `ProfileEgg`; validate `value.rolledGradeId == nil or isGradeId(value.rolledGradeId)` without changing `schemaVersion = 5`; preserve in copy/migration helpers)*
- `src/ServerScriptService/Server/Domain/IdleSessionDomain.luau` *(add `rollCageGrade(eggId, config, rng): number`; accept optional `rolledGradeId` in `startCarryCage` & `placeEgg`; preserve `rolledGradeId` in `cloneProfile`, `toPenState`, `applyPen`, `placeCarriedCageInPen`, `storeCarriedCageInInventory`, `placeStoredCageInPen`, `buildSnapshot`)*
- `src/ServerScriptService/Server/Adapters/IdleLoopAdapter.luau` *(roll `rolledGradeId` in `startCarryCage`, `grantDroppedEgg`, and `placeStarterEgg`; render 5-grade 3D cage visual from `resolveCageVisualGrade(rolledGradeId, eggGrades[eggId])` in both `syncCarryVisual` and `refreshVisuals`; ensure prefab clones ALSO receive grade-colored `VFX_Origin` smoke/aura/light when missing and set `CageGradeId` attribute + grade-colored nameplate stroke/accent; include `hatchedResult` table on `IdleStateSync` feedback when `HatchEgg` succeeds)*
- `src/StarterPlayer/StarterPlayerScripts/Client/PenWorldController.client.luau` *(tint placed cage nameplate border/title accent from `CageGradeId` attribute using `GradeDataSheet.ColorHex`)*
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/VfxManager.luau` *(align `GRADE_COLORS` table to `GradeDataSheet.ColorHex`: `#B8C0CC`, `#3B82F6`, `#A855F7`, `#F59E0B`, `#EF4444`)*
- `tests/unit/CarryCageFlow.spec.luau` *(verify `rolledGradeId` propagation carry -> bag -> pen -> hatch, legacy `nil` fallback, invalid grade clamping/rejection)*
- `tests/unit/IdleSessionDomain.spec.luau` *(verify `rollCageGrade`, `startCarryCage` -> `placeCarriedCageInPen` / `storeCarriedCageInInventory` -> `placeStoredCageInPen` -> `hatchEgg` exact grade match, and `DataConfig.check` with & without `rolledGradeId`)*

### Out of Scope (Do NOT touch)
- Unified Pen/Cages GUI redesign (`PenRosterController`, `IdleHudController`, `ResponsiveUiRules`) — handled in `TASK-114`.
- 2.25s Hatch Cutscene (`CageHatchCutsceneRules` / `CageHatchCutsceneDriver`) — handled in `TASK-115`.
- Excel `.xlsx`/`.txt` files, `WildHunter.csv`, `LocalizationKeys.luau`, and atlas PNGs (already synced).
- `DataConfig.schemaVersion` (MUST remain `5` — `rolledGradeId` is an optional backward-compatible field).

## 3. Reference
- Design SSOT: `docs/PEN_GUI_AND_CAGE_SYSTEM_SPEC.md` (Section 3.3).
- 3D Cage Spec: `docs/ASSET_SPEC.md` (Section 1.2 `CaptureCage_G1..G5`).
- Grade Color SSOT: `src/ReplicatedStorage/Shared/Table/GradeDataSheet.txt` (`#B8C0CC`, `#3B82F6`, `#A855F7`, `#F59E0B`, `#EF4444`).

## 4. Specification & Data Contracts
- **Exact Exported Types & Signatures**:
  ```luau
  -- CageCarryRules.luau
  export type CarriedCage = {
      uid: string,
      eggId: number,
      acquiredAt: number,
      sourceFloor: number,
      rolledGradeId: number?,
  }
  export type StoredCage = {
      uid: string,
      eggId: number,
      acquiredAt: number,
      locked: boolean?,
      rolledGradeId: number?,
  }
  function CageCarryRules.resolveCageVisualGrade(rolledGradeId: number?, fallbackGradeId: number?): number
  function CageCarryRules.startCarry(
      currentCarried: CarriedCage?,
      uid: string,
      eggId: number,
      acquiredAt: number,
      sourceFloor: number,
      rolledGradeId: number?
  ): (boolean, CarriedCage?, string?)

  -- PenIdleRules.luau
  export type IncubatingEgg = {
      uid: string,
      eggId: number,
      placedAt: number,
      hatchReadyAt: number,
      slotIndex: number?,
      rolledGradeId: number?,
  }
  function PenIdleRules.placeEgg(
      state: PenState,
      config: PenConfig,
      eggId: number,
      eggUid: string,
      now: number,
      rolledGradeId: number?
  ): (boolean, PenState | string)

  -- IdleSessionDomain.luau
  function IdleSessionDomain.rollCageGrade(
      eggId: number,
      config: IdleConfig,
      rng: () -> number
  ): number
  function IdleSessionDomain.startCarryCage(
      profile: DataConfig.PlayerProfile,
      config: IdleConfig,
      uid: string,
      eggId: number,
      acquiredAt: number,
      sourceFloor: number,
      rolledGradeId: number?
  ): (boolean, DataConfig.PlayerProfile | string)
  function IdleSessionDomain.placeEgg(
      profile: DataConfig.PlayerProfile,
      config: IdleConfig,
      eggId: number,
      eggUid: string,
      now: number,
      rolledGradeId: number?
  ): (boolean, DataConfig.PlayerProfile | string)

  -- IdleLoopAdapter.luau ActionFeedback extension (sent on IdleStateSync when action == "HatchEgg" and ok == true):
  export type HatchedResult = {
      uid: string,
      monsterId: number,
      gradeId: number,
      eggId: number,
      slotIndex: number?,
      destination: PenIdleRules.HatchDestination,
  }
  ```
- **Rules & Edge Cases**:
  1. **Grade Validity**: A valid `rolledGradeId` is a finite integer in `1..5`. Passing `nil` is allowed for backward compatibility. Passing an invalid non-nil value (e.g., `0`, `6`, `1.5`, `NaN`, `math.huge`) MUST be rejected by `DataConfig.check` and ignored/clamped cleanly by `resolveCageVisualGrade` (falling back to clamped `fallbackGradeId`, else `1`).
  2. **Consistent Grade From Acquisition to Hatch**:
     - When `startCarryCage`, `grantDroppedEgg`, or `placeStarterEgg` runs in `IdleLoopAdapter`, roll `local rolledGradeId = IdleSessionDomain.rollCageGrade(eggId, config, rollRng)` immediately.
     - `storeCarriedCage` copies `carryingCage.rolledGradeId` into the new `StoredCage`.
     - `placeCarriedCageInPen` and `placeStoredCageInPen` pass `rolledGradeId` into `PenIdleRules.placeEgg`.
     - `PenIdleRules.hatchEgg`: when `egg.rolledGradeId` is an integer in `1..5`, set `gradeId = egg.rolledGradeId` directly (do NOT call `WeightedRollRules.roll(eggCfg.gradeWeights, rng)`!). When `egg.rolledGradeId == nil` (legacy DataStore v5 eggs), keep the existing `WeightedRollRules.roll(eggCfg.gradeWeights, rng)` behavior!
  3. **3D Cage Prefab + Grade VFX & Nameplate**:
     - `buildCaptureCageVisual` uses `effectiveGrade = CageCarryRules.resolveCageVisualGrade(rolledGradeId, eggGrades[eggId])` and `gradeColors[effectiveGrade]`.
     - If `PrefabRegistry.clone("CaptureCage_G" .. effectiveGrade)` succeeds, verify `VFX_Origin` attachment exists (create on `primary` if absent); if it has no `Smoke` / `Aura` emitter or `CageLight` PointLight, attach `addCageSmoke`, `addCageAura` (when `effectiveGrade >= 2 or ready`), and `CageLight` tinted to `gradeColors[effectiveGrade]`, so even a single shared Tripo mesh visually radiates its exact 1..5 grade!
     - Set `CageGradeId` attribute (`1..5`) on both `token` (core) and `cageRoot` (model), and tint the `addCageCountdownPlate` `UIStroke.Color` to `gradeColors[effectiveGrade]`.
  4. **`HatchEgg` Feedback & Destination**:
     - Update `IdleSessionDomain.hatchEgg` (or return `destination` / `eggId` alongside `monster, slotIndex`) so `IdleLoopAdapter.hatchEgg` emits `outgoing.hatchedResult = { uid, monsterId, gradeId, eggId, slotIndex, destination }` on `IdleStateSync` when `HatchEgg` succeeds! Keep all existing callers of `IdleSessionDomain.hatchEgg` working cleanly (extra return values are additive in Luau).
  5. **Zero Roblox Globals**: `CageCarryRules`, `PenIdleRules`, `DataConfig`, and `IdleSessionDomain` remain 100% pure Luau.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] Unit tests verify `rolledGradeId` (`1..5`) rolls at acquisition, persists across Carry -> Bag -> Pen -> Hatch, guarantees `hatchedMonster.gradeId == rolledGradeId`, and preserves legacy `rolledGradeId == nil` save compatibility.
- [ ] `DataConfig.check` accepts valid `rolledGradeId` (`1..5`) and `nil`, and rejects `0`, `6`, `NaN`, and fractional `rolledGradeId`.
- [ ] `CageCarryRules.resolveCageVisualGrade` resolves `rolledGradeId` first, falls back to `fallbackGradeId`, and clamps safely to `1..5`.
- [ ] `VfxManager.luau` `GRADE_COLORS` matches `GradeDataSheet.ColorHex` (`#B8C0CC`, `#3B82F6`, `#A855F7`, `#F59E0B`, `#EF4444`).
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content checks + all `lune` tests).
- [ ] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-113.md and docs/PEN_GUI_AND_CAGE_SYSTEM_SPEC.md (Section 3.3), then implement strictly within Scope & Files and Data Contracts.
Roll `rolledGradeId` (1..5) at Capture Cage acquisition, preserve it backward-compatibly across DataStore v5 (no schemaVersion bump), Carry -> Bag -> Pen -> Hatch (using rolledGradeId directly on hatch), apply 5-grade 3D visuals + grade aura/smoke/light/nameplate tint, align VfxManager GRADE_COLORS to GradeDataSheet, and include `hatchedResult` on IdleStateSync after HatchEgg.
Do NOT touch PenRosterController, IdleHudController, ResponsiveUiRules, Excel sheets, WildHunter.csv, or cutscene files (TASK-114 / TASK-115).
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files and test summary concisely.
```

## 7. Completion Note
- `rolledGradeId` is optional on DataStore v5 (`schemaVersion` stays 5). Acquisition rolls it; hatch uses that integer directly and only re-rolls `gradeWeights` when the field is nil.
- 3D cages resolve `CaptureCage_G1..G5`, attach missing grade smoke/aura/light, and tint the nameplate from `CageGradeId`. `VfxManager.GRADE_COLORS` matches `GradeDataSheet.ColorHex`. `HatchEgg` success adds `hatchedResult` on `IdleStateSync`.
- `verify.ps1`: `PASS 657/657 (76 files)`. Localization keys unchanged (`555`).
