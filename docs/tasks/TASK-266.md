# TASK-266: Gym Capture Cage Placement Cutscene (Fly-In, Landing VFX/SFX & Taming-Start Staging)

- **Owner**: Codex (`GPT-6.3 Astra`)
- **Recommended Model**: Codex `GPT-6.3 Astra` *(3D cinematic staging, parabolic fly-in motion, landing squash-and-stretch, procedural VFX/lighting polish, and SFX choreography)*
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) if server/client sync or verification issues arise after 1 retry.
- **Status**: DONE (CagePlace 6/6, full verification 1260/1260 across 126 files, exit 0)
- **Pillar**: Idle

## 1. Goal (1-2 sentences)
Create a polished Capture Cage placement cutscene matching the visual quality of `CageHatchCutsceneDriver`: whenever a player places a Capture Cage into a Gym Pen slot (`PlaceCarriedCage`, `PlaceStoredCage`, or `PlaceStarterEgg`), show the graded cage flying in along a dramatic arc, slamming onto the pad with squash-and-stretch, VFX/SFX, and activating its taming aura with a reveal banner.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/CagePlaceCutsceneRules.luau` *(new pure-Luau timeline module)*
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/CagePlaceCutsceneDriver.luau` *(new 3D cutscene driver)*
- `src/ServerScriptService/Server/Adapters/IdleLoopAdapter.luau` *(include `placedResult` in snapshot feedback on `PlaceCarriedCage`, `PlaceStoredCage`, `PlaceStarterEgg`)*
- `src/StarterPlayer/StarterPlayerScripts/Client/PenWorldController.client.luau` *(trigger placement cutscene on `placedResult`, hide duplicate plot cage during playback, coordinate with `CageHatchCutsceneDriver`)*
- `src/localization/WildHunter.csv` *(add EN+KO placement banner keys, then run `scripts/sync-content.ps1 -LocalizationOnly`)*
- `tests/unit/CagePlaceCutsceneRules.spec.luau` *(new Lune unit test)*

### Out of Scope (Do NOT touch)
- `CageHatchCutsceneRules.luau` or `CageHatchCutsceneDriver.luau` behavior for hatching/claiming
- `PenRosterController.client.luau` (`Claim` keep-open behavior is owned by `TASK-265`; note `PenRosterController` already listens to `FullSafeModalOwner` via `hideForOtherOwner()`, so setting `FullSafeModalOwner = "Cutscene"` inside `CagePlaceCutsceneDriver` automatically closes the Pen modal cleanly when placing from the Cage Bag!)
- `IdleHudController.client.luau` or `CurrencyFeedbackRules.luau` (`TASK-265`)
- Boss arena boundary (`TASK-264`)
- Never hand-edit generated files (`WildHunter.rojo.csv`, `LocalizationKeys.luau`); edit `src/localization/WildHunter.csv` and run `scripts/sync-content.ps1 -LocalizationOnly`.

## 3. Reference (Optional — KDS Reuse)
- Mirror the architecture, safety locks, watchdog, letterbox/banner layout, and prefab cloning patterns of:
  - `src/ReplicatedStorage/Shared/Rules/CageHatchCutsceneRules.luau`
  - `src/StarterPlayer/StarterPlayerScripts/Client/Systems/CageHatchCutsceneDriver.luau`
  - `tests/unit/CageHatchCutsceneRules.spec.luau`

## 4. Specification & Data Contracts

