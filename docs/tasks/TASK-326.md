# TASK-326: Gym Station Lv.10/Lv.15 Unlock Swap & Offline Gold Flight 120% Boost

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High`
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (`scripts/verify.ps1` exit 0 — PASS 1499/1499 tests, 132 files)
- **Pillar**: Idle
- **Prerequisites**: Run after `TASK-325` finishes (enforce 1 active agent per working tree).

## 1. Goal (1-2 sentences)
1. Swap the Gym unlock levels of rear Barbell (Station 19) and Pull-Up Bar (Station 20) so Pull-Up Bar activates at Gym Level 10 and rear Barbell activates at Gym Level 15.
2. Increase the size and spawn count of the flying gold coin icons (heading to the bottom-left HUD gold icon on offline gold claim) to 120% of their current values.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/PenWorkoutRules.luau`
- `src/ReplicatedStorage/Shared/Rules/CurrencyFeedbackRules.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/IdleHudController.client.luau`
- `tests/unit/PenWorkoutRules.spec.luau`
- `tests/unit/GymExerciseRules.spec.luau`
- `tests/unit/CurrencyFeedbackRules.spec.luau`

### Out of Scope (Do NOT touch)
- Gym station 3D positions, `PenWorkoutDriver.luau` animations/props, or Roblox Studio prefabs (`PenWorkoutDriver` already queries `PenWorkoutRules.isEquipmentVisibleForStation`).
- Offline gold calculation formula, pile dumbbell count (`OfflineGoldPileRules`), or HUD gold punch curve.
- Cages tab placement or Tamed Storage GUI (handled in `TASK-325`).

## 3. Reference (Optional — KDS Reuse)
- N/A.

## 4. Specification & Data Contracts
- **1) Gym Lv.10 Pull-Up Bar ↔ Lv.15 Rear Barbell Swap (`PenWorkoutRules.luau`)**:
  - Update the two exported unlock constants:
    ```luau
    Rules.BARBELL_REAR_UNLOCK_PEN_LEVEL = 15
    Rules.PULL_UP_UNLOCK_PEN_LEVEL = 10
    ```
  - Station 19 (`Barbell`, bottom rear, `zFrac = 0.38`) now has `unlockPenLevel = 15` (`Rules.stationUnlockPenLevel(19) == 15`).
  - Station 20 (`PullUp`, back `PullUpBar`, `zFrac = 0.445`) now has `unlockPenLevel = 10` (`Rules.stationUnlockPenLevel(20) == 10`).
  - Verify `isEquipmentVisibleForStation` and `isStationSelectable` automatically honor the swapped levels:
    - At `penLevel = 9`: Station 20 (`PullUp`) is hidden & non-selectable; Station 19 (`Barbell`) is hidden & non-selectable.
    - At `penLevel = 10`: Station 20 (`PullUp`) is visible (`"PullUpBar"`) & selectable; Station 19 (`Barbell`) remains hidden & non-selectable until `penLevel = 15`.
    - At `penLevel = 15`: Station 19 (`Barbell`) is visible (`"Barbell"`) & selectable.

- **2) Offline Gold Flight Icon Size & Count = 120% (`CurrencyFeedbackRules.luau` & `IdleHudController.client.luau`)**:
  - Export icon base size constant in `CurrencyFeedbackRules.luau` (120% of previous `96` px -> `math.floor(96 * 1.2 + 0.5) = 115`):
    ```luau
    CurrencyFeedbackRules.COIN_FLIGHT_ICON_SIZE = 115
    ```
  - Scale all coin flight count constants in `CurrencyFeedbackRules.luau` to 120% (rounded to nearest integer):
    ```luau
    CurrencyFeedbackRules.MIN_COIN_FLIGHT_COUNT = 14 -- was 12 (12 * 1.2 = 14.4 -> 14)
    CurrencyFeedbackRules.MAX_COIN_FLIGHT_COUNT = 22 -- was 18 (18 * 1.2 = 21.6 -> 22)
    CurrencyFeedbackRules.REDUCED_VFX_COIN_COUNT = 6 -- was 5 (5 * 1.2 = 6)
    CurrencyFeedbackRules.PILE_MIN_COIN_FLIGHT_COUNT = 7 -- was 6 (6 * 1.2 = 7.2 -> 7)
    CurrencyFeedbackRules.PILE_MAX_COIN_FLIGHT_COUNT = 58 -- was 48 (48 * 1.2 = 57.6 -> 58)
    CurrencyFeedbackRules.REDUCED_VFX_MAX_COIN_COUNT = 12 -- was 10 (10 * 1.2 = 12)
    local REDUCED_VFX_MIN_COIN_COUNT = 4 -- was 3 (3 * 1.2 = 3.6 -> 4)
    ```
  - In `src/StarterPlayer/StarterPlayerScripts/Client/IdleHudController.client.luau` (`startOfflineGoldFlight`):
    - Replace hardcoded `img.Size = UDim2.fromOffset(96, 96)` with:
      ```luau
      local iconSize = CurrencyFeedbackRules.COIN_FLIGHT_ICON_SIZE
      img.Size = UDim2.fromOffset(iconSize, iconSize)
      ```
    - Keep `spec.startScale` / `spec.endScale` unchanged so effective rendered size is uniformly 120% across the entire flight trajectory.

- **Edge Cases**:
  1. `CurrencyFeedbackRules.computeCoinFlightSpecs` clamps `total` to `1..CurrencyFeedbackRules.PILE_MAX_COIN_FLIGHT_COUNT` (`58`), so all 58 icons are generated for a full pile.
  2. `CurrencyFeedbackRules.computeCoinFlightCount(0, false)` and `NaN` still return `0`.
  3. `PenWorkoutRules.isEquipmentVisibleForStation(19, 13, 15, 10)` returns `false, "None"` (even with floor 15 cleared, because rear Barbell requires Pen Level 15), and `PenWorkoutRules.isEquipmentVisibleForStation(20, 12, 0, 10)` returns `true, "PullUpBar"`.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `tests/unit/PenWorkoutRules.spec.luau` and `tests/unit/GymExerciseRules.spec.luau` verify Station 20 (`PullUpBar`) unlocks at Pen Level 10 and Station 19 (`Barbell`) unlocks at Pen Level 15.
- [ ] `tests/unit/CurrencyFeedbackRules.spec.luau` verifies `COIN_FLIGHT_ICON_SIZE == 115` and all updated 120% flight count bounds (`14..22`, `6`, `7..58`, `4..12`) plus monotonic pile scaling.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + Excel/Localization checks + all `lune` tests).
- [ ] Zero Roblox engine globals inside `Shared/Rules/`.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-326.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope. Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter PenWorkout -SkipContentCheck`, `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter GymExercise -SkipContentCheck`, and `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter CurrencyFeedback -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-326.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
