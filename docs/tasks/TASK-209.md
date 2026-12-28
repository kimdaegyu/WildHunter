# TASK-209: Common & B2F Fox Boss Animations (Zero-Sink Standard) + Gameplay Visual Polish

- **Owner**: Codex (`GPT-6.3 Astra`)
- **Recommended Model**: Codex `GPT-6.3 Astra` *(per `AGENTS.md`: 2D/3D art, animations, Studio assets, and visual/lighting/telegraph polish)*
- **Fallback Escalation**: Coordinate with Antigravity (`Gemini Neon`) if Lua binding or marker contracts require code changes.
- **Status**: DONE
- **Pillar**: BossAction | HackAndSlash

## 1. Goal (1-2 sentences)
Author and register zero-ground-clipping **Common Boss Combat/CC Animations** and **B2F Crimson Striker Fox Signature Animations** (`P002`, `P015`) with mandatory Keyframe Markers, and polish the three visual friction points spotted in `SampleMovie/playmovie1.mp4` (boss entrance archway camera fade, 3-state `P015` circle clarity, and field multi-kill popup coalescing).

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Animations/Boss.model.json` *(register uploaded Roblox `AnimationId`s for common combat/CC clips and B2F Fox overrides)*
- `src/ReplicatedStorage/Shared/Table/BossAnimationDataSheet.xlsx` + synced `.txt` *(map common & per-boss clip overrides via `scripts/sync-content.ps1 -TablesOnly`)*
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/BossTelegraphController.luau` *(visual distinction for `P015` incoming outline vs locked shrinking rim vs fast-fading detonation scorch; prevent overlapping duplicate warning beep)*
- `src/StarterPlayer/StarterPlayerScripts/Client/DungeonHudController.client.luau` or relevant HUD/camera helper *(entrance archway camera-occluding transparency fade near boss gate; coalesce simultaneous field mob kill Gold/EXP popups by type so slash trails remain unobstructed)*

### Out of Scope (Do NOT touch)
- Do NOT modify pure server combat rules (`BossCombatFSM.luau`, `BossSignatureBudgetRules.luau`, `CombatCcRules.luau`).
- Do NOT remove `"$ignoreUnknownInstances": true` in `default.project.json` or remap `ServerStorage.Prefabs`.
- Do NOT hardcode animation frame seconds in gameplay code — always emit Keyframe Markers per `docs/ASSET_SPEC.md §2`.

## 3. Reference
- `docs/COMBAT_IMPROVEMENT_REVIEW.md` (§2 영상 분석, §5 공용·전용 애니메이션과 지면 관통 방지)
- `docs/ASSET_SPEC.md` (§2 NoCapMoCap Keyframe Markers, §6.2 Animation Clips)
- `SampleMovie/playmovie1.mp4` (`00:03–00:31` field popups, `00:39–00:43` gate occlusion, `00:50–00:59` `P015` overlap, `01:50–02:05` knockdown/stun clipping)

## 4. Specification & Production Checklist
1. **Batch 1 — Common Boss Animations (All Floors Shared Baseline)**:
   - Author on flat ground plane **`Y = 0`** with zero root XZ drift (server drives XZ displacement) and zero limb/head penetration below `Y = 0`:
     - `A01` Chase / Hard Brake (`Boss_Common_Chase_Loop`, `Boss_Common_Brake`) — `Footstep` markers synced to sole impact.
     - `A02` Alternating Left & Right Swipes (`Boss_Common_Swipe_Left`, `Boss_Common_Swipe_Right`) — clear windup silhouette, `Telegraph`, `HitStart`, `HitEnd`.
     - `A03` Double Slam (`Boss_Common_HeavySlam`) — fists/knees rest on `Y = 0`, never below.
     - `A09` Leap & Land (`Boss_Common_LeapSlam`) — airborne phase clearly elevated, clean two-foot landing frame.
     - **State Transition Clips (Replaces Procedural 90° Tilt)**:
       - `Boss_Common_PartBreak` (tail-sever recoil stumble)
       - `Boss_Common_Knockdown_Enter` / `_Loop` / `_Exit` (chest/pelvis/side resting cleanly on `Y = 0`; clean getup with zero frame-1 pop)
       - `Boss_Common_Stun_Enter` / `_Loop` / `_Exit` (kneeling / hands-on-knees groggy silhouette distinct from `Knockdown`)
       - `Boss_Common_HitFlinch`
