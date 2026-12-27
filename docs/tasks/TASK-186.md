# TASK-186: Boss Pattern Logic, Damage Reduction/Reflect Outline, ArenaCenter Leap & P032/P062/P035 Fixes

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High`
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (verify.ps1 exit 0; 1006/1006 tests, 108 files)
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Fix server-side boss pattern gameplay bugs and visual state indicators across B6–B15: passive damage reduction (`B7`/`B13`) and reflect shield (`B8`) outline highlights, `B8` reflect duration & cooldown guard, `B10` 12-slice pizza, `B11` tether tick & 3-way return telegraph, `B15` beam 10% MaxHP tick, and `ArenaCenter` jump-to-center cast entry.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/BossGimmickRules.luau`
- `src/ReplicatedStorage/Shared/Rules/BossMultiStageRules.luau`
- `src/ServerScriptService/Server/Domain/DungeonRuntimeDomain.luau`
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`
- `tests/unit/BossGimmickRules.spec.luau`
- `tests/unit/BossMultiStageRules.spec.luau`
- `tests/unit/DungeonRuntimeDomain.spec.luau` (update or add P046 reflect cooldown assertions)

### Out of Scope (Do NOT touch)
- Client scripts (`BossTelegraphController.luau`, `CombatController.client.luau`, `DungeonHudController.client.luau`) — handled in `TASK-187` and `TASK-188`.
- BillboardGui text removal (`CoverRockHud`, `BossNameplate`, etc.) — handled in `TASK-188`.
- DataStore schemas, localization CSVs, Excel sheets, or `ServerStorage.Prefabs`.

## 3. Reference (Optional — KDS Reuse)
- N/A (all changes are direct fixes to existing WildHunter boss modules).

## 4. Specification & Data Contracts

### A. B7 & B13 Passive Damage Reduction Fix + Boss Outline Highlight (User items #5, #14)
1. **Root cause bug in `DungeonRuntimeAdapter.luau` (`Present.stepPlan`)**:
   - Currently checks `runtime.floorNumber == 7` and `runtime.floorNumber == 13`, but `DungeonRuntimeDomain.FloorRuntimeState` stores the floor in `runtime.floor` (`runtime.floorNumber` is `nil`, so B7 90% and B13 50% passive reduction NEVER applied).
   - Fix both checks to use `runtime.floor == 7` and `runtime.floor == 13`.
2. **Replace ForceField ball aura with Boss `Highlight` outline**:
   - In `Present.ensureDamageReductionAura(visual, ratio)` and `Present.clearDamageReductionAura(visual)`:
     - Remove the `BossDamageReductionAura` `Part` (`Enum.PartType.Ball` / `ForceField`) completely.
     - Instead, attach/update a `Highlight` named `"BossDamageReductionHighlight"` parented to `visual.bossModel` (`Adornee = visual.bossModel`, `DepthMode = Enum.HighlightDepthMode.Occluded`, `FillTransparency = 0.82`, `OutlineTransparency = 0.0`).
     - Color: B7 (`ratio >= 0.8`) → golden-amber (`FillColor = Color3.fromRGB(250, 204, 21)`, `OutlineColor = Color3.fromRGB(254, 240, 138)`); B13 (`ratio < 0.8`) → frost-blue (`FillColor = Color3.fromRGB(56, 189, 248)`, `OutlineColor = Color3.fromRGB(186, 230, 253)`).
     - Keep `visual.bossModel:SetAttribute("BossDamageReduction", ratio)` (and `0` on clear).
     - On `clearDamageReductionAura`, destroy `"BossDamageReductionHighlight"` if present.

### B. B8 Reflect Shield Outline, 50% Duration, and 3s Post-Removal Cooldown Guard (User items #6, #7)
1. **50% duration**:
   - In `BossGimmickRules.luau`: change `BossGimmickRules.P046_REFLECT_DURATION_SEC` from `8.0` to `4.0`.
   - Add `BossGimmickRules.P046_POST_REFLECT_COOLDOWN_SEC = 3.0`.
2. **Prevent `P046` re-cast while reflect is active or within 3s after removal**:
   - Track `reflectCooldownUntil: number` on `DungeonRuntimeDomain.FloorRuntimeState` (initialized `0`, reset to `0` on encounter reset/boss respawn, preserved in `copyFloorState`).
   - In `DungeonRuntimeDomain.luau` pattern selection (when filtering/choosing eligible patterns): if `pattern.patternCode == "P046"`, block selection whenever `boss.reflectActive == true` OR `now < nextFloor.reflectCooldownUntil`.
   - When `P046` is selected in `DungeonRuntimeDomain` or when reflect ends in `DungeonRuntimeAdapter.luau` (`Present.stepPlan`), ensure `runtime.reflectCooldownUntil = math.max(runtime.reflectCooldownUntil, now + BossGimmickRules.P046_POST_REFLECT_COOLDOWN_SEC)` (using domain clock `os.clock()` / `now` consistently with `patternCooldownUntil`). Note: check which clock `DungeonRuntimeDomain.stepFloor` receives (`os.clock()` vs `Workspace:GetServerTimeNow()`) and use that exact clock for `reflectCooldownUntil`!
3. **Replace static `BossReflectShield` ball with Boss `Highlight` outline**:
   - In `Present.ensureReflectShield(visual)` and `Present.clearReflectShield(visual)`:
     - Remove the `BossReflectShield` `Part` (`Enum.PartType.Ball` / `ForceField`) completely.
     - Attach/update a `Highlight` named `"BossReflectHighlight"` parented to `visual.bossModel` (`Adornee = visual.bossModel`, `DepthMode = Enum.HighlightDepthMode.Occluded`, `FillColor = Color3.fromRGB(224, 242, 254)`, `FillTransparency = 0.72`, `OutlineColor = Color3.fromRGB(255, 255, 255)`, `OutlineTransparency = 0.0`).
     - Set `visual.bossModel:SetAttribute("BossReflectActive", true)` on ensure and `false` on clear.
     - On `clearReflectShield` (and on boss death/stun/knockdown/reset), destroy `"BossReflectHighlight"`.

### C. ArenaCenter Casts: Boss Jumps to Arena Center Before Pattern Starts (User item #4)
1. **Trigger condition**:
   - Whenever a multi-stage `CastPlan` is started in `DungeonRuntimeAdapter.luau` (where `visual.activePlan = plan` is set) and ANY stage in `plan.stages` has `stage.originRef == "ArenaCenter"` (e.g., B6 `P056`, B4 `P030`, B12 `P008`/`P014`, B15 `P061`, etc.):
   - If the boss's horizontal distance from `(center.x, center.z)` is `> 2.0` studs:
     - Trigger a smooth jump arc using the existing `visual.leapStartX/Z`, `visual.leapTargetX/Z`, `visual.leapArcStartAt`, `visual.leapArcEndAt`, `visual.leapPeakHeight` fields:
       - `leapDuration = 0.45` sec, `leapPeakHeight = 14.0` studs.
       - `visual.leapStartX = visual.bossX`, `visual.leapStartZ = visual.bossZ`.
       - `visual.leapTargetX = center.x`, `visual.leapTargetZ = center.z`.
       - `visual.leapArcStartAt = now`, `visual.leapArcEndAt = now + leapDuration`.
       - Update `visual.bossX = center.x`, `visual.bossZ = center.z` (or set on landing when `now >= leapArcEndAt`) so the boss lands cleanly at arena center.
     - **Important**: Shift all `plan.stages` timestamps (`startServerTime`, `lockAtServerTime`, `hitStartServerTime`, `hitEndServerTime`, and any `spawnsHazardSpec` `startTime`/`hitStartTime`/`expiresAt`) and `plan.endServerTime` forward by `leapDuration` (and update `BossCombatFSM` active pattern remaining duration if needed) so the telegraph/pattern visibly starts right as the boss lands in the center!
     - Ensure if the boss is already at center (`dist <= 2.0`), no unnecessary leap delay is added.

### D. B10 Pizza Pattern 6 Slices -> 12 Slices (User item #9)
- In `BossMultiStageRules.luau`:
  - Update `P062_SAFE_V_MASK` from 6 slices (`[1]=false, [2..6]=true`) to **12 slices** keeping the exact same 60-degree safe V wedge (`[1]=false, [2]=false, [3..12]=true`).
  - In `buildP062`, set `sliceCount = 12` and populate `activeMask` for indices `1..12` from `P062_SAFE_V_MASK`.
  - Update any existing `BossMultiStageRules.spec.luau` assertions expecting `sliceCount == 6` for `P062`.

### E. B11 Boss Tether Tick 10% -> 3% & Return 3-Way Telegraph Fix (User item #10)
1. **Tether tick damage**:
   - In `BossGimmickRules.luau`: change `BossGimmickRules.P028_TICK_MAX_HP_RATIO` from `0.10` to `0.03`.
2. **Return 3-way telegraph bug (`P032`)**:
   - Root cause in `DungeonRuntimeAdapter.luau` (`Present.stepPlan`, delayed stage spawn loop around line 6739):
     - When `bp.stage` (`stageId` 4, 5, 6) spawns at `retStart`, it unconditionally calls `Present.stageAim(visual, targetUserId, bp.stage.dirX, bp.stage.dirZ)`, overwriting all 3 angled directions (`-60°`, `0°`, `+60°`) to the single boss-to-target vector!
   - Fix: In that delayed stage spawn block, preserve `bp.stage.dirX, bp.stage.dirZ` (skip `Present.stageAim`) when `bp.stage.patternCode == "P032"` or `(bp.stage.patternCode == "P062" and bp.stageId == 2)` — matching the existing guard in `Present.aimPlanStage`.

### F. B15 Beam Tick Damage = 10% MaxHP (User item #16)
- In `BossMultiStageRules.luau` (`buildP035`):
  - Set Stage 1 (`P035_Beam`) `damageRatio = 0.10` (was `0.20`) and `damage = 0` on both `stage1` blueprint and `beamHazard` so `MaxHpRatio` is not overridden by `math.max(damage, MaxHealth * ratio)` in `Present.applyPhase2Hit`.
  - Also verify in `DungeonRuntimeAdapter.luau` (`Present.applyPhase2Hit`) that when `damageMode == "MaxHpRatio"`, if `impact.exactMaxHpRatio == true` or `impact.damage <= 0`, `damage = humanoid.MaxHealth * ratio` cleanly.

### Edge Cases
- `runtime.floor` nil/tutorial check: tutorial floors (`runtime.isTutorial == true`) must never get B7/B13 passive damage reduction.
- Boss stun/knockdown/death must clean up `BossReflectHighlight` and `BossDamageReductionHighlight`.
- `P046` cooldown guard must handle NaN/negative clocks safely and reset cleanly on encounter reset.
- `P032` return 3-way stages must keep their distinct `-60° / 0° / +60°` angles even if the boss rotates between outbound and return waves.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `BossGimmickRules.spec.luau` verifies `P046_REFLECT_DURATION_SEC == 4.0`, `P046_POST_REFLECT_COOLDOWN_SEC == 3.0`, and `P028_TICK_MAX_HP_RATIO == 0.03`.
- [ ] `BossMultiStageRules.spec.luau` verifies `P062` stage 2 has `sliceCount == 12` with 2 safe slices (`[1]=false, [2]=false`) and 10 active slices, and `P035` stage 1 has `damageMode == "MaxHpRatio"`, `damageRatio == 0.10`, `damage == 0`.
- [ ] `DungeonRuntimeDomain.spec.luau` verifies `P046` cannot be selected while `reflectActive == true` or within 3s after reflect ends (`now < reflectCooldownUntil`), and can be selected once `now >= reflectCooldownUntil`.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + `lune`).
- [ ] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-186.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope. Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Boss -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-186.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
