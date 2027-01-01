# TASK-297: G05 Push-Up Madness Mat Prefab, Push-Up Clip Native Verification & B13/B15 Back-Plate Fit

- **Owner**: Codex (`GPT-6.3 Astra`)
- **Recommended Model**: Codex `GPT-6.3 Astra` *(Blender MCP / Roblox Studio MCP 3D gym-mat craft, native `HasARD = true` verification of `Boss_Gym_Exercise_PushUp` on skinned `Stage13/Boss` & `Stage15/Boss`, palm/toe floor-contact elevation, push-up shockwave timing measurement, and 1–3 back-stacked weight plate readability)*
- **Fallback Escalation**: Report blockers (e.g., frozen `Boss_Gym_Exercise_PushUp` clip with `HasARD = false`, severe floor/tail clipping on `Stage13/Boss` or `Stage15/Boss`, or Blender MCP issue) to Antigravity (`Gemini Neon`).
- **Status**: DONE
- **Pillar**: BossAction / Art

## 1. Goal (1-2 sentences)
Author the dedicated combat gym-mat prefab (`ServerStorage.Prefabs.GymProps.G05PushUpMat`) with a bottom-center floor pivot, palm impact markers, and Gymnimals hazard trim for **G05: Push-Up Madness (`팔굽혀펴기 충격파`)**, and verify native Play-mode playback (`HasARD = true`), palm/toe mat-contact height, push-up cycle timing (`bottomNormalized` / `impactNormalized`), tail clearance, and top-down (`40°` pitch / `48°` FOV) 1–3 back-stacked `G03WeightPlate` readability on skinned `Stage13/Boss` (`1.30x`) and `Stage15/Boss` (`0.85x`) rigs so `TASK-298` has exact measured constants.

## 2. Scope & Files
### Create / Modify (Roblox Studio Cloud Place + Delivery Record)
- **Roblox Studio Cloud Place** (`ServerStorage.Prefabs.GymProps/` — automatically mirrored to `ReplicatedStorage.Prefabs.GymProps/` by `PrefabRegistry.init()`; NEVER map into `default.project.json`):
  1. `ServerStorage.Prefabs.GymProps.G05PushUpMat` *(NEW dedicated combat gym mat prefab for G05 Push-Up Madness — beveled charcoal-rubber exercise mat, high-contrast gold/emerald Gymnimals perimeter trim, subtle grip ribs, left/right glowing palm target pads, and floor-pivoted `MatRoot` PrimaryPart)*
