# TASK-250: Boss Redesign v3.2 Mixamo Mocap Clips — Automated FBX-to-R15 (`HasARD = true`) Conversion, Publish & `Boss.model.json` Registration

- **Owner**: Codex (`GPT-6.3 Astra`)
- **Recommended Model**: Codex `GPT-6.3 Astra` *(exact same proven Blender MCP / Studio MCP `HasARD = true` pipeline used in `TASK-221`)*
- **Fallback Escalation**: Coordinate with Antigravity (`Gemini Neon`) if runtime marker or adapter timing adjustments are needed.
- **Status**: DONE
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Convert the user-supplied Mixamo `.fbx` animations in `assets/animations/mixamo_boss_*` (including `mixamo_boss_etc`, `mixamo_boss_magic`, `mixamo_boss_selfmagic`, `mixamo_boss_kick`, `mixamo_boss_punch`, `mixamo_boss_taunt`, `mixamo_boss_jump`, `mixamo_boss_idle`, `mixamo_boss_walk`) into **Roblox R15 `KeyframeSequence` + `AnimationRigData` (`HasARD = true`)** clips using the proven `TASK-221` pipeline, publish them to Roblox, verify on `Stage2/Boss` via `screen_capture`, and register all published `AssetId`s in `src/ReplicatedStorage/Animations/Boss.model.json`.

## 2. Scope & Files
### Source Assets (Read-Only Input)
- `assets/animations/mixamo_boss_etc/`: `Jump Backward.fbx`, `Stomp.fbx`, `Crouching Idle.fbx`, `Tired.fbx`
- `assets/animations/mixamo_boss_magic/`: `magic-Casting Spell.fbx`, `magic-Standing 2H Magic Attack 01.fbx`, `magic-Wide Arm Spell Casting.fbx`, `magic-Fireball.fbx`, `magic-Baseball Pitching.fbx`
- `assets/animations/mixamo_boss_selfmagic/`: `selfmagic-Standing 1H Cast Spell 01.fbx`, `selfmagic-Standing 2H Magic Area Attack 01.fbx`
- `assets/animations/mixamo_boss_taunt/`: `Roar.fbx`
- `assets/animations/mixamo_boss_jump/`: `Jump.fbx`
- `assets/animations/mixamo_boss_kick/`: `left-Inside Crescent Kick.fbx`, `Drop Kick.fbx`, `left-Flying Kick.fbx`
- `assets/animations/mixamo_boss_punch/`: `left-내려후려치기.fbx`, `Quad Punch.fbx`, `Flying Knee Punch Combo.fbx`, `Body Jab Cross.fbx`
- `assets/animations/mixamo_boss_idle/`: `idle-Orc Idle.fbx`, `idle-Warrior Idle.fbx`, `idle-Cross Jumps Rotation.fbx`, `idle-Swing Dancing.fbx`
- `assets/animations/mixamo_boss_walk/`: `walk-Zombie Walk.fbx`

### Create / Modify
- `src/ReplicatedStorage/Animations/Boss.model.json` *(add all published clip entries matching the exact clip names routed by `BossPoseRules.resolveBossCombatClip` / `resolveBossIdleClip` / `resolveBossApproachClip`)*

### Out of Scope (Do NOT touch)
- Do NOT modify existing published clips from `TASK-221` (`Boss_Common_Basic_*`, `Boss_Common_Swipe_*`, `Boss_Common_Chase_Loop`, `Boss_Common_Brake`, `Boss_Common_LeapSlam`, `Boss_102_*`, `Boss_Gym_*`, CC clips).
- Do NOT modify any Luau combat/rule scripts (`BossPoseRules.luau`, `BossMultiStageRules.luau`, `DungeonRuntimeAdapter.luau`, etc.) or `.xlsx` tables.
- Do NOT use `Hurricane Kick.fbx` (verified airborne spin-lock artifact — use `left-Inside Crescent Kick.fbx` for `Boss_Common_TailSpinSweep`).

## 3. Reference
- `docs/tasks/TASK-221.md` *(exact proven Mixamo FBX → R15 `HasARD = true` conversion, coordinate orientation, zero XZ drift, `120 Hz min Y >= 0`, marker alignment, and Studio `screen_capture` pipeline)*
- `docs/BOSS_COMBAT_REDESIGN_V3.md` *(§5.1 3-stage state machine & §5.3 clip names)*
- `src/ReplicatedStorage/Shared/Rules/BossPoseRules.luau` *(exact clip names queried at runtime)*

