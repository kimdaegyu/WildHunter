# TASK-260: Dedicated Comedic Knockdown Flail Loop (`Boss_Common_Knockdown_Flail_Loop`) — R15 (`HasARD = true`) Creation, Publish & Studio Visual Verification

- **Owner**: Codex (`GPT-6.3 Astra`)
- **Recommended Model**: Codex `GPT-6.3 Astra` *(3D animation authoring/retargeting, Blender/Studio MCP `HasARD = true` publish pipeline, and `Stage2/Boss` `screen_capture` visual verification)*
- **Fallback Escalation**: Coordinate with Antigravity (`Gemini Neon`) if runtime pitch/offset tuning is needed after visual inspection.
- **Status**: DONE (AssetId `78645707892974`, HasARD = true, 0.800 s loop, zero root drift, Stage2 front/side verified, 120 Hz minimum mesh Y +0.0257 studs, verify exit 0 with 1236/1236 tests across 125 files)
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Author and publish a dedicated In-Place comedic ground-flailing loop (`Boss_Common_Knockdown_Flail_Loop`, `HasARD = true`) so knocked-down bosses visibly flail/kick their arms and legs on the ground instead of looking like they are walking horizontally, and register it in `src/ReplicatedStorage/Animations/Boss.model.json`.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Animations/Boss.model.json` *(add `Boss_Common_Knockdown_Flail_Loop` with published `HasARD = true` `AnimationId`)*
- `src/ReplicatedStorage/Shared/Config/BossClipTimingConfig.luau` *(optional: record measured `lengthSec` and `looped = true` for `Boss_Common_Knockdown_Flail_Loop`)*

### Out of Scope (Do NOT touch)
- Do NOT modify `DungeonRuntimeAdapter.luau` (`C.KNOCKDOWN_BASE_CLIP = "Boss_Common_Knockdown_Flail_Loop"` is already wired!), `BossPoseRules.luau`, `BossMultiStageRules.luau`, `BossGimmickRules.luau`, or `.xlsx` tables.
- Do NOT overwrite existing published clips in `Boss.model.json`.

## 3. Reference
- `docs/tasks/TASK-258.md`, `docs/tasks/TASK-250.md`, and `docs/tasks/TASK-221.md` *(proven `HasARD = true` R15 publish pipeline and `Stage2/Boss` `screen_capture` verification)*.
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau` (`KNOCKDOWN_BASE_CLIP = "Boss_Common_Knockdown_Flail_Loop"`, played while `BossPoseRules.resolveSkinnedKnockdownPose` tilts the boss `+90 deg` face-down with gentle comedic `rollDeg` wiggle).

## 4. Animation Specification (`Boss_Common_Knockdown_Flail_Loop`)
- **Clip Name**: `Boss_Common_Knockdown_Flail_Loop`
- **Loop**: `true` (seamless loop `0.65s .. 0.85s` cycle)
- **In Place (CRITICAL)**: `HumanoidRootPart` / `LowerTorso` XZ translation drift **strictly `0.00`** across the entire loop so tilting `+90°` face-down NEVER drives the boss underground!
- **Motion Feel**:
  - Rapid, frantic, slightly asymmetrical comedic **flailing / paddling** of all 4 limbs (arms splayed outward flapping up/down & forward/back, legs kicking quickly in alternating short arcs, head/shoulders lifting slightly as if trying to get up and failing) — clearly distinct from a straight forward walk cycle!
  - Because `DungeonRuntimeAdapter` tilts the root `+90°` face-down (`pitchDeg = 90`), keep `LowerTorso` centered in upright R15 space (do NOT double-rotate the root 90° inside the clip) and verify the posed rig tilted `+90°` on `Stage2/Boss` via `screen_capture` to confirm zero floor clipping (`120 Hz min Y >= 0`).
- **Rig Requirement**: Published with **`HasARD = true` (`AnimationRigData`)** and verified directly on skinned `HumanoidRigDescription` rig `Stage2/Boss` (front + side `screen_capture`).

## 5. Acceptance Criteria
- [x] `Boss_Common_Knockdown_Flail_Loop` published with `HasARD = true` and verified on `Stage2/Boss` (tilted `+90°` face-down) via `screen_capture` with zero ground sinking and clear comedic flailing (not walking).
- [x] Registered in `src/ReplicatedStorage/Animations/Boss.model.json`.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0`.

## 6. Handoff Prompt (Copy & Paste into Codex — run AFTER TASK-259)
> Select model: **`Codex (GPT-6.3 Astra)`**
```text
Read docs/tasks/TASK-260.md, docs/tasks/TASK-258.md, and docs/tasks/TASK-221.md and execute strictly within TASK-260 Scope & Files.
Do NOT modify DungeonRuntimeAdapter.luau, BossPoseRules.luau, existing clips in Boss.model.json, or .xlsx tables (`KNOCKDOWN_BASE_CLIP = "Boss_Common_Knockdown_Flail_Loop"` is already wired).

Author and publish `Boss_Common_Knockdown_Flail_Loop` as a seamless (`0.65-0.85s`) R15 KeyframeSequence + AnimationRigData (`HasARD = true`) clip with strictly zero root XZ drift (In Place, upright R15 root — do NOT bake +90 deg pitch into root since runtime tilts +90 deg). Make all 4 limbs flail/kick frantically and comically (distinct from a walk cycle), verify on `Stage2/Boss` tilted +90 deg face-down via `screen_capture` (front + side, zero floor sink), register the published AnimationId in `src/ReplicatedStorage/Animations/Boss.model.json` (and timing in `BossClipTimingConfig.luau`), and run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0.
On exit 0, update Status in `docs/tasks/TASK-260.md` to DONE and report AssetId, HasARD check, screenshot summary, and verify.ps1 totals concisely.
```
