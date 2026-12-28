# TASK-211: High-Impact Boss Basic Attack Animations (6 Variants) & Melee Hit VFX Polish

- **Owner**: Codex (`GPT-6.3 Astra`)
- **Recommended Model**: Codex `GPT-6.3 Astra` *(per `AGENTS.md`: 3D animations, Studio assets, and combat VFX visual polish)*
- **Fallback Escalation**: Coordinate with Antigravity (`Gemini Neon`) if Lua timing or marker contracts require code adjustments.
- **Status**: DONE
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Author, publish (with `AnimationRigData` so skinned `HumanoidRigDescription` bosses animate natively), and register 6 snappy, high-impact boxing/slam boss basic attack animations (`0.72s–2.75s`) in `Boss.model.json`, and polish punch-arc / overhead-slam ground impact VFX so basic melee exchanges feel punchy and responsive.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Animations/Boss.model.json` *(register uploaded Roblox `AnimationId`s for the 6 `Boss_Common_Basic_*` clips under `Boss_AshWyvern_ClawSwipe_01` / `Boss_AshWyvern_AshRoarSlam_01` so recursive lookup resolves `"Exact"` immediately)*
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/BossTelegraphController.luau` or client VFX helper *(optional visual polish: crisp fist/claw swing arc streaks on fast punches and ground dust/shockwave ring on `BasicAttack_TwoHandSlam` / `BasicAttack_OneTwoSlam` finisher)*

### Out of Scope (Do NOT touch)
- Do NOT modify pure server combat rules (`BossMultiStageRules.luau`, `BossPoseRules.luau`, `BossCombatFSM.luau`, `DungeonRuntimeDomain.luau`) — already wired and verified in `TASK-210` (`1091/1091 PASS`).
- Do NOT remove `"$ignoreUnknownInstances": true` in `default.project.json` or remap `ServerStorage.Prefabs`.
- Do NOT hardcode animation frame seconds in gameplay scripts — always emit Keyframe Markers (`Telegraph`, `HitStart`, `HitEnd`, `SFX`).

## 3. Reference
- `docs/tasks/TASK-210.md` *(exact runtime clip routing, timings, and combo windows already wired in server/client)*
- `docs/ASSET_SPEC.md` *(§1 Boss Rig Standard — `HumanoidRigDescription` Skinned Mesh + `HasARD = true` rule, §2 Keyframe Markers)*
- `src/ReplicatedStorage/Shared/Table/BossAnimationDataSheet.txt` *(rows `22..27` already indexed)*
- `src/ReplicatedStorage/Animations/Boss.model.json` *(existing `Boss_Common_Swipe_Left/Right`, `Boss_Common_HeavySlam` structure)*

## 4. Specification & Animation Catalog (Zero-Sink `Y = 0`, Zero Root XZ Drift, `HasARD = true`)
All 6 clips MUST be authored on flat ground `Y = 0` with **zero root XZ translation** (server handles lunge `MoveDist`), **zero limb/head penetration below `Y = 0`**, and **published with `AnimationRigData` (`HasARD = true`)** so skinned `HumanoidRigDescription` bosses (e.g., `Stage2/Boss`, `Stage14/Boss`, `Stage15/Boss`) animate smoothly in both Studio and Live servers.

**Motion Feel Mandate (Anti-Floaty / Anti-Slow)**:
- Use **sharp anticipation → explosive 3–4 frame snap → 2–3 frame impact hold (hit-frame weight) → crisp follow-through** instead of uniform linear easing.
- Drive punches from the **hips, torso twist, and opposite shoulder counter-pull** so heavy muscular bosses look genuinely explosive.

