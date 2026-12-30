# TASK-253: Boss Action 3D/VFX Remaster — Crescent Slash Arcs, Powerful Charge Afterimage & Ground Wake, Boss2 P015 Eruption & Trail Overhaul

- **Owner**: Codex (`GPT-6.3 Astra`)
- **Recommended Model**: Codex `GPT-6.3 Astra` *(3D/VFX visual quality, crescent slash arcs, charge afterimage/wake/wind cone, ground eruption remaster, and 16-boss palette polish)*
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) if verification fails after 1 retry.
- **Status**: DONE (Telegraph 30/30, full verification 1191/1191 across 125 files, exit 0)
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Replace the low-quality blocky boss trails, untextured neon ribbons, and flat `WedgePart` ground eruptions in `BossTelegraphController.luau` with high-impact, action-packed 3D VFX inspired by high-tempo boss combat: **crisp crescent slash arcs & limb star glares** on melee strikes, **all-boss silhouette afterimages + V-shaped ground rupture wakes + front wind-shear cones** on charges, **3-stage multi-layered flame/energy eruptions** for Boss2 `P015`, and **exhaustion steam puffs** during post-charge punish windows.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/TelegraphVisualRules.luau` *(pure helper for striking-limb bone routing `resolveStrikeLimbName(patternCode, stageId)` and `ReducedVfx` particle/echo budgets — zero Roblox globals)*
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/BossTelegraphController.luau` *(overhaul `LimbFlashOnly`, `BossDashTrail` / `dashEcho`, `ChargeFissure`, `FissurePillar` / `DonutFissureBurst`, `LandingShadow`, and add exhaustion steam puffs on `BossExhaustedPant`)*
- `tests/unit/TelegraphVisualRules.spec.luau` *(unit tests for `resolveStrikeLimbName` and any new pure VFX budget helpers)*

### Out of Scope (Do NOT touch)
- Do NOT modify any server combat rules, hitboxes, or timings (`BossCombatFSM.luau`, `BossMultiStageRules.luau`, `BossPoseRules.luau`, `BossClipTimingConfig.luau`, `DungeonRuntimeDomain.luau`, `DungeonRuntimeAdapter.luau`, `BossPatternDataSheet.xlsx`).
- Do NOT modify `BossDebugTelegraphOverlay.luau`, `CheatRules.luau`, or `BossDebugTelegraphOverlay` delegation hooks in `BossTelegraphController.luau` (`TASK-251` Studio debug overlay must keep working untouched).
- Do NOT modify `Boss.model.json` or animation clips.

## 3. Specification & Visual Quality Contracts

### 3.1 Fix Limb Mapping & Replace Blocky `LimbFlashOnly` Ribbon (Action Melee Style)
- **Pure Limb Resolver** in `TelegraphVisualRules.luau`:
  ```luau
  function TelegraphVisualRules.resolveStrikeLimbName(patternCode: string, stageId: number): string
  ```
  - `N05` → `"LeftFoot"` (fallback `"Tail"`)
  - `N08` → `"LeftFoot"` (NOT `"Head"`!)
  - `N04` → `if stageId == 2 then "RightHand" else "LeftHand"` (NOT `"RightFoot"`!)
  - `N01`, `N02`, `N03`, `BasicAttack`, `P065` → `if stageId % 2 == 0 then "LeftHand" else "RightHand"`
- **Eliminate Blocky Neon Ball + 6-Stud Flat Rectangle**:
  - Remove the `3.4`-stud plain Neon sphere (`flash`), the `6`-stud offset `tip` part, the untextured `CurveSize = 3` `Beam`, and the `6`-stud wide untextured `Trail`.
- **Replace with 2 Crisp Action Layers**:
  1. **Anticipation Star Glare (`-0.25s .. 0s`)**: At the actual striking limb bone (`joint`), render a compact **4-point star flare** (crossed thin glowing neon/billboard glints) + tight directional spark emission (`ParticleEmitter` burst on flash peak).
  2. **Crescent Slash Arc (`elapsed >= 0`, `~0.22s` lifespan)**: At `HitStart` (`elapsed >= 0`), flash a **sleek, thin curved crescent/semi-circular slash arc** oriented to the boss's strike plane (`CFrame`), with a bright white inner core, boss palette `primary`/`accent` outer edge, and scattered spark particles that sweep/expand rapidly and fade out cleanly in `~0.22s` (never lingering as a static box!).

### 3.2 Powerful Boss Charge Overhaul (`P002`, `N06`, `P044`, `P002_Magma`, `P044_Hyper`, `N08`)
- **Delete `BossDashTrail` Completely**: Remove the `6`-stud tall untextured vertical rectangle `Trail` attached to `BossDashTrailTop`/`BossDashTrailBot` on `PrimaryPart`.
- **Replace with 4 High-Impact Charge Layers** (all tinted via `TelegraphVisualRules.resolveBossThemePalette(monsterId)` and respecting `ReducedVfx`):
  1. **All-Boss Silhouette Afterimage Echoes**: Upgrade `dashEcho` so **ALL 16 bosses** (not just `HeartStars`/`SolarFlame`) spawn translucent neon body-mesh afterimages every `0.045s` during dash/charge (capped at 5 live echoes, `Transparency` `0.58 -> 1.0` over `0.24s`; reduced to 2 echoes on `ReducedVfx`).
  2. **V-Shaped Ground Rupture Wake & Debris Plume**: As the boss dashes across the floor, spawn short-lived (`0.35s`) angled V-shaped energy/dust fins + rock/ember debris particles kicking outward to both sides along the boss's wake, leaving the ground feeling torn open.
  3. **Front Air-Break Wind Streaks / Cone**: Attach a subtle translucent forward wind-shear cone or 3 narrow tapered `Trail` streaks (`WidthScale` tapering `1 -> 0`, `Texture = rbxasset://textures/particles/smoke_main.dds`, thin `0.35`-stud width) around the boss's leading edge while dashing.
  4. **Braking Dust Burst & Exhausted Steam Puffs**:
     - When dash ends (`dashing` transitions `true -> false`), emit a crisp ground-skid dust/spark burst at the boss's feet.
     - When `BossSfx` receives `cueKey == "BossExhaustedPant"` (e.g., Boss2 `P002`, `P046`, `P044_Hyper`), spawn a temporary (`~2.4s`, cleaned up on `Cancel`/`End`/`Interrupt`/`clearAll`) rising **white exhaustion steam/sweat particle emitter** near the boss's head/shoulders so the charging punish window is unmistakably legible in 3D.

