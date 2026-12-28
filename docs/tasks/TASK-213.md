# TASK-213: Republish TASK-209 Boss Animations (17 Clips) With `AnimationRigData` (`HasARD = true`)

- **Owner**: Codex (`GPT-6.3 Astra`)
- **Recommended Model**: Codex `GPT-6.3 Astra` *(per `AGENTS.md`: 3D animation publishing, `AnimationRigData` retargeting, and `Boss.model.json` updates)*
- **Fallback Escalation**: Coordinate with Antigravity (`Gemini Neon`) if runtime pose/grounding rules need adjustment after `HasARD = true` playback.
- **Status**: BLOCKED — Published and registered 17/17 clips and 7 mirrors. Cloud readback matched 1,420 keyframes and 52 markers with ARD and zero root XZ drift. Both rigs animated and Knockdown_Loop reached localUp.Y ≈ 0, but 120 Hz skinning estimates at prefab scale put head vertices below the floor (Stage2 −0.81, Stage5 −2.08 studs) with current grounding. Requires separate grounding review. verify.ps1 passed 1093/1093 across 115 files.
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Republish all 17 boss animations authored in `TASK-209` (14 `Boss_Common_*` + 3 `Boss_102_*`) WITH `AnimationRigData` (`HasARD = true`) so skinned `HumanoidRigDescription` bosses animate natively in both Studio and Live servers (eliminating T-Pose/frozen bosses when `LocalMonsterKFS` is absent), and update their `AnimationId`s (plus shared legacy parent slots) in `src/ReplicatedStorage/Animations/Boss.model.json`.

## 2. Scope & Files
### Modify
- `src/ReplicatedStorage/Animations/Boss.model.json` *(update published `rbxassetid://...` IDs for all 17 clips and their shared legacy parent slots: `Boss_AshWyvern_Walk`, `Boss_AshWyvern_ClawSwipe_01`, `Boss_AshWyvern_AshRoarSlam_01`, `Boss_AshWyvern_HitFlinch`, `Boss_AshWyvern_PartBreak`, `Boss_AshWyvern_Stun_Loop`, `Boss_AshWyvern_Knockdown_Loop`)*

### Out of Scope (Do NOT touch)
- Do NOT modify pure server combat rules (`BossCombatFSM.luau`, `BossMultiStageRules.luau`, `BossSignatureBudgetRules.luau`, `BossPoseRules.luau`, `DungeonRuntimeDomain.luau`, `DungeonRuntimeAdapter.luau`, `AnimationDriver.luau`, `RigRetargetRules.luau`).
- Do NOT modify the 6 `Boss_Common_Basic_*` clips from `TASK-211` (already confirmed `HasARD = true`).
- Do NOT remove `"$ignoreUnknownInstances": true` in `default.project.json` or remap `ServerStorage.Prefabs`.

## 3. Reference
- `docs/ASSET_SPEC.md` *(§1 Boss Rig Standard — `HumanoidRigDescription` + `HasARD = true` publish rule, §2 Keyframe Markers)*
- `docs/tasks/TASK-209.md` *(original 17-clip inventory and marker contract)*
- `docs/tasks/TASK-211.md` *(reference `HasARD = true` publish & Studio readback verification pattern)*
- `src/ReplicatedStorage/Animations/Boss.model.json` *(target registry)*
- `ReplicatedStorage.LocalMonsterKFS` in Studio *(source `KeyframeSequence`s for all 17 clips — verified present in Edit DataModel)*

## 4. Target Clip Inventory (17 Clips to Republish with `HasARD = true`)
All 17 clips are currently `HasARD = false` in Roblox Cloud (verified via `InsertService:LoadAsset`). Preserve all existing keyframes, durations, loop flags, zero root XZ drift, and Keyframe Markers from `ReplicatedStorage.LocalMonsterKFS` (or the published source), attach valid R15 `AnimationRigData` (`HasARD = true`, matching `Boss_Gym_Intro_Flex` / `Boss_Common_Basic_*`), republish, and update `Boss.model.json`.

