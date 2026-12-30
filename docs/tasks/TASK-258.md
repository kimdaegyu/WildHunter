# TASK-258: New Boss Mixamo Clips (`walk.fbx`, `Two Cycle Sprint.fbx`, `Soccer Tackle.fbx`) — FBX-to-R15 (`HasARD = true`) Conversion, Publish & `Boss.model.json` Registration

- **Owner**: Codex (`GPT-6.3 Astra`)
- **Recommended Model**: Codex `GPT-6.3 Astra` *(exact same proven Blender MCP / Studio MCP `HasARD = true` pipeline used in `TASK-221` and `TASK-250`)*
- **Fallback Escalation**: Coordinate with Antigravity (`Gemini Neon`) if runtime marker or adapter timing adjustments are needed.
- **Status**: DONE
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Convert the 3 newly added Mixamo `.fbx` clips (`walk.fbx`, `Two Cycle Sprint.fbx`, `Soccer Tackle.fbx`) into **Roblox R15 `KeyframeSequence` + `AnimationRigData` (`HasARD = true`)** clips (In Place, zero XZ drift, `120 Hz min Y >= 0`), publish them to Roblox, verify on `Stage2/Boss` via `screen_capture`, and register them in `src/ReplicatedStorage/Animations/Boss.model.json` + `src/ReplicatedStorage/Shared/Config/BossClipTimingConfig.luau`.

## 2. Scope & Files
### Source Assets (Read-Only Input)
- `assets/animations/mixamo_boss_walk/walk.fbx`
- `assets/animations/mixamo_boss_etc/Two Cycle Sprint.fbx`
- `assets/animations/mixamo_boss_etc/Soccer Tackle.fbx`

### Create / Modify
- `src/ReplicatedStorage/Animations/Boss.model.json` *(add the 3 published clip entries below — exact names already wired in `BossPoseRules.luau`)*
- `src/ReplicatedStorage/Shared/Config/BossClipTimingConfig.luau` *(add measured `lengthSec`, `looped`, and `hitStartSec`/`hitEndSec` for `Boss_Common_Charge_Tackle` via `scripts/studio/export_boss_clip_timings.luau`)*

### Out of Scope (Do NOT touch)
- Do NOT modify existing published clips in `Boss.model.json`.
- Do NOT modify `BossPoseRules.luau`, `BossMultiStageRules.luau`, `BossCombatFSM.luau`, `DungeonRuntimeAdapter.luau`, `BossTelegraphController.luau`, or any `.xlsx` data sheets (routing & safe fallbacks are already wired).

## 3. Reference
- `docs/tasks/TASK-250.md` and `docs/tasks/TASK-221.md` *(proven Blender/Studio Mixamo FBX → R15 `HasARD = true` conversion, coordinate orientation, zero XZ drift, `120 Hz min Y >= 0`, marker placement, and `Stage2/Boss` `screen_capture` verification pipeline)*.
- `src/ReplicatedStorage/Shared/Rules/BossPoseRules.luau` *(already routes `Boss_Common_Walk_Loop`, `Boss_Common_Charge_Sprint_Loop`, and `Boss_Common_Charge_Tackle`)*.

## 4. Source FBX → Target Clip Mapping (3 Clips)

| # | Target Clip Name (`Boss.model.json`) | Source FBX (`assets/animations/`) | Loop | In Place (Zero XZ Drift) | Posture / Calibration Notes & Mandatory Keyframe Markers |
|---:|---|---|---:|---:|---|
| 1 | `Boss_Common_Walk_Loop` | `mixamo_boss_walk/walk.fbx` | **Y** | **Y** | Clean natural forward walk loop (seamless loop end→start, zero XZ drift). Markers: `Footstep` (L), `Footstep` (R). |
| 2 | `Boss_Common_Charge_Sprint_Loop` | `mixamo_boss_etc/Two Cycle Sprint.fbx` | **Y** | **Y** | Aggressive forward-leaning sprint/bull-rush loop: pitch upper torso (`LowerTorso`/`UpperTorso`) forward ~`+12..18°` into a head-down ramming posture while legs pump rapidly; seamless loop, zero XZ drift, `120 Hz min Y >= 0`. Markers: `Footstep` (L), `Footstep` (R). |
| 3 | `Boss_Common_Charge_Tackle` | `mixamo_boss_etc/Soccer Tackle.fbx` | N | **Y** | Full-body low charge/tackle finisher (zero XZ drift, `120 Hz min Y >= 0` so knees/torso never sink underground). Markers: `Telegraph`, `HitStart`, `HitEnd`, `SFX`. |

## 5. Critical Rules (Same as `TASK-221` / `TASK-250`)
1. Preserve authentic Mixamo mocap curves (only apply subtle additive forward torso pitch on `Boss_Common_Charge_Sprint_Loop` if needed for ramming posture).
2. Convert Mixamo `+Z` (Blender `-Y`) cleanly to Roblox `-Z` with zero 180° flip, zero left/right inversion, and zero twisted limbs on `Stage2/Boss` (`HumanoidRigDescription`).
3. Strip net root XZ drift (`HumanoidRootPart` XZ drift = 0, In Place) while preserving Y vertical bounce; calibrate Hips Y offset so `120 Hz min Y >= 0` on `Stage2/Boss`.
4. Ensure all 3 published clips have **`HasARD = true` (`AnimationRigData`)** and zero stale `LocalMonsterKFS` shadowing.
5. Capture front + side Studio screenshots (`screen_capture`) on `Stage2/Boss` for all 3 clips before finalizing.
6. Register all 3 `AnimationId`s in `src/ReplicatedStorage/Animations/Boss.model.json`, update `BossClipTimingConfig.luau` with measured durations/markers, and run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0.

## 6. Handoff Prompt (Copy & Paste into Codex)
> Select model: **`Codex (GPT-6.3 Astra)`**
```text
Read docs/tasks/TASK-258.md, docs/tasks/TASK-250.md, and docs/tasks/TASK-221.md (for the exact proven Blender/Studio Mixamo FBX -> R15 HasARD=true conversion pipeline) and execute strictly within TASK-258 Scope & Files.
Do NOT modify any existing clips in Boss.model.json, Luau gameplay/adapter scripts, or .xlsx tables (BossPoseRules already routes these 3 exact clip names).

Convert the 3 new Mixamo .fbx clips (`assets/animations/mixamo_boss_walk/walk.fbx` -> `Boss_Common_Walk_Loop`, `assets/animations/mixamo_boss_etc/Two Cycle Sprint.fbx` -> `Boss_Common_Charge_Sprint_Loop` with aggressive forward-leaning torso posture, and `assets/animations/mixamo_boss_etc/Soccer Tackle.fbx` -> `Boss_Common_Charge_Tackle`) into Roblox R15 KeyframeSequence + AnimationRigData (`HasARD = true`), strip root XZ drift (In Place, preserving Y/rotation), ensure `120 Hz min Y >= 0` on `Stage2/Boss`, set seamless loops for the 2 `_Loop` clips, place Keyframe Markers, publish to Roblox, verify front+side screenshots on `Stage2/Boss` via `screen_capture`, and register all 3 published AnimationIds in `src/ReplicatedStorage/Animations/Boss.model.json` + measured timings in `src/ReplicatedStorage/Shared/Config/BossClipTimingConfig.luau`.
Finally run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, update Status in `docs/tasks/TASK-258.md` to DONE, and report the published AssetId table, HasARD readback check, screenshot verification summary, and verify.ps1 totals concisely.
```
