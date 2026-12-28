# TASK-212: Action-Packed Weapon-Drawn Run Animations (`Player_Greatsword_Run` & `Player_Common_Run`)

- **Owner**: Codex (`GPT-6.3 Astra`)
- **Recommended Model**: Codex `GPT-6.3 Astra` *(per `AGENTS.md`: 3D R15 animation authoring, publishing, and visual motion polish)*
- **Fallback Escalation**: Coordinate with Antigravity (`Gemini Neon`) if client stance playback logic requires code changes.
- **Status**: DONE
- **Pillar**: FieldFarming / BossAction

## 1. Goal (1-2 sentences)
Author, publish, and register energetic, high-tempo R15 weapon-drawn run animations (`Player_Greatsword_Run` and `Player_Common_Run`) featuring rapid leg-stride turnover and pronounced upper-body bob/bounce, tuned to match the new 130% player base movement speed (`20.8` studs/s).

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Animations/PlayerGreatsword.model.json` *(add/register `Player_Greatsword_Run` with published Roblox `AnimationId`)*
- `src/ReplicatedStorage/Animations/PlayerCommon.model.json` *(register `Player_Common_Run` with published Roblox `AnimationId`)*
- `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau` *(optional: only if `C.DRAWN_RUN_ANIM_SPEED` needs minor tuning after visual verification at `20.8` studs/s; do NOT change other combat logic)*

### Out of Scope (Do NOT touch)
- Do NOT modify `AnimationContractRules.luau`, `EquipmentAffixRules.luau`, server combat adapters, or `Boss.model.json`.
- Do NOT remove `"$ignoreUnknownInstances": true` in `default.project.json` or remap `ServerStorage.Prefabs`.
- Do NOT change player `BASE_WALK_SPEED` (`20.8` studs/s is already wired in `EquipmentAffixRules`, `EquipmentRuntimeAdapter`, `CombatController`, and `LobbySignboardController`).

## 3. Reference
- `src/ReplicatedStorage/Shared/Rules/AnimationContractRules.luau` *(`resolveWeaponStanceClips`: returns `{ "Player_" .. weaponType .. "_Run", "Player_Common_Run" }` when `isWeaponDrawn == true` and `isMoving == true`)*
- `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau` *(`updateStanceClip`, lines 1835–1877: plays resolved run clip looped at `Enum.AnimationPriority.Action` with `C.DRAWN_RUN_ANIM_SPEED = 1.2`; attacks/dodges at `Action2` override it)*
- `docs/ASSET_SPEC.md` *(§2 Keyframe Markers: `Footstep` marker on foot plants)*

## 4. Specification & Motion Direction
Player characters use **standard R15 (`Humanoid`)** rigs. Both clips MUST be **seamless loops**, have **zero root XZ translation** (`HumanoidRootPart` stays at XZ = 0; engine handles locomotion at `20.8` studs/s), and **zero foot/knee penetration below `Y = 0`**.

**Core Motion Feel (Action-Packed Combat Sprint)**:
- **Fast leg turnover (다리 교체가 더 자주)**: Short, snappy 2-stride loop duration (**`0.48s–0.54s`** raw loop, so at `DRAWN_RUN_ANIM_SPEED` `1.0–1.2` legs cycle ~3.7–4.4 steps/sec — punchy and grounded at `20.8` studs/s with zero moonwalk/skating). High knee drive, crisp heel kickback, decisive foot-plant contact poses.
- **Dynamic upper-body bounce & heave (상체도 들썩이는 액션감)**:
  - Pronounced vertical `LowerTorso` bounce (clear down-compression on each foot contact → energetic upward spring on push-off, ~`0.35–0.55` studs vertical travel) so the upper body visibly heaves/bobs with every stride.
  - Aggressive forward athletic lean (`UpperTorso` / `LowerTorso` pitched forward ~`18°–24°`) with rhythmic shoulder/torso counter-twist and slight head stabilization so the character looks like they are charging into battle.
- **Loop & Blending**:
  - First and last keyframes MUST match identically (`t = 0` == `t = duration`) for zero pop on loop wrap.
  - Emit `Footstep` Keyframe Markers at both left-foot and right-foot plant frames (e.g., `t = 0.00` and `t = duration * 0.5`).
  - Priority: `Enum.AnimationPriority.Action` (matches `CombatController.updateStanceClip`).

| # | Exact Clip Name | Target JSON | Loop Duration | Weapon & Upper-Body Pose | Mandatory Markers |
|---|---|---|---|---|---|
| 1 | `Player_Greatsword_Run` | `PlayerGreatsword.model.json` | **`0.50s–0.54s`** (2 strides) | Heavy action-RPG greatsword sprint: right hand grips `WeaponGrip` trailing the greatsword cleanly low-back-right (clear of floor and head/camera), left arm pumping dynamically forward/back in counterbalance, strong torso bob + shoulder torque + fast high-knee stride. | `Footstep` (L plant), `Footstep` (R plant) |
| 2 | `Player_Common_Run` | `PlayerCommon.model.json` | **`0.48s–0.52s`** (2 strides) | Universal armed combat sprint (fallback for DualBlades / Hammer / Staff): athletic forward lean, energetic upper-body heave/bob, right hand weapon-ready low-side, left arm driving hard, rapid snappy leg cycle. | `Footstep` (L plant), `Footstep` (R plant) |

## 5. Acceptance Criteria
### Automated Gate
- [x] Both `Player_Greatsword_Run` (`PlayerGreatsword.model.json`) and `Player_Common_Run` (`PlayerCommon.model.json`) have valid, non-empty published `rbxassetid://...` IDs.
- [x] Studio readback confirms: standard R15 rig playback works cleanly, loop wrap is seamless (`t = 0` == `t = end`), zero root XZ drift, zero penetration below `Y = 0`, and `Footstep` markers present on both clips.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0`.

### Studio / Visual QA Checklist (Pending User Playtest After Delivery)
- [ ] Equip Greatsword and enter a dungeon (or trigger combat draw) and run at `20.8` studs/s: confirm rapid leg turnover, lively upper-body bounce/heave, and natural greatsword carry angle without floor clipping.
- [ ] Verify smooth transitions between Drawn Idle ↔ Drawn Run ↔ Normal Attack / Charge / Dodge (no stuck arms or T-pose pops).

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Codex (GPT-6.3 Astra)`**
```text
Read docs/tasks/TASK-212.md and execute strictly within Scope & Files.
Author and publish two seamless, action-packed R15 weapon-drawn sprint animations (`Player_Greatsword_Run` and `Player_Common_Run`) with rapid leg-stride turnover (`0.48s–0.54s` 2-stride loop), pronounced upper-body vertical bounce/heave and forward combat lean, zero root XZ drift, zero ground penetration below Y = 0, and `Footstep` keyframe markers on both foot plants, tuned for the new 20.8 studs/s player base WalkSpeed.
Register `Player_Greatsword_Run` in `src/ReplicatedStorage/Animations/PlayerGreatsword.model.json` and `Player_Common_Run` in `src/ReplicatedStorage/Animations/PlayerCommon.model.json` (and optionally tune `C.DRAWN_RUN_ANIM_SPEED` in `CombatController.client.luau` only if needed for 20.8 studs/s cadence).
Verify playback on an R15 character rig in Studio, run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, update `Status` in `docs/tasks/TASK-212.md` to `DONE`, and report published AssetIds, loop durations, marker readback, changed files, and verify.ps1 totals concisely.
```