| # | Clip Name | Shared Legacy Parent Slot in `Boss.model.json` | Current `HasARD` |
|---|---|---|---|
| 1 | `Boss_Common_Chase_Loop` | `Boss_AshWyvern_Walk` (mirror ID) | `false` → **`true`** |
| 2 | `Boss_Common_Brake` | — | `false` → **`true`** |
| 3 | `Boss_Common_Swipe_Left` | `Boss_AshWyvern_ClawSwipe_01` (mirror ID) | `false` → **`true`** |
| 4 | `Boss_Common_Swipe_Right` | — | `false` → **`true`** |
| 5 | `Boss_Common_HeavySlam` | `Boss_AshWyvern_AshRoarSlam_01` (mirror ID) | `false` → **`true`** |
| 6 | `Boss_Common_LeapSlam` | — | `false` → **`true`** |
| 7 | `Boss_Common_HitFlinch` | `Boss_AshWyvern_HitFlinch` (mirror ID) | `false` → **`true`** |
| 8 | `Boss_Common_PartBreak` | `Boss_AshWyvern_PartBreak` (mirror ID) | `false` → **`true`** |
| 9 | `Boss_Common_Stun_Enter` | — | `false` → **`true`** |
| 10 | `Boss_Common_Stun_Loop` | `Boss_AshWyvern_Stun_Loop` (mirror ID) | `false` → **`true`** |
| 11 | `Boss_Common_Stun_Exit` | — | `false` → **`true`** |
| 12 | `Boss_Common_Knockdown_Enter` | — | `false` → **`true`** |
| 13 | `Boss_Common_Knockdown_Loop` | `Boss_AshWyvern_Knockdown_Loop` (mirror ID) | `false` → **`true`** |
| 14 | `Boss_Common_Knockdown_Exit` | — | `false` → **`true`** |
| 15 | `Boss_102_P002_Charge` | — | `false` → **`true`** |
| 16 | `Boss_102_P002_TailBrokenStumble` | — | `false` → **`true`** |
| 17 | `Boss_102_P015_BurstCast` | — | `false` → **`true`** |

### Grounding & Knockdown Contract Note
- `Boss_Common_Knockdown_Enter` / `_Loop` / `_Exit` tilt `LowerTorso` (~`-90°`) so the boss lies cleanly on `Y = 0` without double-rotation (`DungeonRuntimeAdapter` automatically disables procedural `+90°` root pitch as soon as `isAnimationTorsoCollapsed` detects the native bone tilt).
- Also ensure `LocalMonsterKFS` copies (if kept in Studio) do NOT shadow the newly published `HasARD = true` cloud clips with `HasARD = false` versions (either attach `AnimationRigData` to the `LocalMonsterKFS` copies too, or remove stale `HasARD = false` duplicates for these 17 clips if appropriate).

## 5. Acceptance Criteria
### Automated Gate
- [ ] All 17 republished AssetIds load cleanly via `InsertService:LoadAsset` with **`HasARD = true`** (`KeyframeSequence:FindFirstChildOfClass("AnimationRigData") ~= nil`), non-zero keyframes, zero root XZ drift, and all original Keyframe Markers preserved.
- [ ] All 17 clips + 7 shared legacy parent slots updated in `src/ReplicatedStorage/Animations/Boss.model.json`.
- [ ] Skinned boss rig playback readback verified on an actual `HumanoidRigDescription` boss rig (e.g., `Stage2/Boss` and `Stage5/Boss`) — confirm bones visibly animate (not frozen/T-Pose) and `Boss_Common_Knockdown_Loop` collapses the torso (`localUp.Y <= 0.7`) without sinking below `Y = 0`.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0`.

### Studio / Visual QA Checklist (Pending User Playtest After Delivery)
- [ ] Verify in Playtest on **B2F Fox (`Stage2/Boss`)** and **B5F Crocodile (`Stage5/Boss`)** that `Knockdown`, `Stun`, `PartBreak`, `Chase`, `Swipe`, `HeavySlam`, and `P002`/`P015` animate smoothly with zero T-Pose and zero floor burial.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Codex (GPT-6.3 Astra)`**
```text
Read docs/tasks/TASK-213.md, docs/tasks/TASK-211.md, and docs/ASSET_SPEC.md (§1–§2) and execute strictly within Scope & Files.
Do NOT modify server/client gameplay code or the 6 TASK-211 BasicAttack clips.
Republish all 17 TASK-209 boss animations (14 Boss_Common_* + 3 Boss_102_*) WITH AnimationRigData (HasARD = true) preserving all keyframes, durations, loop flags, zero root XZ drift, and Keyframe Markers, and ensure stale HasARD=false LocalMonsterKFS copies do not shadow them.
Update all 17 AnimationIds (and the 7 mirrored legacy parent slots) in src/ReplicatedStorage/Animations/Boss.model.json, verify HasARD = true readback and bone motion on an actual HumanoidRigDescription boss rig (Stage2/Boss and Stage5/Boss), and run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0.
On completion, update Status in docs/tasks/TASK-213.md to DONE and report the 17 published AssetIds, HasARD/marker/rig readback summary, changed files, and verify.ps1 totals concisely.
```
