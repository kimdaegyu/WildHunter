# TASK-275: Per-Species Fitness Gear Fit Overrides & Final Automated Verification

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High` *(pure-Luau per-species fit rules, `BossVisual` override wiring, optional `MonsterDataSheet.xlsx` sync, and Lune unit tests)*
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (CompanionGradeVisual 7/7, full verification 1269/1269 across 127 files, exit 0)
- **Pillar**: Idle

## 1. Goal (1-2 sentences)
Apply any per-species waist/wrist fit adjustments measured by Codex in `TASK-274` into `CompanionGradeVisualRules` (and `MonsterDataSheet.xlsx` if needed), wire them into `BossVisual.applyPenGear`, and finalize automated unit test coverage.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/CompanionGradeVisualRules.luau` *(add `getSpeciesGearFit(prefabName)` returning `{ beltScaleMult, beltYOffsetRatio, wristScaleMult }` using measured values from `TASK-274` Delivery Record)*
- `src/ReplicatedStorage/Core/BossVisual.luau` *(apply `getSpeciesGearFit(prefab)` inside `applyPenGear`)*
- `tests/unit/CompanionGradeVisualRules.spec.luau` *(add unit tests for `getSpeciesGearFit` defaults, overrides, and clamping)*

### Out of Scope (Do NOT touch)
- Roblox Studio 3D prefabs (`TASK-274`)
- Pull-up animations (`TASK-270`/`TASK-272`)
- `PenWorldController.client.luau` or `PenWorkoutDriver.luau`

## 3. Reference (Optional — KDS Reuse)
- Read `## Delivery Record` in `docs/tasks/TASK-274.md` first for any per-species fit multipliers/offsets reported during Studio boss test-fitting.

## 4. Specification & Data Contracts
```luau
export type SpeciesGearFit = {
	beltScaleMult: number,     -- default 1.0 (clamp 0.65..1.45)
	beltYOffsetRatio: number,  -- default 0.35 (fraction from Hips to Spine, clamp 0.0..0.85)
	wristScaleMult: number,    -- default 1.0 (clamp 0.65..1.45)
}

function CompanionGradeVisualRules.getSpeciesGearFit(prefabName: string?): SpeciesGearFit
```
- Populate any species overrides noted in `TASK-274` Delivery Record (e.g. `Tutorial/Boss`, `Stage14/Boss`, `Stage15/Boss`). If `TASK-274` reports `"None needed"`, keep clean defaults (`1.0 / 0.35 / 1.0`) with full clamp/sanitization support so future boss species can be tuned in one place.
- Wire `BossVisual.applyPenGear(model, grade, prefabName)` to apply `beltScaleMult`, `beltYOffsetRatio`, and `wristScaleMult`.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/CompanionGradeVisualRules.spec.luau` tests `getSpeciesGearFit` for known overrides, unknown/nil species fallback, and clamping bounds.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content check + all `lune` tests).

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`** *(run AFTER `TASK-274` is marked `DONE`)*
```text
Read docs/tasks/TASK-274.md (Delivery Record) and docs/tasks/TASK-275.md, and implement strictly within TASK-275's Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope. Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter CompanionGradeVisual -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-275.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