### A. Pure Timeline Module (`CagePlaceCutsceneRules.luau`)
100% pure Luau (zero Roblox globals):
```luau
export type PlaceCutscenePhase = "Approach" | "FlyIn" | "Impact" | "Settle" | "Done"

export type PlaceCutsceneConfig = {
	durationSec: number,     -- default 2.05 (clamp 1.4..3.5)
	approachEndU: number,    -- default 0.14
	flyInEndU: number,       -- default 0.48
	impactEndU: number,      -- default 0.78
	failsafePadSec: number,  -- default 1.25
}

export type PlaceCutsceneSample = {
	phase: PlaceCutscenePhase,
	u: number,
	letterboxAlpha: number,     -- 0..1 smooth in during Approach, hold, fade out during Settle
	cameraBlendIn: number,      -- 0..1 cubicOut in Approach, 1 through Impact, smoothstep out in Settle
	cameraFov: number,          -- 70 -> 58 (Approach) -> 54 (FlyIn track) -> 62->56 punch (Impact) -> 70 (Settle)
	padRingAlpha: number,       -- 0..1 glowing placement target rune ring on pad before/during landing
	cageVisible: boolean,       -- false during Approach, true from FlyIn onward
	flyAlpha: number,           -- 0..1 parabolic flight progress during FlyIn (1 once landed)
	flyArcHeightStuds: number,  -- parabolic height arc peaking at ~11 studs mid-flight, 0 on/after Impact
	cageSpinDeg: number,        -- dynamic airborne tumble/spin easing to 0 at landing
	cageScaleX: number,         -- squash-and-stretch horizontal scale (widens to ~1.22 on landing impact, eases to 1.0)
	cageScaleY: number,         -- squash-and-stretch vertical scale (compresses to ~0.78 on impact, rebounds ~1.10, eases to 1.0)
	cageHopStuds: number,       -- tiny rebound hop (~0.45 studs) right after landing impact, settles to 0
	cageRollDeg: number,        -- damped settle wobble (+/- 10 deg -> 0) after impact
	cageGlowAlpha: number,      -- 0 during flight, surges to 0.75 (or 1.0 for Grade 4-5) on Impact, eases to steady taming glow ~0.55
	landed: boolean,            -- false before flyInEndU, true at/after flyInEndU (one-way transition)
	tamingActive: boolean,      -- true once impact rebound finishes (~u >= 0.56) signaling taming aura/banner ignition
	bannerAlpha: number,        -- fades in smoothly after landing impact, holds, fades out during Settle
	done: boolean,              -- true when u >= 1
}

function CagePlaceCutsceneRules.defaultConfig(durationOverrideSec: number?): PlaceCutsceneConfig
function CagePlaceCutsceneRules.computeWatchdogSeconds(config: PlaceCutsceneConfig): number
function CagePlaceCutsceneRules.evaluate(
	elapsedSec: number,
	config: PlaceCutsceneConfig,
	gradeId: number?
): PlaceCutsceneSample
```

### B. Server Feedback Payload (`IdleLoopAdapter.luau`)
1. Add `PlacedResult` type alongside `HatchedResult`:
   ```luau
   type PlacedResult = {
       uid: string,
       eggId: number,
       gradeId: number,
       slotIndex: number,
       hatchDurationSec: number,
   }
   ```
2. On successful `PlaceCarriedCage`, `PlaceStoredCage`, and `PlaceStarterEgg`:
   - Locate the newly added egg in `nextProfile.penEggs` (matching placed `uid`) and attach `placedResult = { uid = egg.uid, eggId = egg.eggId, gradeId = gradeId, slotIndex = egg.slotIndex, hatchDurationSec = math.max(0, egg.hatchReadyAt - egg.placedAt) }` to `feedback`.
   - Forward `outgoing.placedResult = feedback.placedResult` in `pushState` (right next to `outgoing.hatchedResult`).
   - Note: `PlaceStarterEgg` currently calls `placeStarterEgg(session)` without setting `feedback`; return `feedback` for `PlaceStarterEgg` as well so starter cage placement also gets the cutscene!

### C. 3D Cutscene Driver (`CagePlaceCutsceneDriver.luau`)
1. Exported API matching `CageHatchCutsceneDriver`:
   ```luau
   export type PlaceCutsceneRequest = {
       padCFrame: CFrame,
       startWorldPos: Vector3?,   -- optional launch origin (player HRP or elevated side-back arc if nil)
       gradeId: number,
       gradeColor: Color3,
       durationSec: number?,
       cameraForward: Vector3?,
       billboardRoot: Instance?,
       captionTitle: string,      -- e.g. "TAMING STARTED!" / "길들이기 시작!"
       captionCage: string,       -- e.g. "{grade} · {name}"
       captionDuration: string,   -- e.g. "Taming · {time}" / "길들이기 · {time}"
       onFinish: (() -> ())?,
   }

   function CagePlaceCutsceneDriver.isPlaying(): boolean
   function CagePlaceCutsceneDriver.finish()
   function CagePlaceCutsceneDriver.play(request: PlaceCutsceneRequest)
   ```
