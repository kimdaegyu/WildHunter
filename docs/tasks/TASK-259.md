# TASK-259: B2 Fox Sprint Charge & 3-Hit Overhead Slam Routing + B5 P042 Persistent Poison Pool Visual & Duration Polish

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High` *(pure clip routing rules, poison pool duration constant, client 3D pool visual polish, and unit tests)*
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (Boss 270/270, full verification 1236/1236 across 125 files, exit 0)
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Update B2F Fox (`102`) clip routing so `P002` uses the new `Boss_Common_Charge_Sprint_Loop` sprint-charge clip and `P015` swings a crisp one-hand overhead slam (`Boss_Common_Slam_Overhead_L`) in sync with each of its 3 ground bursts, and upgrade B5F Crocodile `P042` poison pools so every spawned pool remains clearly visible and active until the boss encounter ends.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/BossPoseRules.luau` *(update `mid == 102` `P002` Active routing to `Boss_Common_Charge_Sprint_Loop` with `Boss_Common_Charge_Tackle` / `Boss_Common_Chase_Loop` fallbacks; update `mid == 102` `P015` Telegraph/Active routing to `Boss_Common_Slam_Overhead_L` with `Boss_Common_HeavySlam` fallback so each ground burst stage slams once cleanly)*
- `src/ReplicatedStorage/Shared/Rules/BossGimmickRules.luau` *(increase `P042_POISON_DURATION_SEC` from `300.0` to `600.0` so pools outlast any encounter duration and only clear on boss death/reset)*
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/BossTelegraphController.luau` *(upgrade `ResidualPool3D` for `P042` from a half-buried `Glass` `Ball` sphere to a crisp flat glowing toxic pool `Cylinder` seated cleanly on `floorY + 0.14` with bubbling green rim/particles so multiple persistent pools stay unmistakably visible until encounter end)*
- `tests/unit/BossPoseRules.spec.luau`, `tests/unit/BossPoseAndFeel.spec.luau`, `tests/unit/BossGimmickRules.spec.luau` *(update B2 `P002`/`P015` routing assertions and verify `P042_POISON_DURATION_SEC >= 600`)*

### Out of Scope (Do NOT touch)
- Do NOT touch `DungeonRuntimeAdapter.luau` movement/charge-alignment/poison-eviction fixes or `KNOCKDOWN_BASE_CLIP` (already fixed by Antigravity).
- Do NOT modify `Boss.model.json`, `.fbx` files, `BossClipTimingConfig.luau`, or `.xlsx` tables (`TASK-260` belongs to Codex).
- Do NOT disable general melee ground telegraphs (`TASK-255` stays enabled).

## 3. Specification & Data Contracts

### 3.1 B2F Fox (`102`) `P002` & `P015` Routing (`BossPoseRules.luau`)
- **`P002` (`mid == 102`)**:
  - `Telegraph`: `"Boss_Common_Charge_Windup_Loop"`, fallbacks `{ "Boss_Common_Charge_Sprint_Loop", "Boss_Common_Chase_Loop" }`
  - `Active`: `"Boss_Common_Charge_Sprint_Loop"`, fallbacks `{ "Boss_Common_Charge_Tackle", "Boss_Common_Chase_Loop", "Boss_102_P002_Charge" }`
  - `Recovery`: preserve existing `isExhausted -> Boss_Common_Exhausted_Tired`, `tailBroken -> Boss_102_P002_TailBrokenStumble`, else `Boss_Common_Brake`.
- **`P015` (`mid == 102`)**:
  - `Telegraph` & `Active`: `"Boss_Common_Slam_Overhead_L"`, fallbacks `{ "Boss_Common_HeavySlam", "Boss_102_P015_BurstCast", "Boss_AshWyvern_AshRoarSlam_01" }`.
  - `Recovery`: `"Boss_Common_Brake"`, fallbacks `{ "Boss_AshWyvern_Idle" }`.
  - Because `BossPoseRules.shouldRestartClipPerStage("P015") == true`, each of the ground eruption stages replays `Boss_Common_Slam_Overhead_L` cleanly once in sync with the burst.

### 3.2 B5F Crocodile `P042` Persistent Poison Pools (`BossGimmickRules.luau` + `BossTelegraphController.luau`)
- `BossGimmickRules.P042_POISON_DURATION_SEC = 600.0` (note: `DungeonRuntimeAdapter` already keeps all spawned `P042` pools without evicting previous ones until boss death/reset).
- In `BossTelegraphController.luau` (`mode == "ResidualPool3D"`):
  - Replace `local base = orb(primary, 0.28)` (`PartType.Ball`, `Glass`) with a grounded flat `PartType.Cylinder` disc (`Size = Vector3.new(0.24, radius * 2, radius * 2)`, `CFrame = cf * CFrame.new(0, 0.14, 0) * CFrame.Angles(0, 0, math.pi / 2)`):
    - For `P042`: vibrant toxic green `Enum.Material.Neon` / `ForceField` layered disc (`Transparency = 0.42`) + bright lime outer rim ring (`Transparency = 0.22`) + rising toxic bubbles (`grit`) so every pool stays clearly readable against the B5 floor for the entire fight.
    - For `P002_Magma`: `Enum.Material.CrackedLava` flat disc (`Transparency = 0.20`) with ember bubbles.
  - Ensure all created parts live inside `folder` so `destroyRecord` / `clearAll` destroys 100% of them on boss death/reset (zero leaks).

## 4. Acceptance Criteria (Automated Tests Only)
- [ ] `tests/unit/BossPoseRules.spec.luau` verifies `mid == 102` `P002` Active returns `"Boss_Common_Charge_Sprint_Loop"` (with `"Boss_Common_Charge_Tackle"` fallback) and `P015` Telegraph/Active returns `"Boss_Common_Slam_Overhead_L"`.
- [ ] `tests/unit/BossGimmickRules.spec.luau` verifies `BossGimmickRules.P042_POISON_DURATION_SEC >= 600`.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + Excel/Localization checks + all `lune` tests).
- [ ] Zero Roblox engine globals inside `Shared/Rules/`.

## 5. Handoff Prompt (Copy & Paste into Cursor)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-259.md and implement strictly within its Scope & Files and Specification.
Do NOT modify anything listed under Out of Scope (no edits to DungeonRuntimeAdapter.luau, Boss.model.json, BossClipTimingConfig.luau, or .xlsx files).
Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Boss -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-259.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
