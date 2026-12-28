# TASK-206: HP-Milestone Boss Signature Budget (2–3 Casts/Fight) & Unified Reservation Queue

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High`
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (1087/1087 tests passing)
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Stop dungeon bosses from spamming signature mechanics back-to-back by introducing a deterministic, encounter-scoped HP-milestone signature budget (2–3 signature casts per encounter across Tutorial and B1F–B15F), excluding signature codes from neutral weighted rolls, and unifying B3F Wolf's existing `P047` reservation into one clean pure-Luau system.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/BossSignatureBudgetRules.luau` *(new 100% pure Luau module)*
- `src/ReplicatedStorage/Shared/Rules/BossCombatFSM.luau` *(add optional `excludedPatternCodes: { [string]: boolean }?` to `PatternSelectContext` and honor it in `collectStrictEligible` / `choosePattern` / `hasEligiblePattern`)*
- `src/ServerScriptService/Server/Domain/DungeonRuntimeDomain.luau` *(integrate `BossSignatureBudgetRules` into `FloorRuntimeState`, replace ad-hoc `p047Triggered70`/`p047Triggered35`/`pendingP047WaveCount` with unified signature budget state, enforce >=1 neutral exchange between signatures, suppress new reservations below `<= 0.10` HP, consume on telegraph start, clear on encounter reset/respawn)*
- `tests/unit/BossSignatureBudgetRules.spec.luau` *(new unit test suite)*
- `tests/unit/BossCombatFSM.spec.luau` & `tests/unit/DungeonRuntimeDomain.spec.luau` *(extend tests for excluded signature rolls, B2F 3-cast cap, B3F `P047` regression, multi-threshold burst skip, near-death cutoff, and encounter reset)*

### Out of Scope (Do NOT touch)
- Do NOT edit `BossMultiStageRules.luau` burst counts/timings or `BossPatternDataSheet.xlsx` (`TASK-207`).
- Do NOT touch `CombatCcRules.luau` or client controllers (`TASK-205`).
- Do NOT touch `BossPoseRules.luau` or boss animation clips (`TASK-208` / `TASK-209`).

## 3. Reference
- `docs/COMBAT_IMPROVEMENT_REVIEW.md` (§3 보스마다 핵심 기술을 합쳐 2~3회로 제한하는 안, Antigravity 검토표)
- `src/ServerScriptService/Server/Domain/DungeonRuntimeDomain.luau` (`pendingP047WaveCount`, `trySelectOrApproach`, `resetEncounterBoss`)

## 4. Specification & Data Contracts
- **Sibling Module Dual-Import**: If any pure module requires another pure module, always use:
  ```luau
  local loadModule = require :: any
  local Sibling = if script then require((script.Parent :: any).Sibling) else loadModule("./Sibling")
  ```
- **Pure `BossSignatureBudgetRules.luau` Types & API**:
  ```luau
  export type SignatureSlot = {
      slotIndex: number,
      patternCode: string,
      triggerOnStart: boolean?, -- true only for opening cast (e.g. B2F Fox P002)
      hpThreshold: number?, -- in (0, 1); fires once when prevHpRatio > hpThreshold >= curHpRatio
      waveCount: number?, -- optional override (e.g. B3F P047: 70% -> 1 wave, 35% -> 3 waves)
  }

  export type SignatureBudgetState = {
      monsterId: number,
      triggeredSlots: { [number]: boolean },
      pendingSlot: SignatureSlot?,
      consumedCount: number,
      needsNeutralExchange: boolean, -- true right after a signature cast until >=1 neutral pattern completes
      encounterStarted: boolean,
  }

  BossSignatureBudgetRules.NEAR_DEATH_SUPPRESS_HP_RATIO = 0.10

  function BossSignatureBudgetRules.getSchedule(monsterId: number): { SignatureSlot }
  function BossSignatureBudgetRules.getSignatureCodeSet(monsterId: number): { [string]: boolean }
  function BossSignatureBudgetRules.createInitial(monsterId: number): SignatureBudgetState
  function BossSignatureBudgetRules.onEncounterStart(state: SignatureBudgetState): SignatureBudgetState
  function BossSignatureBudgetRules.onHpRatioChanged(
      state: SignatureBudgetState,
      prevHpRatio: number,
      curHpRatio: number
  ): SignatureBudgetState
  function BossSignatureBudgetRules.peekReadySlot(
      state: SignatureBudgetState,
      curHpRatio: number
  ): SignatureSlot?
  function BossSignatureBudgetRules.markSlotConsumed(
      state: SignatureBudgetState,
      slotIndex: number
  ): SignatureBudgetState
  function BossSignatureBudgetRules.markNeutralExchangeStarted(state: SignatureBudgetState): SignatureBudgetState
  function BossSignatureBudgetRules.reset(monsterId: number): SignatureBudgetState
  ```