## 4. Source FBX → Target Clip Mapping (Core 16 + Personality 9 = 25 Clips)

### (A) Core 16 Clips (Highest Priority)
| # | Target Clip Name (`Boss.model.json`) | Source FBX (`assets/animations/`) | Loop | In Place (Zero XZ Drift) | Mandatory Keyframe Markers |
|---:|---|---|---:|---:|---|
| 1 | `Boss_Common_TailSpinSweep` | **`mixamo_boss_kick/left-Inside Crescent Kick.fbx`** *(NOT Hurricane Kick!)* | N | **Y** | `Telegraph`, `HitStart`, `HitEnd` |
| 2 | `Boss_Common_Backstep` | `mixamo_boss_etc/Jump Backward.fbx` | N | **Y** | `MoveStart`, `MoveEnd` |
| 3 | `Boss_Common_StompWave` | `mixamo_boss_etc/Stomp.fbx` | N | **Y** | `Telegraph`, `HitStart`, `HitEnd`, `SFX` |
| 4 | `Boss_Common_Charge_Windup_Loop` | `mixamo_boss_etc/Crouching Idle.fbx` | **Y** | **Y** | — *(seamless loop)* |
| 5 | `Boss_Common_Exhausted_Tired` | `mixamo_boss_etc/Tired.fbx` | **Y** | **Y** | — *(seamless loop)* |
| 6 | `Boss_Common_Cast_Charge_Loop` | `mixamo_boss_magic/magic-Casting Spell.fbx` | **Y** | **Y** | — *(seamless loop)* |
| 7 | `Boss_Common_Cast_Release_Roar` | `mixamo_boss_taunt/Roar.fbx` | N | **Y** | `HitStart`, `HitEnd`, `SFX` |
| 8 | `Boss_Common_Cast_Fire_2H` | `mixamo_boss_magic/magic-Standing 2H Magic Attack 01.fbx` | N | **Y** | `HitStart`, `HitEnd`, `SFX` |
| 9 | `Boss_Common_Breath_Fire_Loop` | `mixamo_boss_magic/magic-Wide Arm Spell Casting.fbx` | **Y** | **Y** | — *(seamless loop)* |
| 10 | `Boss_Common_FrontFireball` | `mixamo_boss_magic/magic-Fireball.fbx` | N | **Y** | `Telegraph`, `HitStart`, `HitEnd` |
| 11 | `Boss_Common_Throw_Dumbbell` | `mixamo_boss_magic/magic-Baseball Pitching.fbx` | N | **Y** | `Telegraph`, `HitStart`, `HitEnd`, `SFX` |
| 12 | `Boss_Common_Reflect_Guard_Loop` | `mixamo_boss_selfmagic/selfmagic-Standing 1H Cast Spell 01.fbx` | **Y** | **Y** | — *(seamless loop)* |
| 13 | `Boss_Common_Summon_GroundSlam` | `mixamo_boss_selfmagic/selfmagic-Standing 2H Magic Area Attack 01.fbx` | N | **Y** | `Telegraph`, `HitStart`, `HitEnd`, `SFX` |
| 14 | `Boss_Common_AirJump` | `mixamo_boss_jump/Jump.fbx` | N | **Y** | `MoveStart`, `MoveEnd` |
| 15 | `Boss_Common_Slam_Overhead_L` | `mixamo_boss_punch/left-내려후려치기.fbx` | N | **Y** | `Telegraph`, `HitStart`, `HitEnd`, `SFX` |
| 16 | `Boss_Common_QuadPunch` | `mixamo_boss_punch/Quad Punch.fbx` | N | **Y** | `Telegraph`, `HitStart`, `HitEnd` |

