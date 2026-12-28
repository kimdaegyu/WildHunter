# TASK-208: Skinned Boss Anti-Sink Grounding Overhaul & Full-Body Bone Clamping

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High`
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (1087/1087 tests passing)
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Eliminate boss body parts (head, chest, hands, elbows, knees, shins) clipping underground during `KnockedDown`, `Stunned`, and forward-leaning combat poses (`P002`, `P065`) by replacing blind procedural 90-degree knockdown tilting with full-body bone depth clamping and clip-resolution diagnostics.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/BossPoseRules.luau` *(add pure `resolveAntiSinkGroundOffsetY` and gate `resolveSkinnedKnockdownPose` on `hasAuthoredKnockdownClip` + measured bone depth clamp)*
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau` *(expand `measureAnimatedGroundSample` to sample full-body bones `HeadBase`, `LeftHand`, `RightHand`, `LeftElbow`, `RightElbow`, `LeftShoulder`, `RightShoulder`, `LeftKnee`, `RightKnee`, `Chest`, `Root`, `LeftAnkle`, `RightAnkle`, `bossFootBones`; apply anti-sink clamp across standing/combat/stunned/knockdown phases; expose `BossRequestedClip`, `BossResolvedClip`, `BossClipFallbackReason` model attributes; prevent root-motion + server `MoveDist` double displacement)*
- `tests/unit/BossPoseRules.spec.luau` *(add comprehensive grounding & anti-sink tests across Fox `1.0x`, Mammoth `1.5x`, and Pomeranian `0.85x` for Standing, Leaning Attack, LeapSlam Aerial, Stunned, KnockedDown Authored vs Fallback, and Dead)*

### Out of Scope (Do NOT touch)
- Do NOT author or upload Roblox Animation assets (`TASK-209` — Codex / Studio track).
- Do NOT modify `BossCombatFSM.luau`, `BossMultiStageRules.luau`, or `CombatCcRules.luau`.
- Do NOT modify `BossPatternDataSheet.xlsx`.

## 3. Reference
- `docs/COMBAT_IMPROVEMENT_REVIEW.md` (§5 공용·전용 애니메이션과 지면 관통 방지, Antigravity 검토표)
- `docs/ASSET_SPEC.md` (§1 Boss Rig Standard — `HumanoidRigDescription` Skinned Mesh)
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau` (`playBossClip`, `measureAnimatedGroundSample`, `updateBossTargets`)

## 4. Specification & Data Contracts
- **Pure `BossPoseRules.luau` Additions**:
  ```luau
  export type AntiSinkGroundInput = {
      phase: string,
      standingFootOffset: number,
      lowestBodyBoneDepth: number?, -- max(rootY - boneY) across all sampled body/limb/head bones
      lowestCoreBoneDepth: number?, -- max(rootY - boneY) across Root/Chest/Pelvis
      surfaceThickness: number?, -- sole/limb radius padding (default >= 0.45 studs)
      isAerialJump: boolean?, -- true only during airborne LeapSlam arc
      hasAuthoredPhaseClip: boolean?, -- true when a real authored clip (not idle fallback) is driving the phase
      lyingHalfHeight: number?,
  }

  function BossPoseRules.resolveAntiSinkGroundOffsetY(input: AntiSinkGroundInput): number
  ```
  - **Rules for `resolveAntiSinkGroundOffsetY`**:
    1. If `standingFootOffset <= 0` or non-finite -> return `0`.
    2. If `input.isAerialJump == true` -> return `0` (NEVER pull airborne jump bosses down to the floor).
    3. Compute `sinkDepth = (lowestBodyBoneDepth + thickness) - standingFootOffset` (when `lowestBodyBoneDepth` is finite):
       - **Anti-Sink Priority**: Whenever `sinkDepth > 0.05`, lift the root **UP** by `clamp(sinkDepth, 0, standingFootOffset)` so no head, hand, elbow, knee, or torso bone sinks below `floorSurfaceY`.
       - **Controlled Drop (Lying / Kneeling only)**: Only when `phase == "KnockedDown" or phase == "Stunned" or phase == "Dead"` AND `sinkDepth < -0.20`, lower gently by `clamp(sinkDepth, -maxDrop, 0)` where `maxDrop = max(0, standingFootOffset - max(0.60, thickness))` — NEVER dropping further than `lowestBodyBoneDepth + thickness` permits!
       - **Standing / Attacking (`Idle`, `Approach`, `Telegraph`, `Active`, `Recovery`, `Flinch`, `PartBreak`)**: NEVER drop below `0` unless `sinkDepth < -0.35` AND capped strictly so `lowestBodyBoneDepth + thickness + offsetY <= standingFootOffset` (eliminating the bug where forward leans dropped head/hands underground).
    4. **Gating `resolveSkinnedKnockdownPose`**:
       - Keep existing 3-arg signature backward-compatible (`resolveSkinnedKnockdownPose(phase, standingFootOffset, lyingHalfHeight, hasAuthoredKnockdownClip?)`).
       - When `hasAuthoredKnockdownClip == true`: return `false, 0, 0, 0` (let the authored clip + `resolveAntiSinkGroundOffsetY` govern height, matching `Boss_Gym_Defeat_FallBack` without double 90° rotation).
       - When `hasAuthoredKnockdownClip ~= true` (temporary fallback before `TASK-209` clips are uploaded): clamp `rootOffsetY` using `math.max(clampedLying, 1.35) - standingFootOffset` AND still apply upward anti-sink lift if any sampled bone dips below floor so face/chest never bury underground.

