# TASK-224: Gym Terminology Localization, 15-Tier Facility Contracts, Cage Sell & Offline Gold Pile Pure Rules

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High`
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (1100/1100 PASS)
- **Pillar**: Idle / Infra

## 1. Goal (1-2 sentences)
Update player-facing localization from Pen/울타리 to Gym/헬스장, extend facility prefab/tier contracts to 15 tiers, and implement pure-Luau rules for Capture Cage selling (single + batch) and Offline Gold Dumbbell Pile scaling/layout.

## 2. Scope & Files
### Create / Modify
- `src/localization/WildHunter.csv` (replace player-facing Pen/울타리 → Gym/헬스장; add Cage Sell, Cage Lock, and Offline Gold Dumbbell claim toast keys)
- `src/ReplicatedStorage/Shared/Table/ConstDataSheet.xlsx` (add `CageSellGoldSec = 60`; run `scripts/sync-content.ps1`)
- `src/ReplicatedStorage/Shared/Rules/PenWorldRules.luau` (extend `PenFence_Lv1..15` and `Dummy_Lv1..15` tier cap from 10 to 15)
- `src/ReplicatedStorage/Shared/Rules/PrefabContractRules.luau` (extend manifest & resolvers to `PenFence_Lv1..15` and `TrainingDummy_Lv1..15`)
- `src/ReplicatedStorage/Shared/Rules/DismantleRules.luau` (add pure Capture Cage single & batch-by-max-grade sell functions + expected refund calculation)
- `src/ReplicatedStorage/Shared/Rules/OfflineGoldPileRules.luau` (NEW: pure module computing dumbbell count, tier scale, and deterministic stacked pile layout from `pendingOfflineGold`)
- `tests/unit/PenWorldRules.spec.luau`
- `tests/unit/PrefabContractRules.spec.luau`
- `tests/unit/DismantleRules.spec.luau`
- `tests/unit/OfflineGoldPileRules.spec.luau` (NEW)

### Out of Scope (Do NOT touch)
- Server adapters, client controllers, `DataConfig.luau`, `IdleSessionDomain.luau`, `PenModalView.luau`, `PenWorkoutRules.luau`, `BossCutsceneRules.luau` (handled by `TASK-225`~`TASK-228`).
- Internal DataStore/prefab identifier names (`PenFence_Lv*`, `penLevel`, `penEggs`, `EggDataSheet.xlsx`).
- Never hand-edit generated files (`WildHunter.rojo.csv`, `LocalizationKeys.luau`, `Shared/Table/*.txt`) — always run `scripts/sync-content.ps1`.

## 3. Reference
- `AGENTS.md` (Sibling Module Dual-Import pattern, Pure Logic Core rules, Capture Cage naming policy).

## 4. Specification & Data Contracts
- **Localization (`src/localization/WildHunter.csv`)**:
  - Replace player-facing English `Pen` → `Gym` and Korean `울타리` → `헬스장` across HUD, modal headers, inspector labels, upgrade boards, tooltips, and carry/storage messages (keep keys unchanged so no existing `LocalizationKeys.*` references break!).
  - Add new keys (EN + KO):
    - `Pen.Cages.Btn.Sell` (`Sell` / `판매`)
    - `Pen.Cages.Btn.SellGold` (`Sell (+{amount}G)` / `판매 (+{amount}G)`)
    - `Pen.Cages.Btn.BatchSell` (`Batch Sell` / `일괄 판매`)
    - `Pen.Cages.Popup.BatchTitle` (`BATCH SELL CAGES` / `케이지 일괄 판매`)
    - `Pen.Cages.Popup.BatchBody` (`Sell all unlocked cages in bag up to the selected grade for Gold?` / `선택한 등급 이하의 잠금 해제된 보관 케이지를 모두 판매하시겠습니까?`)
    - `Pen.Cages.Toast.Sold` (`Sold {count} cage(s) for +{amount} Gold!` / `케이지 {count}개 판매 (+{amount} 골드)`)
    - `Pen.Cages.Toast.Locked` (`Cage locked` / `케이지를 잠갔습니다`)
    - `Pen.Cages.Toast.Unlocked` (`Cage unlocked` / `케이지 잠금을 해제했습니다`)
    - `Pen.Cages.Err.LockedCage` (`Unlock this cage before selling.` / `잠긴 케이지는 판매할 수 없습니다.`)
    - `Pen.Cages.Err.NothingToSell` (`No unlocked cages available to sell.` / `판매할 수 있는 케이지가 없습니다.`)
    - `Carry.Btn.Sell` (`Sell (+{amount}G)` / `판매 (+{amount}G)`)
    - `Offline.Dumbbell.ToastClaimed` (`Collected +{amount} Offline Gold!` / `오프라인 골드 +{amount} 획득!`)
    - `Offline.Dumbbell.Overhead` (`OFFLINE GOLD\n+{amount}G` / `오프라인 골드\n+{amount}G`)
- **15-Tier Contracts (`PenWorldRules.luau`, `PrefabContractRules.luau`)**:
  - Support `PenFence_Lv1..15` and `TrainingDummy_Lv1..15` (`Dummy_Lv1..15` fallback chain from 15 down to 1).
  - Keep existing fallback behavior safe when a tier prefab is absent.
- **Cage Selling (`DismantleRules.luau`)**:
  ```luau
  export type CageSellConfig = {
      cageSellGoldSec: number, -- default 60 from ConstDataSheet CageSellGoldSec
      grades: { [number]: { penGoldMult: number } },
      monsters: { [number]: { penGoldPerSec: number } },
      eggs: {
          [number]: {
              gradeId: number?,
              monsterWeights: { { id: number, weight: number } },
          },
      },
  }
  export type CageSellResult = {
      remainingCages: { any },
      soldUids: { string },
      goldGained: number,
      skippedCount: number,
  }
  function DismantleRules.computeCageSellGold(eggId: number, rolledGradeId: number?, config: CageSellConfig): number
  function DismantleRules.sellCages(cageInventory: { any }, targetUids: { string }, config: CageSellConfig): (boolean, CageSellResult, string?)
  function DismantleRules.sellCagesByMaxGrade(cageInventory: { any }, maxGradeId: number, config: CageSellConfig): (boolean, CageSellResult, string?)
  ```
  - **Formula**: Expected base monster gold/sec = weighted average of `monsters[entry.id].penGoldPerSec` across `egg.monsterWeights`. Visual/resolved grade = `rolledGradeId` if valid `1..5` else `egg.gradeId` else `1`. Refund = `BigNumberRules.clamp(expectedGoldPerSec * grades[gradeId].penGoldMult * config.cageSellGoldSec)`.
  - **Edge cases**: Locked cages (`cage.locked == true`) are skipped and never sold; duplicate UIDs counted once; NaN/Inf/invalid configs fail cleanly; caller arrays are never mutated.
- **Offline Gold Dumbbell Pile (`OfflineGoldPileRules.luau`)**:
  ```luau
  export type DumbbellPlacement = {
      index: number,
      x: number,
      y: number,
      z: number,
      yawRad: number,
      tiltRad: number,
      scale: number,
  }
  export type PileSpec = {
      visible: boolean,
      dumbbellCount: number, -- 0 when pendingGold <= 0, 1..15 scaled by log10(pendingGold) or goldPerSec duration
      pickupRadius: number, -- default 5.5 studs
      placements: { DumbbellPlacement },
  }
  function OfflineGoldPileRules.computePile(pendingGold: number, goldPerSec: number?): PileSpec
  ```
  - **Edge cases**: `pendingGold <= 0`, NaN, Inf → `visible = false, dumbbellCount = 0, placements = {}`. Deterministic spiral/pyramid stacking (layer 1 base ring, layer 2 mid, layer 3 top) up to 15 dumbbells; handles huge numbers up to `1e250` safely using `math.log10`.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] Unit tests cover 15-tier resolution/manifest, cage sell single/batch/locked/edge cases, and offline gold pile `0`, small, medium, huge (`1e200`), and NaN/Inf values.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1` updates `.txt` and `LocalizationKeys.luau` cleanly.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content + `lune`).
- [ ] Zero Roblox engine globals inside `Shared/Rules/`.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-224.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope. Do NOT hand-edit generated files (run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1` after editing WildHunter.csv / ConstDataSheet.xlsx).
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter <keyword> -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-224.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