2. **Batch 2 — B2F Fox (`102`) Signature Clips (Readable Even Without Floor Telegraphs)**:
   - `Boss_102_P002_Charge`: Low-shoulder predator crouch (`Telegraph` + `TrackStop`) → fast lunge (`MoveStart`..`MoveEnd`, `HitStart`..`HitEnd`) → sideways skid brake exposing back/tail.
   - `Boss_102_P002_TailBrokenStumble`: Variant after `Tail` break where the skid overshoots into a 1-step stumble (`+0.90s` readable recovery tell).
   - `Boss_102_P015_BurstCast`: Distinct two-point claw-pointing cast (`HitStart` per burst) → **arms drop down with heavy exhale** on final burst so the player visually reads "no more explosions — charge now!" even on mute.
3. **Visual & Readability Polish (from `playmovie1.mp4`)**:
   - **Entrance Archway Fade**: When the camera ray intersects the boss arena entrance archway prop (`Prop_BossEntranceGate`), smoothly fade the archway's `LocalTransparencyModifier` (`0.75–0.85`) so the boss & floor telegraph remain unobstructed (`00:40`, `01:47`).
   - **`P015` 3-State Circle Readability**: Differentiate ① incoming preview (thin dashed/light outer ring), ② locked countdown (bright shrinking rim), and ③ detonated scorch (rapidly fading ground crack). Deduplicate overlapping warning beeps within `0.15s`.
   - **Field Multi-Kill Popup Coalescing**: Merge simultaneous field mob Gold/EXP popups occurring within `0.25s` into a single summed counter per reward type so mob silhouettes and slash trails stay clean (`00:03–00:31`).

## 5. Acceptance Criteria & QA Checklist
### Automated Gate (After Code / Table Updates)
- [x] `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` exited 0.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exited 0 (1,087/1,087 tests across 115 files).

### Delivery and integration limits
- Scoped asset and client work complete. Published 14 common and 3 Fox R15 animations. Studio readback confirmed 1,420 keyframes with zero root XZ translation and 52 matching markers. Source checks used posed R15 part bounds at authored keyframes, with intentional lift during the leap. Interpolation and skinned boss contact remain pending.
- Rojo resolved all 17 named variants under their corresponding legacy actions. The existing recursive animation lookup can find them. Shared walk, left swipe, heavy slam, flinch, break and both CC loops also populate the legacy slots. Sheet rows 5–21 index the variants.
- **Runtime binding still required outside scope.** The server uses the pattern and phase clip names. It reads this sheet for cutscenes and workouts only. Antigravity needs to select the Fox charge, broken-tail stumble and burst, alternate swipes, select brake/leap and enter/exit transitions, and check the skinned tilt path. The global lunge slot remains unchanged to avoid applying Fox motion to other bosses. An Exact match on a legacy name does not verify a Fox override.
- Focused Luau checks passed for gate segment intersection, preview/countdown/detonation visibility and field reward aggregation excluding boss rewards.

### Studio / Visual QA Checklist (User or Requested Studio Pass — Record as Pending Until Run)
- [ ] Pending — verify simultaneous field kills show summed Gold and EXP, and overlapping P015 warnings sound only once within 0.15 s.
- [ ] Inspect **B2F Fox (`1.0x`)**, **B14F Mammoth (`1.5x`)**, and **B15F Pomeranian (`0.85x`)** from low side/diagonal angles at both normal (`1.0x`) and enraged speed: zero ankle/shin/fist/head/torso burial below floor, zero floating torso during `Knockdown`, zero frame-1 height pop on getup.
- [ ] Verify B2F Fox `P002` vs `P015` are distinguishable with audio muted and floor telegraphs hidden.
- [ ] Verify `BossRequestedClip` vs `BossResolvedClip` attributes show `"Exact"` (no unintended `IdleFallback`) on B2F Fox combat.
- [ ] Verify entrance archway fades cleanly when standing near the south gate and `P015` circles do not visually blur together near walls.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Codex (GPT-6.3 Astra)`**
```text
Read docs/tasks/TASK-209.md, docs/COMBAT_IMPROVEMENT_REVIEW.md (§5), and docs/ASSET_SPEC.md (§2) and execute strictly within Scope & Files.
Do NOT modify anything listed under Out of Scope. Keep all authored boss clips strictly grounded at Y = 0 with zero root XZ drift and mandatory Keyframe Markers.
After any table/script edits, run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` and `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0.
On completion, update `Status` in `docs/tasks/TASK-209.md` to `DONE` (leaving any unrun Studio visual checks clearly marked pending) and report changed files and verification results concisely.
```