- **Adapter Updates (`DungeonRuntimeAdapter.luau`)**:
  1. **`measureAnimatedGroundSample` (Skinned `HumanoidRigDescription` branch)**:
     - Sample all available bones via `pcall` on `rigDesc`: `Root`, `Chest`, `HeadBase`, `LeftShoulder`, `RightShoulder`, `LeftElbow`, `RightElbow`, `LeftHand`, `RightHand`, `LeftKnee`, `RightKnee`, `LeftAnkle`, `RightAnkle`, plus `visual.bossFootBones` (explicitly excluding detached/breakable `Tail` bones so a dangling tail tip never lifts the entire body!).
     - Compute `lowestBodyBoneDepth = rootY - minAllBoneY` and `lowestCoreBoneDepth = rootY - minCoreBoneY` (`Root`, `Chest`).
  2. **Clip Resolution Diagnostics**:
     - Update `playBossClip` (or a small helper) to return `(animated: boolean, resolvedClip: string, fallbackReason: string)` where `fallbackReason` is `"Exact"` | `"FallbackList"` | `"AshWyvernPrefix"` | `"IdleFallback"` | `"None"`.
     - Write `BossRequestedClip`, `BossResolvedClip`, `BossClipFallbackReason` attributes onto `model` so Studio QA can audit exact clip playback vs fallback immediately.
     - Determine `hasAuthoredKnockdownClip = (boss.phase == "KnockedDown" and animated and fallbackReason ~= "IdleFallback" and fallbackReason ~= "None")`.
  3. **No Double Displacement**:
     - Verify `applyBossRenderTransform` only translates the anchored root via server `MoveDist` / `Approach` velocity (clips authored in `TASK-209` keep root XZ anchored at origin so displacement is never doubled).

- **Edge Cases**:
  1. Rig missing optional bones (e.g. `LeftElbow` or `HeadBase` nil on a non-standard rig) -> skipped safely via `pcall`, falls back to remaining bones or `0`.
  2. Frame 0 before bones evaluate (`minBoneY == math.huge`) -> returns `0` offset (never blind-plunge underground on frame 0).
  3. Large Mammoth (`1.5x`, `standingFootOffset ~ 8–10`) and tiny Pomeranian (`0.85x`, `standingFootOffset ~ 3–4`) -> neither floats nor sinks; transition from `KnockedDown` -> `Idle` smooths cleanly via `BossPoseRules.stepSmoothedBossTransform` without frame-1 vertical pop.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/BossPoseRules.spec.luau` covers `resolveAntiSinkGroundOffsetY` for all phases, Fox/Mammoth/Pomeranian scales, aerial `LeapSlam` exemption, forward-lean anti-sink lift, authored vs fallback `KnockedDown`, and `nil`/NaN inputs.
- [x] Existing `BossPoseRules` & `BossPoseAndFeel` tests remain green.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content check + all `lune` tests).
- [x] Zero Roblox engine globals inside `Shared/Rules/`.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-208.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope. Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter BossPose -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-208.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