| # | Exact Clip Name | Target Duration | Motion Choreography | Mandatory Keyframe Markers (sec) |
|---|---|---|---|---|
| 1 | `Boss_Common_Basic_Jab` | **`0.72s`** | Quick left-hand snap jab: brief shoulder dip (`0.00–0.22s`) → fast straight left snap (`0.30s`) → rapid guard recoil (`0.44–0.72s`). | `Telegraph` (`0.08`), `HitStart` (`0.30`), `HitEnd` (`0.44`) |
| 2 | `Boss_Common_Basic_RightCross` | **`0.92s`** | Heavy right straight cross: torso coils right (`0.00–0.28s`) → explosive hip-driven right straight (`0.38s`) with 2-frame hold → crisp retraction (`0.54–0.92s`). | `Telegraph` (`0.10`), `HitStart` (`0.38`), `HitEnd` (`0.54`) |
| 3 | `Boss_Common_Basic_LeftHook` | **`1.15s`** | Wide power left hook: wide elbow windup (`0.00–0.34s`) → sweeping horizontal left hook across chest (`0.46–0.64s`) with weight shift → balanced recovery (`0.64–1.15s`). | `Telegraph` (`0.12`), `HitStart` (`0.46`), `HitEnd` (`0.64`) |
| 4 | `Boss_Common_Basic_OneTwo` | **`1.55s`** | Snappy 1-2 boxing combo: fast left jab (`0.30s`) chaining directly into hip-torqued right straight (`0.78s`) with impact hold → guard reset (`0.94–1.55s`). | `Telegraph` (`0.08`), `HitStart` (`0.30`), `HitEnd` (`0.42`), `HitStart` (`0.78`), `HitEnd` (`0.94`) |
| 5 | `Boss_Common_Basic_TwoHandSlam` | **`1.85s`** | Heavy two-hand overhead smash: both fists clasp/raise high overhead (`0.00–0.48s`) → violent downward smash onto `Y = 0` (`0.72–0.92s`, fists stop cleanly at `Y >= 0`, knees bent, zero floor clipping) → heavy pull-up recovery (`0.92–1.85s`). | `Telegraph` (`0.15`), `HitStart` (`0.72`), `HitEnd` (`0.92`), `SFX` (`0.72`) |
| 6 | `Boss_Common_Basic_OneTwoSlam` | **`2.75s`** | 3-hit brawling finisher: quick left jab (`0.28s`) → snapping right hook/cross (`0.72s`) → brief dramatic overhead double-fist raise (`0.90–1.35s`) → crushing two-hand ground slam (`1.55–1.75s`, fists cleanly on `Y = 0`) → breathing/pull-up punish window (`1.75–2.75s`). | `Telegraph` (`0.08`), `HitStart` (`0.28`), `HitEnd` (`0.40`), `HitStart` (`0.72`), `HitEnd` (`0.86`), `Telegraph` (`0.95`), `HitStart` (`1.55`), `HitEnd` (`1.75`), `SFX` (`1.55`) |

## 5. Acceptance Criteria
### Automated Gate
- [x] All 6 published IDs match the recursive Studio registry lookup and `Boss.model.json`.
- [x] Studio readback confirmed `HasARD = true`, zero root XZ drift, exact durations and 27/27 markers. At 120 Hz, R15 bounds and skinned Stage2–13 body vertices stayed above Y = 0. Rig proportions affect slam clearance (Stage6 ≈ 0.025 studs, Stage2 ≈ 0.95 studs). Stage14–15 had no Boss prefab in the connected place.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exited `0` with 1091/1091 tests passing across 115 files.

### Studio / Visual QA Checklist (Pending User Playtest After Delivery)
- [ ] Verify on **B2F Fox (`Stage2/Boss`)** that `BossRequestedClip` == `BossResolvedClip` and `BossClipFallbackReason == "Exact"` across all 6 variants (`Jab`, `RightCross`, `LeftHook`, `OneTwo`, `TwoHandSlam`, `OneTwoSlam`).
- [ ] Verify tempo feels fast and rhythmic (`0.72s–2.75s`) with unmistakable hit impact on `OneTwo` and `TwoHandSlam` / `OneTwoSlam` finishers, and zero fist/knee/head burial on `Y = 0`.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Codex (GPT-6.3 Astra)`**
```text
Read docs/tasks/TASK-211.md, docs/tasks/TASK-210.md, and docs/ASSET_SPEC.md (§1–§2) and execute strictly within Scope & Files.
Do NOT modify server combat rules (already wired in TASK-210).
Author and publish all 6 `Boss_Common_Basic_*` R15 animations WITH `AnimationRigData` (`HasARD = true`), sharp snap/impact-hold timing matching the table in TASK-211, zero root XZ drift, zero ground clipping below Y = 0, and exact Keyframe Markers.
Register all 6 AnimationIds in `src/ReplicatedStorage/Animations/Boss.model.json`, optionally polish punch-arc / overhead-slam impact VFX on the client, and run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0.
On completion, update `Status` in `docs/tasks/TASK-211.md` to `DONE` and report published AssetIds, marker/ARD readback summary, changed files, and verify.ps1 totals concisely.
```