- **Repo (ONLY this ticket's Delivery Record)**:
  - `docs/tasks/TASK-297.md` *(fill out `## Delivery Record` with saved place version, mat scale-1.0 extents, `matTopY`, `matScale` formula for B13 & B15, `pushUpDownwardTrim` & `bossForwardOffsetZ`, native `HasARD` + `lengthSec` + `looped` + `bottomNormalized` / `impactNormalized` measurements for `Boss_Gym_Exercise_PushUp`, recommended 5-rep escalating `speedMult` curve, back-plate bone/offset/scale/stack-spacing contract for 1–3 `G03WeightPlate`s, and tail-clearance / crash-pose notes for `TASK-298`)*

### Out of Scope (Do NOT touch)
- All 11 pre-existing `ServerStorage.Prefabs.GymProps` (`EgoMirror`, `EgoMirrorShard`, `G03OverloadBarbell`, `G03WeightPlate`, `G01ProteinShaker`, `G04DisasterKettlebell`, `G06OverdriveTreadmill`, `Barbell`, `Kettlebell`, `OfflineGoldDumbbell`, `PullUpBar`) — you may clone `G03WeightPlate` into temporary Workspace previews for back-stacking fit checks, but NEVER modify the prefab itself
- Any Luau code under `src/` or tests under `tests/` (`TASK-298`, `TASK-299`, `TASK-300`)
- Any Excel sheets (`*.xlsx`) or localization CSV (`src/localization/WildHunter.csv`)
- `default.project.json`, `PrefabRegistry.luau`, or `Boss.model.json` *(if `Boss_Gym_Exercise_PushUp` fails `HasARD = true` in Play mode, stop and report the blocker in `## Delivery Record` to Antigravity instead of editing `Boss.model.json`)*
- Any manual Blender editing by the user (use Blender MCP first if connected, otherwise build high-craft multi-part geometry directly via Roblox Studio MCP)

## 3. Reference
- Design & Art Direction: `docs/BOSS_GYM_COMEDY_PLAN.md` (Section 4 `G05 Push-Up Madness`, Section 5 `애니메이션과 모델 제작`)
- Rig & Animation Contract: `docs/ASSET_SPEC.md` (Skinned `MeshPart` + `mixamorig:*` `Bone` + `HumanoidRigDescription` + `AnimationRigData` `HasARD = true`)
- Recent GymProp Delivery Standard: `docs/tasks/TASK-292.md` (`G06OverdriveTreadmill` bottom-center floor pivot, role attributes, Play-mode bone sampling on `Stage13/Boss` & `Stage15/Boss`, `40°` pitch / `48°` FOV Glacier R=75 trial)
- Target Boss Baseline (`DungeonDataSheet.txt` / `Boss.model.json`):
  - `Stage13/Boss` (monsterId `113`, Polar Bear): `BossScale = 1.30`, Arena `Circle`, `Diameter = 150` (`R = 75`)
  - `Stage15/Boss` (monsterId `115`, Cute Pomeranian): `BossScale = 0.85`, Arena `Octagon`, `Diameter = 150` (`R = 75`)
  - Primary Clip to Verify Natively (`HasARD = true`):
    - `Boss_Gym_Exercise_PushUp` = `rbxassetid://77231489861661` (already registered in `src/ReplicatedStorage/Animations/Boss.model.json`, NOT yet in `BossClipTimingConfig.luau`)
  - Already-Verified Secondary Clips (for reference / transition check):
    - `Boss_Gym_Defeat_FallBack` = `rbxassetid://124260347745807` (overload crush knockdown candidate)
    - `Boss_Common_Knockdown_Loop` = `rbxassetid://95498552425853` (flat-out groggy loop)
    - `Boss_Gym_Intro_Flex` = `rbxassetid://114998436495204` (short chest-pump finisher if boss completes all 5 push-up reps)
    - `Boss_Common_Exhausted_Tired` = `rbxassetid://120383750498195` (brief post-completion exhaustion)

## 4. Specification & 3D Asset / Animation Contracts

### A. Prefab — `ServerStorage.Prefabs.GymProps.G05PushUpMat`
- **Hierarchy, Pivot & Axis Contract (CRITICAL for Server Placement & Alternating `+`/`×` Shockwaves)**:
  - `Model.Name = "G05PushUpMat"`
  - `Model.PrimaryPart = MatRoot` (invisible `Part`, `Transparency = 1`, `Anchored = true`, `CanCollide = false`, `CanTouch = false`, `CanQuery = false`, `CastShadow = false`).
  - **Bottom-Center Floor Pivot & Axis Alignment**:
    - Configure `Model.WorldPivot` / `MatRoot.PivotOffset` so the model's pivot sits at the **bottom-center floor contact `(0, 0, 0)`** of the full mat footprint:
      - Local **`-Z`**: **Head / Front** (boss's head & palms face `-Z`, aligned with `CFrame.lookAt(matPos, arenaCenter)`).
      - Local **`+Z`**: **Feet / Rear** (boss's toes & tail extend toward `+Z`).
      - Local **`±X`**: Left/Right lateral mat width.
      - Local **`+Y`**: Upward from arena floor (`Y = 0`).
  - **Target Base Dimensions (at Scale `1.0`, tune during B13/B15 prone fit check and record exact extents)**:
    - Width (`X`): `~10.0–12.0` studs (comfortably wider than boss shoulder/elbow push-up stance)
    - Length (`Z`): `~15.0–18.0` studs (accommodates full prone head-to-toe boss length cleanly on the mat)
    - Mat Thickness (`matTopY`): `~0.35–0.45` studs (slim enough to look like a real high-density rubber gym mat without floating/tripping, thick enough to avoid Z-fighting on Glacier `WH_RoyalIceTile`)
- **Visual Craft & Top-Down Readability (`MatRole` attribute on EVERY visible `BasePart`)**:
  - `"Base"`: Heavy beveled charcoal/dark-slate gym rubber mat body (strong contrast against B13/B15 snow & royal ice floors).
  - `"Border"`: High-contrast Gymnimals gold/amber perimeter bevel frame & corner guards so the mat silhouette pops instantly from `40°` top-down camera.
  - `"Stripe"`: Subtle transverse rubber grip ribs + center spine alignment line along `Z`.
  - `"PalmPadL"` & `"PalmPadR"`: Two distinct high-contrast emerald/cyan hand-placement impact pads near the front (`-Z`) where the boss's palms slam the mat on each push-up rep (client VFX can pulse/flash these on shockwave beats!).
  - `"Accent"`: Front-edge Gymnimals dumbbell/chevron emblem or directional warning chevrons so front (`-Z`) vs rear (`+Z`) orientation is immediately legible.
- **Required Attachments (parented to `MatRoot`, with exact local positions relative to model floor pivot recorded)**:
  - `BossMatAnchor`: `(0, matTopY, bossForwardOffsetZ)` facing `-Z` where the boss root aligns for push-ups.
  - `VFX_PalmL`: centered on `PalmPadL` top surface (left palm ground-slam shockwave & dust origin).
  - `VFX_PalmR`: centered on `PalmPadR` top surface (right palm ground-slam shockwave & dust origin).
  - `VFX_BackLoad`: centered above the mid-mat zone `(0, matTopY + 3.5, 0)` (fallback origin for back-plate drop/burst VFX).
  - `UI_Overhead`: above the mat front/center `(0, matTopY + 8.0, -3.0)` for the stud-scaled rep / back-plate counter `BillboardGui`.
- **Collision / Physics Flags**:
  - ALL parts (including `MatRoot`): `Anchored = true`, `CanCollide = false`, `CanTouch = false`, `CanQuery = false`, `CastShadow = false` *(unlike G02/G06, players attack the **boss directly** from the `+`/`×` safe lanes to stack weight plates on the boss's back, so the mat itself must NOT intercept melee queries!)*.

### B. Native Play-Mode Animation Verification of `Boss_Gym_Exercise_PushUp` (CRITICAL)
Run Play-mode server verification on cloned skinned `Stage13/Boss` (`1.30x`) and `Stage15/Boss` (`0.85x`) (`HumanoidRigDescription`, WITHOUT `AnimationDriver` or `LocalMonsterKFS`):
1. **Verify `Boss_Gym_Exercise_PushUp` (`rbxassetid://77231489861661`)**:
   - Confirm **`HasARD = true`**, non-frozen bone motion, exact `lengthSec`, and `looped` status on BOTH `Stage13/Boss` and `Stage15/Boss`.
   - Sample 60+ Heartbeats across at least 1.5 full cycles at `1.0x` speed on BOTH rigs and measure:
     - World/local Y trajectory of `LeftHand`, `RightHand`, `LeftToeBase`/`LeftFoot`, `RightToeBase`/`RightFoot`, `Hips`, `Spine2`/`UpperTorso`, and `Head`.
     - **Exact prone floor contact**: Determine the exact `pushUpDownwardTrim` (or root Y offset above `matTopY`) so the boss's palms and toes plant cleanly on `G05PushUpMat` without hovering in mid-air or burying the face/chest through the floor!
     - **Exact shockwave & strain phase timestamps (`[0, 1]`)**:
       - `bottomNormalized`: normalized time where chest/upper torso reaches its lowest point (maximum push-up dip).
       - `impactNormalized`: normalized time where the palms push/slam hardest to launch the alternating `+` / `×` ground shockwave (ensure only ONE wave triggers per rep).
     - **Tail clearance**: Verify whether the boss's intact `Tail` bone/mesh clips severely into the mat or floor during the prone push-up cycle on B13 & B15, and record any clearance notes.
   - Recommend an escalating **`speedMult` progression across 5 reps** (e.g., Rep 1–2 rhythmic, Rep 3–4 brisk, Rep 5 manic frenzy) so players can clearly read the alternating `+` / `×` shockwave tempo.

### C. Back-Stacked Weight Plate Fit (`G03WeightPlate` × 1..3) & Top-Down Glacier Trial
1. **Mat Fit & Scaling (`Stage13/Boss` `1.30x` & `Stage15/Boss` `0.85x`)**:
   - Place `G05PushUpMat` on a simulated R=75 Glacier floor (`WH_RoyalIceTile`) near mid-arena (`matDist = 18` studs from center, `18/75` of `R`, facing `-Z` toward center so all 4 alternating `+` / `×` shockwave lanes have generous visual sightlines across the arena!).
   - Record recommended **`matScale`** (B13, B15, and general `bossScale` formula), **`matTopY`**, **`bossForwardOffsetZ`**, and **`pushUpDownwardTrim`**.
2. **Back-Stacked Weight Plates (1 → 2 → 3 Plates on Boss's Back)**:
   - Clone `ServerStorage.Prefabs.GymProps.G03WeightPlate` (1, 2, and 3 plates) and position/attach them flat on the boss's back (`mixamorig:Spine2` / `UpperTorso` bone or world-space back anchor) during the `Boss_Gym_Exercise_PushUp` cycle on BOTH `Stage13/Boss` (`1.30x`) and `Stage15/Boss` (`0.85x`).
   - Measure and record exact per-rig (or `bossScale`-scaled):
     - Target bone name (e.g. `mixamorig:Spine2`)
     - Local `CFrame` offset & Euler rotation so plates lie flat on the back facing upward (`+Y` in world while prone) without sinking into the torso or colliding with the tail
     - Recommended `plateScale` and vertical `stackSpacingStuds` between Plate 1, Plate 2, and Plate 3
     - Confirm all 3 stacked plates read unmistakably as "heavy gym plates piling onto the boss's back!" from the `40°` pitch / `48°` FOV top-down camera.
3. **Overload Crush Knockdown Visual Check**:
   - Confirm whether `Boss_Gym_Defeat_FallBack` (`124260347745807`) or transitioning straight into `Boss_Common_Knockdown_Loop` (`95498552425853`) reads better right after the 3rd plate crushes the boss mid-push-up on the mat.
4. **Cleanup, Save & Verify**:
   - Confirm ALL 11 pre-existing `GymProps` are completely unmodified.
   - Remove ALL temporary preview clones/markers from `Workspace`, restore Edit camera, and call `save_place`.
   - Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` (must exit `0`).

## 5. Acceptance Criteria
- [ ] `ServerStorage.Prefabs.GymProps.G05PushUpMat` exists with bottom-center floor pivot `(0, 0, 0)` facing `-Z` (head/front) / `+Z` (feet/rear), transparent `MatRoot` PrimaryPart, `MatRole` attributes (`Base`, `Border`, `Stripe`, `PalmPadL`, `PalmPadR`, `Accent`), `BossMatAnchor`/`VFX_PalmL`/`VFX_PalmR`/`VFX_BackLoad`/`UI_Overhead` attachments, and ALL parts `Anchored = true` + `CanCollide/CanTouch/CanQuery/CastShadow = false`.
- [ ] All 11 pre-existing `ServerStorage.Prefabs.GymProps` remain completely untouched.
- [ ] `Boss_Gym_Exercise_PushUp` (`rbxassetid://77231489861661`) verified natively (`HasARD = true`, non-frozen, without `LocalMonsterKFS`) on actual skinned `Stage13/Boss` and `Stage15/Boss`, with exact `lengthSec`, `looped`, `bottomNormalized`, `impactNormalized`, `pushUpDownwardTrim`, tail clearance, and recommended 5-rep `speedMult` curve recorded.
- [ ] Per-rig `matScale`, `matTopY`, `bossForwardOffsetZ`, and 1–3 back-stacked `G03WeightPlate` bone/offset/rotation/scale/spacing contract verified at `40°` pitch / `48°` FOV on Glacier R=75 and recorded in `## Delivery Record`.
- [ ] All temporary Workspace objects removed, Edit camera restored, Cloud Place saved (`save_place`), and `scripts/verify.ps1` exits `0`.
- [ ] `## Delivery Record` below is filled out completely and `Status` updated to `DONE`.

## Delivery Record
### Saved asset

Cloud Place 94325734099221, **version 207** (save_place, Saved). Blender 5.3.1 MCP generated the layered rounded geometry in memory. Studio reconstructed it as native parts in ServerStorage.Prefabs.GymProps.G05PushUpMat. Only this model was added. The original 11 retained their names, descendant counts and pivots. All previews were Play-only and removed. Edit Workspace was checked and camera CFrame, Focus and 70° FOV matched the initial snapshot.

- Identity floor pivot, head −Z, feet +Z. Scale-one X/Y/Z bounds **11.8 × 0.43 × 16.8**. MatRoot is transparent with PivotOffset (0,−0.1,0). All 97 parts passed anchored and collision/touch/query/shadow disabled checks. Visible roles total 21 Base, 17 Border, 27 Stripe, 5 each PalmPadL/R and 21 Accent.
- MatRoot attachments in floor coordinates face −Z. BossMatAnchor (0,0.43,0), VFX_PalmL (−3.1,0.43,−3), VFX_PalmR (3.1,0.43,−3), VFX_BackLoad (0,3.93,0), UI_Overhead (0,8.43,−3). The pad tops define matTopY. After preview, pad cylinders were thickened downward to 0.05 to keep Studio bounds aligned with their unchanged top faces.

### Native playback and wave timing

Play server, cloned skinned HumanoidRigDescription bosses, anchored body with identity PivotOffset, imported GetScale() multiplied by s = bossScale. Direct Animator:LoadAnimation on 77231489861661, no AnimationDriver or LocalMonsterKFS lookup. AnimationClipProvider returned a KeyframeSequence with AnimationRigData (**HasARD=true**), 47 keys, no markers. Both tracks returned **lengthSec = 1.5333333015441895**, **looped = true**. Each yielded 204 Heartbeats over 2.2 cycles at 1×. Untrimmed bone Y ranges in studs above the nominal floor follow. Each pair is left / right.

| Rig | Hand | ToeBase | Foot | Hips | Spine2 | Head |
|---|---|---|---|---|---|---|
| B13 | 2.3151–2.7624 / 2.3076–2.5702 | 3.6371–4.9143 / 3.1374–4.1056 | 5.1068–6.7222 / 4.7458–5.8560 | 5.0323–9.2295 | 5.1946–11.4667 | 5.9946–12.5925 |
| B15 | 1.5392–1.7142 / 1.4922–1.7084 | 2.0128–2.6011 / 1.7376–2.1792 | 2.9734–3.7329 / 2.7724–3.2555 | 2.8596–5.4564 | 3.3127–7.1947 | 3.6704–7.8212 |

- Both Spine2 minima occurred at **bottomNormalized = 1/46 = 0.02173913** (1/30 s). Use **impactNormalized = 45/46 = 0.97826087** (1.5 s). This is a motion-derived cue. A 30 Hz cyclic sweep found peak upward Spine2 acceleration during braking at frame 45 on both rigs (102.86 / 64.85 studs/s²). Palms remain braced, so there is no separate authored slam or measured force. Bottom follows impact across the seam by two frames.
- Recommend speedMult **[1.00, 1.10, 1.22, 1.38, 1.55]**. Start at phase zero. Emit once on crossing frame 45 per rep (+, ×, +, ×, +), keyed by rep index even across skipped frames. Do not fire again at bottom. Use the measured phase for marker authoring and the timing mirror in follow-up work.

### Placement and contact

Simulated WH_RoyalIceTile Glacier R=75, matDist=18, facing center. Use matScale = 2s, matTopY = 0.43 × matScale, bossForwardOffsetZ = 0. Start body center at BossMatAnchor + world Y × (10s − pushUpDownwardTrim). Use scaled attachment positions once.

| Rig | s | matScale | matTopY | pushUpDownwardTrim | Body Y above arena before pitch | plateScale | stackSpacingStuds |
|---|---:|---:|---:|---:|---:|---:|---:|
| B13 | 1.30 | 2.60 | 1.118 | 1.55 | 12.568 | 2.886 | 1.3585 |
| B15 | 0.85 | 1.70 | 0.731 | 1.04 | 8.191 | 1.887 | 0.88825 |

These are visual mesh fits. A fixed trim alone leaves toe lift at the dip. For the tested correction, let y be animated Spine2 Y in body space and clamp u to [0,1] from (y + 7.80536)/6.2721 on B13 or (y + 5.1873)/3.882 on B15. From the unpitched body frame apply local X rotation about (0,−8s,−2s(2.8+u)) by **(2.8° B13 or 2.3° B15) × (1−u) − 1.2° × u**. Recompute from baseline each frame. Hands travel toward −Z on extension and return over the pads at impact. Asymmetric foot motion allows slight individual toe lift or compression. No severe face, chest or tail penetration observed. Minimum intact Tail bounding-box clearance above pad height during the corrected sweep was **3.748 / 1.806** studs.

### Load and crush

- Follow mixamorig:Spine2.TransformedWorldCFrame.Position in mat coordinates after pitch. Use mat axes. Plate 1 center is (0, Spine2.Y + s × (h − 0.30u), Spine2.Z + 0.80s), h = 3.32 / 2.91. From that center apply **Rx(16° × u) × Translate(0,(j−1) × 1.045s,0) × Rz(90°)** for j=1..3. Scale each cloned G03WeightPlate to 2.22s. The disc axis is local X. It points up at impact and follows the back slope during extension. Spacing is along the stack normal.
- Ran each load through a cycle on both rigs. Minimum projected separation of first plate and Tail bounding boxes along their center line was 0.807 / 0.286 studs. At 40° pitch, 48° vertical FOV and 64 studs camera distance the red rims and individual gold bands were countable at 1, 2 and 3 on both rigs. Cyan targets, gold perimeter and front chevrons stayed distinct on ice.
- Release plates at crush and blend directly to **Boss_Common_Knockdown_Loop** (95498552425853). A 0.14 s preview crossfade held the prone silhouette with head Y peaking at 7.88 / 4.90 above the arena. Boss_Gym_Defeat_FallBack (124260347745807) rose to 23.23 / 14.13 and swung the head behind the anchor, breaking the crush pose.

**Verification** — powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 exited 0. StyLua, Selene, content checks and 1,384/1,384 Lune tests passed (131 files).

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`GPT-6.3 Astra`** (Codex with Roblox Studio MCP / Blender MCP)
```text
Read docs/tasks/TASK-297.md and docs/ASSET_SPEC.md (§1–§2) and execute strictly within TASK-297's Scope & Files and 3D Asset / Animation Contracts.
Use Roblox Studio MCP (`list_roblox_studios`, `execute_luau`, `screen_capture`, `save_place`; use Blender MCP first if connected, otherwise build high-craft multi-part geometry directly in Studio — zero manual Blender editing) to:
1. Build `ServerStorage.Prefabs.GymProps.G05PushUpMat` (bottom-center floor pivot `(0, 0, 0)`, head/front facing `-Z`, feet/rear facing `+Z`, transparent `MatRoot` PrimaryPart, `MatRole` attributes `Base`/`Border`/`Stripe`/`PalmPadL`/`PalmPadR`/`Accent`, `BossMatAnchor`/`VFX_PalmL`/`VFX_PalmR`/`VFX_BackLoad`/`UI_Overhead` attachments, and ALL parts `Anchored=true` + `CanCollide/CanTouch/CanQuery/CastShadow=false`). Do NOT modify any of the 11 pre-existing `GymProps`.
2. Verify native Play-mode playback (`HasARD = true`, non-frozen, without `LocalMonsterKFS`) of `Boss_Gym_Exercise_PushUp` (`77231489861661`) on actual skinned `Stage13/Boss` (`1.30x`) and `Stage15/Boss` (`0.85x`) rigs; record exact `lengthSec`, `looped`, `bottomNormalized`, `impactNormalized`, palm/toe mat-contact `pushUpDownwardTrim`, tail clearance, and recommended 5-rep escalating `speedMult` curve. (If `Boss_Gym_Exercise_PushUp` has `HasARD = false`, stop and report the blocker in Delivery Record.)
3. Verify mat scaling (`matScale`, `matTopY`, `bossForwardOffsetZ`), 1–3 back-stacked `G03WeightPlate` bone/offset/rotation/scale/spacing fit on both rigs, overload-crush knockdown transition (`Boss_Gym_Defeat_FallBack` vs `Boss_Common_Knockdown_Loop`), and `40°` pitch / `48°` FOV Glacier R=75 readability.
4. Remove all temporary Workspace clones/markers, restore Edit camera, call `save_place`, run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, fill in `## Delivery Record` in `docs/tasks/TASK-297.md`, and update `Status` to `DONE`.
Do NOT edit any Luau scripts under `src/`, tests under `tests/`, `.xlsx`/`.csv` files, `Boss.model.json`, or `default.project.json` (handled by TASK-298..300). Do NOT update `docs/HANDOFF.md` unless recording an unresolved Studio watchlist item.
```