- **Default 16-Boss Schedules (`monsterId` 100..115 — matching `COMBAT_IMPROVEMENT_REVIEW.md §3`)**:
  - `100` (Tutorial Buff Chick): `0.80 P045` → `0.50 P041` → `0.25 P010` (3)
  - `101` (B1F Rabbit): `0.75 P001_RingDonut` → `0.35 P001_Cross` (2)
  - `102` (B2F Fox): `start P002` → `0.65 P015` → `0.30 P002` (3)
  - `103` (B3F Wolf): `0.85 P036` → `0.70 P047(waveCount=1)` → `0.35 P047(waveCount=3)` (3)
  - `104` (B4F Boar): `0.75 P023` → `0.35 P030` (2)
  - `105` (B5F Crocodile): `0.75 P042` → `0.45 P051` (2)
  - `106` (B6F Gorilla): `0.75 P056` → `0.35 P048` (2)
  - `107` (B7F Bull): `0.75 P058` → `0.35 P055` (2)
  - `108` (B8F Tiger): `0.75 P046` → `0.35 P059` (2)
  - `109` (B9F Lion): `0.75 P044` → `0.35 P054` (2)
  - `110` (B10F Rhino): `0.75 P062` → `0.35 P038` (2)
  - `111` (B11F Inferno Bear): `0.75 P028` → `0.35 P032` (2)
  - `112` (B12F Magma Dragon): `0.80 P034` → `0.55 P008` → `0.30 P014` (3)
  - `113` (B13F Polar Bear): `0.80 P022` → `0.40 P031` (2)
  - `114` (B14F Mammoth): `0.75 P006` → `0.20 P025` (2)
  - `115` (B15F Pomeranian): `0.80 P061` → `0.55 P061` → `0.30 P035` (3)
  - Unknown `monsterId` -> returns `{}` (fully backward-compatible for synthetic test monsters!).
- **Rules & Edge Cases**:
  1. **Neutral Exclusion**: Any pattern code in `getSignatureCodeSet(monsterId)` is passed via `excludedPatternCodes` to `BossCombatFSM.choosePattern` and `hasEligiblePattern`, so signature patterns NEVER roll randomly during neutral combat and NEVER trigger premature `Approach` exit for non-queued signatures.
  2. **One-Shot per Encounter**: Triggering a slot marks `triggeredSlots[slotIndex] = true`. Target swap, player mid-join, or HP rescaling up-and-down NEVER re-opens an already triggered slot. Only full encounter reset / respawn clears `SignatureBudgetState`.
  3. **Multi-Threshold Collapse**: If burst damage crosses multiple thresholds at once (e.g., B2F Fox drops from `0.72` to `0.24`), mark ALL crossed slots as triggered, and keep ONLY the **lowest HP threshold** slot (`0.30 P002`) in `pendingSlot`.
  4. **Near-Death Suppression**: `peekReadySlot(state, curHpRatio)` returns `nil` when `curHpRatio <= NEAR_DEATH_SUPPRESS_HP_RATIO (0.10)` or `curHpRatio <= 0` so finishing blows are never interrupted by a late signature chase. Never add HP locks or forced invulnerability.
  5. **Neutral Exchange Guarantee**: After `markSlotConsumed`, `needsNeutralExchange = true` prevents back-to-back signature casts until at least 1 neutral pattern (`P065` / `P066_LeapSlam` / non-signature) starts (`markNeutralExchangeStarted`). Exception: if boss is dead or encounter resets, pending slot is discarded.
  6. **Consumption on Telegraph Start**: Consume (`markSlotConsumed`) only when a valid target exists and `PatternStarted` actually fires. If no valid target exists yet, keep `pendingSlot` queued without consuming. If player interrupts/staggers the boss AFTER telegraph starts, the cast stays consumed (player earned the interrupt).
  7. **NaN/Inf Guard**: Non-finite `prevHpRatio` or `curHpRatio` returns unchanged state without crashing.
  8. **B3F `P047` Compatibility**: When a `P047` slot fires with `waveCount`, emit `p047WaveCount = slot.waveCount` on `PatternStarted` exactly as before, and ensure `P047` never rolls from neutral weighted selection.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/BossSignatureBudgetRules.spec.luau` tests all 16 boss schedules, start-slot consumption, single threshold crossing, multi-threshold collapse (72%→24%), HP heal/re-drop non-retrigger, `<= 10%` near-death suppression, neutral exchange gate, reset clearing, unknown monsterId fallback, and NaN/Inf inputs.
- [x] `tests/unit/BossCombatFSM.spec.luau` verifies `excludedPatternCodes` filters out signature codes in `choosePattern` and `hasEligiblePattern`.
- [x] `tests/unit/DungeonRuntimeDomain.spec.luau` verifies B2F Fox fires at most 3 signature casts in a full encounter (zero consecutive signature casts) and B3F Wolf `P047` fires 1 wave at 70% and 3 waves at 35% with zero neutral re-rolls.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content check + all `lune` tests).
- [x] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-206.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope. Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter BossSignatureBudget -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-206.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
