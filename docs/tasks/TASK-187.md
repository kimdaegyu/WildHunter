# TASK-187: Boss Telegraph Fill Angle, No Pink Pillar, Dash Trail, Stun Dizzy VFX, Blind Visibility, Chill Follow & B15 Clone Anim

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High`
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (verify.ps1 exit 0; 1008/1008 tests, 108 files)
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Fix six client/visual boss combat issues: misaligned charge telegraph fill rotation & pink detonation pillars, boss dash teleport feel (add dash trail & smooth fast dash), player stun dizzy VFX, B12 blind total-blackout tuning, B13 chill VFX following the player, and B15 first clone dash animation reliability.

## 2. Scope & Files
### Create / Modify
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/BossTelegraphController.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau`
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau` (only boss dash attributes/smooth dash, removing static `BossFreezeIceBlock`, and player stun end-time attribute if not already replicated)
- `src/ReplicatedStorage/Shared/Rules/BossPoseRules.luau` (if adding pure helper for telegraph angle delta or dash interpolation; optional)
- `tests/unit/BossPoseRules.spec.luau` (add pure test for fill rotation sign / dash easing if added)

### Out of Scope (Do NOT touch)
- Server damage formulas, B7/B8/B10/B11/B15 rule numbers (`BossGimmickRules`, `BossMultiStageRules`, `DungeonRuntimeDomain`) — handled in `TASK-186`.
- BillboardGui text removal & B12 HUD callout removal (`DungeonHudController.client.luau`) — handled in `TASK-188`.
- Localization CSVs, Excel sheets, or `ServerStorage.Prefabs`.

## 3. Reference (Optional — KDS Reuse)
- Reuse `BossCutsceneRules.computeDizzyStarOffset(elapsed, index, count, radius)` already used by `BossCutsceneDriver.luau` (lines 460-485) for the player stun dizzy star ring!

## 4. Specification & Data Contracts

### A. Charge Telegraph Fill Angle Bug & Remove Pink Detonation Pillars (User item #1)
1. **Fix fill rotation sign in `BossTelegraphController.luau` (`applyRecordTransform`)**:
   - Currently `baseAngle = math.atan2(record.baseDirX, record.baseDirZ)` and `curAngle = math.atan2(ndx, ndz)`, `deltaAngle = curAngle - baseAngle`, and then `rotate(baseDir.x, baseDir.z, deltaAngle)` is called.
   - Because `rotate(x, z, angle)` computes `(x*cos - z*sin, x*sin + z*cos)` while `atan2(x, z)` uses `(sin(theta), cos(theta))`, positive `deltaAngle` rotates in the **opposite** XZ direction from `recordBasisCFrame` (`staticParts`)!
   - Fix: call `rotate(baseDir.x, baseDir.z, -deltaAngle)` so `fill.piece.dirX/dirZ` always aligns 1:1 with `staticParts` (the outer rim/footprint) when rotating toward the target!
2. **Remove pink/accent vertical detonation pillars on ALL telegraph triggers**:
   - In `BossTelegraphController.luau` (`spawnBurst`):
     - Remove `takePillar(...)` and `burstPillarPool` pillar spawning completely so no vertical pink/accent cylinder pillar appears when any telegraph detonates.
     - Keep the ground rim ghost lift and white sparks (they read cleanly without obstructing the boss or arena).

### B. Boss Dash Smooth Motion + Client Trail (User item #2)
1. **Eliminate instant teleport on boss charge/lunge**:
   - In `DungeonRuntimeAdapter.luau` wherever a boss charge/dash updates `visual.bossX, visual.bossZ` via `BossPoseRules.computeArenaClampedLunge` (e.g., `P002` in `Present.fireStage` and charge patterns around lines 7734, 7768):
     - Set boss model attributes:
       - `visual.bossModel:SetAttribute("BossDashStartAt", now)`
       - `visual.bossModel:SetAttribute("BossDashEndAt", now + 0.30)`
     - In `renderBossTransform(visual, dt)`: when a dash is active (`now >= dashStart and now <= dashEnd`), lerp `targetX/targetZ` smoothly with fast EaseOutQuad from dash start to dash end over `0.28s` instead of snapping/teleporting or slow-drifting!
2. **Client-side Boss Dash Trail (`BossTelegraphController.luau`)**:
   - For each model in `trackedBossModels` (`BossArenaModel` tag):
     - Lazily attach a `Trail` named `"BossDashTrail"` to `bossModel.PrimaryPart` (with `BossDashTrailTop` at `(0, 4, 0)` and `BossDashTrailBot` at `(0, -2, 0)`, `Lifetime = 0.28`, `LightEmission = 0.85`, `FaceCamera = true`, warm crimson-gold gradient, `Enabled = false` by default).
     - In `onRender`: enable `BossDashTrail` whenever `now >= BossDashStartAt and now <= BossDashEndAt` (or when boss horizontal speed exceeds `45` studs/sec during combat), and disable when finished. Clean up on `unregisterBossModel`.

### C. Player Stun Dizzy VFX Above Head (User item #8)
- In `CombatController.client.luau` (or a small helper inside `CombatController.client.luau` / `BossTelegraphController.luau`):
  - Track when the local player's combat action state is `"Stun"` or `"RoarStun"` (already mapped at `CombatController.client.luau:3726-3729`).
  - While stunned, render a rotating ring of 5 bright yellow/gold Neon stars (`Size = Vector3.new(0.45, 0.45, 0.45)`, `Anchored = true`, `CanCollide = false`, `CanQuery = false`, `CanTouch = false`) orbiting above the local character's `Head` (or `HumanoidRootPart` + `Vector3.new(0, 3.2, 0)`) using `BossCutsceneRules.computeDizzyStarOffset(elapsed, index, 5, 1.35)`!
  - Immediately destroy/hide the dizzy VFX folder when stun ends, on character death/respawn, or on controller cleanup (zero leaked Instances).

### D. B12 'Red' Blind Pattern: Faintly Visible Instead of Pitch Black (User item #12)
- In `BossTelegraphController.luau` (`updateBlindVisual`):
  - Relax the extreme blackout values so the player can dimly see nearby silhouettes and telegraphs instead of pure black:
    - `Lighting.FogStart = 10`, `Lighting.FogEnd = 48`, `Lighting.FogColor = Color3.fromRGB(16, 14, 24)`
    - `Atmosphere.Density = 0.62`, `Atmosphere.Haze = 4.5`, `Atmosphere.Color = Color3.fromRGB(18, 16, 28)`
    - `ColorCorrectionEffect.Brightness = -0.18`, `Contrast = 0.12`, `Saturation = -0.45`
    - `BossBlindOverlay` border frames: `BackgroundTransparency = 0.48` (was `0.08`) and narrower edge vignette (`0.16` top/bottom, `0.18` left/right) so center vision remains dimly readable.
    - `BossBlindNearLight`: `Brightness = 2.0`, `Range = 18` (was `7`).

### E. B13 Chill VFX Follows Player Character (User item #13)
1. **Remove static world-coordinate freeze block**:
   - In `DungeonRuntimeAdapter.luau` (around lines 4473-4484): do NOT spawn the static anchored `BossFreezeIceBlock` part at the frozen world coordinate (it stayed stuck at the trigger spot).
2. **Attach player-following Chill VFX on client (`BossTelegraphController.luau`)**:
   - Watch `Players.LocalPlayer:GetAttribute("BossChillDebuff") == true` in `onRender` (and/or for all players in the arena if desired, at minimum for `LocalPlayer` and any player with `BossChillDebuff == true`).
   - While `BossChillDebuff == true` and the character has `HumanoidRootPart`:
     - Maintain a lightweight client-side frost aura (`ParticleEmitter` or orbiting translucent ice crystals + subtle cyan `PointLight` parented/CFrame-updated every `RenderStepped` to `root.CFrame`) that smoothly follows the character as they move.
   - Clean up immediately when `BossChillDebuff` becomes `false`/`nil`, on character removal, or on `BossTelegraphController.destroy()`.

### F. B15 First Clone Dash Animation Fix (User item #15)
- Root cause in `BossTelegraphController.luau` (`onRender`, `trackedClones` loop around lines 1873-1895):
  - `state.animMode = "Dash"` is set **before** checking whether `AnimationDriver.playClip(...)` actually succeeded! On the very first `P061` clone dash, the clone's `AnimationController`/`Animator` or clip may not be ready on the first tick, so `playClip` returns `false`, yet `state.animMode` is permanently locked to `"Dash"` and never retries!
- Fix:
  - Only set `state.animMode = "Dash"` when `played == true` (and similarly only set `state.animMode = "Idle"` when idle `playClip` returns `true`).
  - Before calling `AnimationDriver.playClip`, verify the clone has an `AnimationController` with an `Animator` (if missing on client, wait for next frame or create client-local `Animator` under `AnimationController`).
  - Also in `DungeonRuntimeAdapter.luau` (`Present.fireStage` for `P061`, line 6385): do NOT overwrite `CloneDashStartAt` if `clone.dashStartAt` was already set and `now >= clone.dashStartAt` (avoids resetting the dash mid-lunge on the first clone).

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] Pure test verifies fill rotation delta sign matches `CFrame.lookAt` direction (no mirrored/opposite angle).
- [ ] `BossTelegraphController.luau` has zero vertical detonation pillar spawning in `spawnBurst`.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + `lune`).
- [ ] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-187.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope. Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Boss -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-187.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
