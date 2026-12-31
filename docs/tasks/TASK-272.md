# TASK-272: Register Published Pull-Up Animations (`Enter`, `Loop`, `Exit`) in `Boss.model.json`, `BossAnimationDataSheet.xlsx` & Verify Contracts

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High` *(Rojo animation model registration, Excel data-table sync, animation contract checks, and Lune unit tests)*
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (GymExercise 6/6, full verification 1267/1267 across 127 files, exit 0)
- **Pillar**: Idle

## 1. Goal (1-2 sentences)
Wire the three `HasARD = true` Pull-Up `AnimationId`s and measured durations published by Codex in `TASK-270` into `Boss.model.json` and `BossAnimationDataSheet.xlsx`, sync content tables, and verify all animation/table contracts via Lune tests.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Animations/Boss.model.json` *(add `Boss_Gym_PullUp_Enter`, `Boss_Gym_PullUp_Loop`, `Boss_Gym_PullUp_Exit` using exact `rbxassetid://...` IDs from `docs/tasks/TASK-270.md` Delivery Record)*
- `src/ReplicatedStorage/Shared/Table/BossAnimationDataSheet.xlsx` *(add rows `36`, `37`, `38` with exact `CycleSec` durations from `docs/tasks/TASK-270.md`, then run `scripts/sync-content.ps1 -TablesOnly`)*
- `src/ReplicatedStorage/Shared/Rules/AnimationContractRules.luau` *(only if `shouldLoopClip` or clip-list validation needs explicit entries for `Boss_Gym_PullUp_Enter` = false, `Boss_Gym_PullUp_Loop` = true, `Boss_Gym_PullUp_Exit` = false)*
- `tests/unit/BossScaleRules.spec.luau` *(or `tests/unit/GymExerciseRules.spec.luau`: verify all 3 Pull-Up clips exist in both `Boss.model.json` and `BossAnimationDataSheet.txt` with valid positive `CycleSec` and non-empty `rbxassetid://` IDs)*

### Out of Scope (Do NOT touch)
- `PenWorkoutRules.luau`, `PenWorkoutAdapter.luau`, `PenWorkoutDriver.luau` (already implemented in `TASK-271`)
- Roblox Studio prefabs or FBX re-publishing (`TASK-270`)
- Never hand-edit `BossAnimationDataSheet.txt` directly; edit `BossAnimationDataSheet.xlsx` and run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`.

## 3. Reference (Optional — KDS Reuse)
- Read `## Delivery Record` in `docs/tasks/TASK-270.md` for the exact published `AnimationId`s and durations before making any edits.

## 4. Specification & Data Contracts

### A. `src/ReplicatedStorage/Animations/Boss.model.json`
Add the 3 animation entries matching `TASK-270` Delivery Record:
```json
{
  "Name": "Boss_Gym_PullUp_Enter",
  "ClassName": "Animation",
  "Properties": {
    "AnimationId": "rbxassetid://<ENTER_ID_FROM_TASK_270>"
  }
},
{
  "Name": "Boss_Gym_PullUp_Loop",
  "ClassName": "Animation",
  "Properties": {
    "AnimationId": "rbxassetid://<LOOP_ID_FROM_TASK_270>"
  }
},
{
  "Name": "Boss_Gym_PullUp_Exit",
  "ClassName": "Animation",
  "Properties": {
    "AnimationId": "rbxassetid://<EXIT_ID_FROM_TASK_270>"
  }
}
```

### B. `src/ReplicatedStorage/Shared/Table/BossAnimationDataSheet.xlsx`
Append 3 rows (then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`):

| Id | AnimationGroup | AnimClip | PropType | SfxCue | Weight | CycleSec |
|---|---|---|---|---|---|---|
| `36` | `Exercise_PullUp_Enter` | `Boss_Gym_PullUp_Enter` | `PullUpBar` | `BossStepHeavy` | `100` | `<EnterSec from TASK-270>` |
| `37` | `Exercise_PullUp_Loop` | `Boss_Gym_PullUp_Loop` | `PullUpBar` | `BossSwing` | `100` | `<LoopCycleSec from TASK-270>` |
| `38` | `Exercise_PullUp_Exit` | `Boss_Gym_PullUp_Exit` | `PullUpBar` | `BossStepHeavy` | `100` | `<ExitSec from TASK-270>` |

### C. `AnimationContractRules.luau` & Tests
- Confirm `shouldLoopClip("Boss_Gym_PullUp_Loop") == true` and `shouldLoopClip("Boss_Gym_PullUp_Enter") == false`, `shouldLoopClip("Boss_Gym_PullUp_Exit") == false`.
- Add a Lune unit test asserting that `Boss_Gym_PullUp_Enter`, `Boss_Gym_PullUp_Loop`, and `Boss_Gym_PullUp_Exit`:
  1. Exist in `src/ReplicatedStorage/Animations/Boss.model.json` with valid `^rbxassetid://%d+$` IDs.
  2. Exist in `src/ReplicatedStorage/Shared/Table/BossAnimationDataSheet.txt` with `PropType == "PullUpBar"`, valid `SfxCue`, and `CycleSec > 0`.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `docs/tasks/TASK-270.md` Delivery Record IDs & durations match `Boss.model.json` and `BossAnimationDataSheet.txt` 1:1.
- [x] Unit test validates all 3 Pull-Up clip registrations and `CycleSec > 0`.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content check + all `lune` tests).

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`** *(run AFTER `TASK-270` is marked `DONE`)*
```text
Read docs/tasks/TASK-270.md (Delivery Record) and docs/tasks/TASK-272.md, and implement strictly within TASK-272's Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope. Do NOT hand-edit BossAnimationDataSheet.txt directly; update BossAnimationDataSheet.xlsx and run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`. Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter GymExercise -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-272.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