2. **Visual & Audio Choreography (Astra 6.3 Polish)**:
   - **Pre-landing (`Approach` + `FlyIn`)**:
     - Glowing grade-colored rune circle/pad ring pulses on `padCFrame` (`padRingAlpha`).
     - Real cloned cage prefab (`PrefabContractRules.resolveCagePrefabName(gradeId)`) launches from an elevated arc origin (player character position + up offset if within 60 studs, otherwise `padPos + back/side + Vector3.new(0, 14, 0)`) along the parabolic arc (`flyAlpha`, `flyArcHeightStuds`) with tumbling rotation (`cageSpinDeg`) and bright airborne trail/sparks (skipped when `reducedVfx == true`).
     - Play whoosh/throw SFX at `FlyIn` start (`SoundManager.playCue("SwingHeavy", { position = padPos })` or `"CageWobble"`).
   - **Landing (`Impact`, triggered once when `sample.landed` transitions false -> true)**:
     - Apply visible squash-and-stretch + damped wobble to the cage model (via per-part local offset scaling or pivot + `ScaleTo` harmonic pulse so mesh cages stay anchored flush to `padCFrame`).
     - Trigger impact VFX:
       - Expanding grade-colored ground shockwave cylinder ring (`GradeShockwave`)
       - Impact dust/poof cloud (`VfxManager.spawnPoofCloud(padPos + Vector3.new(0, 1.2, 0), 4.2, gradeColor:Lerp(Color3.fromRGB(255, 244, 220), 0.45))`)
       - Radial burst sparks (unless `reducedVfx`)
       - Grade taming aura activation: `VfxManager.playAt(VfxContractRules.resolveCageAuraVfx(gradeId), CFrame.new(padPos + Vector3.new(0, 1.5, 0)), { color = gradeColor })`
       - Grade 4–5 (Epic/Mythic): dramatic vertical grade light pillar surging upward on landing!
     - Trigger impact SFX:
       - Landing slam / taming ignite (`SoundManager.playCue("CageOpen", { position = padPos })`, plus `"CageRevealHigh"` for Grade 4–5).
     - Camera shake (`CameraShakeDriver.triggerPreset("Light")` + brief jitter when `cameraShake and not reducedVfx`).
   - **Banner & Letterbox**:
     - Use `ResponsiveCanvas.create(playerGui, "WildHunterCagePlaceCutscene", { displayOrder = 100, resetOnSpawn = false, replaceExisting = true })` with matching top/bottom cinematic letterbox bars and `GradeReveal`-style 3-line bottom panel (`Active = false`).
   - **Safety & Cleanup (Mandatory)**:
     - Identical lock/restore guarantees as `CageHatchCutsceneDriver`: `FullSafeModalOwner = "Cutscene"`, `FullSafeModalOpen = true`, `InputLockedByCutscene = true`, disable `PlayerModule` controls + `ContextActionService` sink + `ProximityPromptService`, hide/restore `billboardRoot` billboards, watchdog `task.delay`, abort on `ActiveFloor`/`ActiveDungeonFloor` > 0 or `CharacterRemoving` or `script.Destroying`, destroy temporary `Folder` + `Canvas` + connections cleanly on exit.

### D. Client Wiring (`PenWorldController.client.luau`) & Localization (`WildHunter.csv`)
1. Add EN+KO keys to `src/localization/WildHunter.csv` (and run `scripts/sync-content.ps1 -LocalizationOnly`):
   - `Cutscene.Cage.PlaceTitle`: `TAMING STARTED!` / `길들이기 시작!`
   - `Cutscene.Cage.PlaceDuration`: `Taming · {time}` / `길들이기 · {time}`
2. In `PenWorldController.client.luau`:
   - Read `placedResult` when `row.lastAction` is `"PlaceCarriedCage"`, `"PlaceStoredCage"`, or `"PlaceStarterEgg"` and `row.actionOk == true`.
   - Deduplicate played UIDs (`placeCutscenePlayedUids[uid]`) so snapshot resends never replay the cutscene.
   - If `CageHatchCutsceneDriver.isPlaying()`, finish it cleanly before starting `CagePlaceCutsceneDriver.play(...)` (and vice versa if hatch starts while place is playing).
   - Hide the target slot's live plot cage (`hidePlotCages(plot, slotIndex)`) during the placement cutscene so the flying cutscene cage doesn't overlap a stationary duplicate cage on the pad; restore in `onFinish`.
   - Format `{time}` cleanly using existing duration formatting (e.g. `mm:ss` or `Xh Ym` / `{sec}s`).

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `tests/unit/CagePlaceCutsceneRules.spec.luau` covers:
  - Default config values, extreme duration clamping (`1.4..3.5`), watchdog > duration, NaN/Inf guards.
  - Exact phase transitions (`Approach` -> `FlyIn` -> `Impact` -> `Settle` -> `Done`).
  - `cageVisible` false in `Approach`, true from `FlyIn` onward; `flyArcHeightStuds` peaks > 0 mid-flight and returns to 0 at landing.
  - `landed` transitions false -> true exactly once at `flyInEndU` and stays true.
  - Squash-and-stretch (`cageScaleY < 1` & `cageScaleX > 1` on landing impact) settles back to `1.0` in `Settle`/`Done`.
  - Grade 4–5 produces stronger `cageGlowAlpha` peak than Grade 1–3.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly` succeeds cleanly.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content checks + `lune`).
- [ ] Zero Roblox engine globals inside `Shared/Rules/`.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`GPT-6.3 Astra`** *(in Codex — run AFTER `TASK-265` finishes so only 1 agent edits the working tree at a time)*
```text
Read docs/tasks/TASK-266.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope. Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
After editing src/localization/WildHunter.csv, run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly`.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter CagePlace -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-266.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