### 3.3 Boss2 `P015` & `DonutFissureBurst` 3-Stage Ground Eruption Remaster
- **Delete the 28-Wedge Radial Pinwheel & Stretched Ball**: Remove the raw `WedgePart` wheel and vertically stretched `PartType.Ball` pillar in `FissurePillar` / `DonutFissureBurst`.
- **Replace with 3 Crisp Stages** (reusing existing `TelegraphVfxAssets` — `ShockwaveRing`, `BurstShockwave4x4`, `DecalCrack`, `DecalScorch`, `DiscRadial`):
  1. **Telegraph (`elapsed < 0`)**: Ground crack/scorch disc (`DecalCrack` / `DecalScorch` / `DiscRadial` sized to exact `radius`, e.g., `10` studs for `P015`) + rising ember/heat-shimmer particles + bright core compression pulse at `-0.25s` so players can read the real blast boundary naturally.
  2. **Eruption (`0 <= elapsed <= 0.45s`)**: Multi-layered vertical flame/energy column (bright white inner cylinder + translucent boss-palette outer cone/column tapering upward) + rapidly expanding `ShockwaveRing` mesh + `BurstShockwave4x4` particle burst + 6–8 irregular rock/ember debris chunks arcing upward with gravity + brief `PointLight` flash (`0.18s`).
  3. **Aftermath (`elapsed > 0.45s`)**: Energy column **collapses and fades out cleanly within `0.45s`** (never frozen in place for 1.7s!), leaving only fading ground scorch/smoke until `hitEndServerTime`.
- For `DonutFissureBurst` (`P059`), render simultaneous eruption columns/debris rings across `[innerRadius, outerRadius]` (never a single thin expanding wave) so it stays distinct from `WaveWall3D`.

### 3.4 `LandingShadow` (`N07`) & `ChargeFissure` (`P002`, `N06`) Readability Polish
- **`LandingShadow`**: Use a high-contrast dark ground shadow disc (`DiscRadial` / dark charcoal gradient) + crisp outer rising gravel/dust ring matching `radius` so `N07`'s `16`-stud impact zone is legible against sandy/tan arena floors.
- **`ChargeFissure`**: Replace sparse floating wedges with a grounded scorched fissure strip + twin lateral dust/ember rails showing the actual corridor `width` (`12` studs for `P002`, `11` studs for `N06`) and `length`.

### 3.5 Cleanup & Mobile/ReducedVfx Safety
- Every temporary part, echo clone, steam emitter, or debris chunk MUST be tracked and destroyed cleanly on `destroyRecord`, `clearAll`, `destroy`, `CharacterRemoving`, or `ActiveDungeonFloor` change (zero Workspace leaks).
- Respect `ClientSettingsStore.get().reducedVfx` (halve particle rates & echo count while preserving attack direction, crescent flash, eruption radius, and exhaustion steam).

## 4. Acceptance Criteria (Automated Tests Only)
- [ ] `tests/unit/TelegraphVisualRules.spec.luau` verifies `resolveStrikeLimbName` for `N01`–`N05`, `N08`, `BasicAttack`, `P065`, and preserves all existing 16-boss palette & diegetic mode tests.
- [ ] `BossTelegraphController.luau` keeps `BossDebugTelegraphOverlay` hooks intact and passes `stylua` + `selene`.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + Excel/Localization checks + all `lune` tests).
- [ ] Zero Roblox engine globals inside `Shared/Rules/`.

## 5. Handoff Prompt (Copy & Paste into Codex)
> Select model: **`GPT-6.3 Astra`**
```text
Read docs/tasks/TASK-253.md and implement strictly within its Scope & Files and Visual Quality Contracts.
Do NOT modify anything listed under Out of Scope (no server combat rules/timings/FSM/Excel tables, no edits to BossDebugTelegraphOverlay.luau or its hooks, no Boss.model.json changes).
Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Focus on genuine visual quality: remove all untextured blocky neon ribbons/spheres (LimbFlashOnly, BossDashTrail) and raw WedgePart pinwheels (FissurePillar), and replace them with crisp crescent slash arcs, limb star glares, all-boss charge afterimage echoes + V-shaped ground rupture wakes + front wind streaks + exhaustion steam puffs, and a 3-stage multi-layered P015 ground eruption using TelegraphVfxAssets. Ensure 100% cleanup on clearAll/destroy and ReducedVfx scaling.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Telegraph -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-253.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