### (B) Personality & Archetype Clips (9 Clips)
| # | Target Clip Name (`Boss.model.json`) | Source FBX (`assets/animations/`) | Loop | In Place | Mandatory Keyframe Markers |
|---:|---|---|---:|---:|---|
| 17 | `Boss_Common_DropKick` | `mixamo_boss_kick/Drop Kick.fbx` | N | **Y** | `Telegraph`, `HitStart`, `HitEnd` |
| 18 | `Boss_Common_FlyingKick_L` | `mixamo_boss_kick/left-Flying Kick.fbx` | N | **Y** | `Telegraph`, `HitStart`, `HitEnd` |
| 19 | `Boss_Common_CrescentKick_L` | `mixamo_boss_kick/left-Inside Crescent Kick.fbx` *(can mirror #1 ID)* | N | **Y** | `Telegraph`, `HitStart`, `HitEnd` |
| 20 | `Boss_Common_FlyingKneeCombo` | `mixamo_boss_punch/Flying Knee Punch Combo.fbx` | N | **Y** | `Telegraph`, `HitStart`, `HitEnd` |
| 21 | `Boss_Common_BodyJabCross` | `mixamo_boss_punch/Body Jab Cross.fbx` | N | **Y** | `Telegraph`, `HitStart`, `HitEnd` |
| 22 | `Boss_Idle_Orc` | `mixamo_boss_idle/idle-Orc Idle.fbx` | **Y** | **Y** | — *(seamless loop)* |
| 23 | `Boss_Idle_Warrior` | `mixamo_boss_idle/idle-Warrior Idle.fbx` | **Y** | **Y** | — *(seamless loop)* |
| 24 | `Boss_Idle_CrossJump` | `mixamo_boss_idle/idle-Cross Jumps Rotation.fbx` | **Y** | **Y** | — *(seamless loop)* |
| 25 | `Boss_Idle_SwingDance` | `mixamo_boss_idle/idle-Swing Dancing.fbx` | **Y** | **Y** | — *(seamless loop)* |
| 26 | `Boss_Walk_Heavy` | `mixamo_boss_walk/walk-Zombie Walk.fbx` | **Y** | **Y** | `Footstep` (L), `Footstep` (R) |

## 5. Critical Rules (Same as `TASK-221`)
1. Preserve authentic Mixamo mocap curves (do NOT replace with procedural poses).
2. Convert Mixamo `+Z` (Blender `-Y`) cleanly to Roblox `-Z` with zero 180° flip, zero left/right inversion, and zero twisted limbs on `Stage2/Boss` (`HumanoidRigDescription`).
3. Strip net root XZ drift (`HumanoidRootPart` XZ drift = 0, In Place) while keeping natural Y vertical motion; calibrate Hips Y offset so `120 Hz min Y >= 0` on `Stage2/Boss`.
4. Ensure every published clip has **`HasARD = true` (`AnimationRigData`)** and zero stale `LocalMonsterKFS` shadowing.
5. Capture front + side Studio screenshots (`screen_capture`) on `Stage2/Boss` for at least `Boss_Common_StompWave`, `Boss_Common_TailSpinSweep`, `Boss_Common_Exhausted_Tired`, `Boss_Common_Backstep`, and `Boss_Common_Cast_Charge_Loop` before finalizing.
6. Register all 26 entries in `src/ReplicatedStorage/Animations/Boss.model.json` and run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0.

## 6. Handoff Prompt (Copy & Paste into Codex)
> Select model: **`Codex (GPT-6.3 Astra)`**
```text
Read docs/tasks/TASK-250.md and docs/tasks/TASK-221.md (for the exact proven Blender/Studio Mixamo FBX -> R15 HasARD=true conversion pipeline) and execute strictly within TASK-250 Scope & Files.
Do NOT modify any existing TASK-221 clips, Luau gameplay/adapter scripts, or .xlsx tables. Do NOT use Hurricane Kick.fbx (use left-Inside Crescent Kick.fbx for Boss_Common_TailSpinSweep).

Convert the 26 Mixamo .fbx clips listed in TASK-250 into Roblox R15 KeyframeSequence + AnimationRigData (HasARD = true), strip root XZ drift (In Place, preserving Y/rotation), ensure 120 Hz min Y >= 0 on Stage2/Boss, set seamless loops for all Loop=Y clips, place Keyframe Markers at actual mocap strike/footstep peaks, publish to Roblox, verify front+side screenshots on Stage2/Boss via screen_capture, and register all published AnimationIds in src/ReplicatedStorage/Animations/Boss.model.json.
Finally run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, update Status in docs/tasks/TASK-250.md to DONE, and report the published AssetId table, HasARD readback check, screenshot verification summary, and verify.ps1 totals concisely.
```
