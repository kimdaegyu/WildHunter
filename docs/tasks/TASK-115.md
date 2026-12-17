# TASK-115: 2.25s Capture Cage Hatch Cutscene (HUD Hide, Input Lock, Camera Move, Escalating Wobble, Poof & Beast Reveal)

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: Idle

## 1. Goal (1-2 sentences)
Play a fun, high-impact ~2.25-second cutscene whenever the local player opens a ready Capture Cage in their 1F Pen — hiding all HUD/prompts, blocking all user movement and combat input until completion, smoothly sweeping the camera in with letterbox bars, shaking the cage through 3 escalating wobble beats, bursting it in a grade-colored Poof/Shockwave explosion as the newly tamed beast pops out facing the camera with a sleek Grade Reveal caption, and cleanly restoring camera, HUD, and controls.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/CageHatchCutsceneRules.luau` *(NEW — 100% pure Luau timeline evaluator: phase state machine `Approach -> Wobble -> PopReveal -> Settle -> Done`, 3-beat escalating wobble roll/hop/scale curve, camera offset/FOV interpolation, beat trigger edge detection, failsafe duration bounds)*
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/CageHatchCutsceneDriver.luau` *(NEW — self-contained cinematic director: hides all HUD via `FullSafeModalOwner = "Cutscene"` + `FullSafeModalOpen = true`, locks movement/combat/prompts via `ContextActionService` high-priority sink + `PlayerModule:GetControls():Disable()` + `InputLockedByCutscene = true` + `ProximityPromptService.Enabled = false`, spawns local cutscene cage + letterbox bars + reveal caption pill, drives `Scriptable` camera & escalating cage wobble, triggers grade Poof/Shockwave VFX + `CageWobble`/`CageOpen`/`CageRevealHigh` SFX + Beast pop-in reveal, and guarantees unconditional cleanup via watchdog/dungeon/respawn guards)*
- `src/StarterPlayer/StarterPlayerScripts/Client/PenWorldController.client.luau` *(listen to `IdleStateSync` for `lastAction == "HatchEgg" and actionOk == true and hatchedResult ~= nil`; suppress the newly hatched companion's world visual until the cutscene's `PopReveal` trigger callback fires so the beast never appears early; start `CageHatchCutsceneDriver.play(...)`; pass exact pad CFrame, monster prefab/grade, and reveal handler)*
- `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau` *(respect `LocalPlayer:GetAttribute("InputLockedByCutscene") == true` by forcing `WalkSpeed = 0` and ignoring attack/skill/dodge/special triggers while cutscene is active)*
- `src/StarterPlayer/StarterPlayerScripts/Client/SettingsController.client.luau` *(hide `topbarGui` / `gearButton` while `LocalPlayer:GetAttribute("FullSafeModalOwner") == "Cutscene"` so zero UI chrome remains on screen during the cutscene)*
- `tests/unit/CageHatchCutsceneRules.spec.luau` *(NEW — comprehensive Lune tests covering phase transitions, wobble beat events, pop event once-only trigger, FOV/camera continuity, scale curve, reduced-motion clamping, and invalid/NaN `dt` & duration clamping)*

### Out of Scope (Do NOT touch)
- Server persistence, `IdleSessionDomain`, `IdleLoopAdapter`, `CageCarryRules`, `PenIdleRules` — already completed in `TASK-113`.
- Pen GUI redesign (`PenModalView`, `PenRosterController`, `IdleHudController`) — already completed in `TASK-114`.
- Excel `.xlsx`/`.txt` files, `WildHunter.csv`, `LocalizationKeys.luau`, and atlases (already synced: `ConstDataSheet.CageHatchCutsceneDurationSec = 2.25`, `SoundDataSheet` `CageWobble` / `CageRevealHigh`, `Cutscene_Cage_*` localization keys).

## 3. Reference
- Design SSOT: `docs/PEN_GUI_AND_CAGE_SYSTEM_SPEC.md` (Section 3.4).
- Pre-Synced Constants & Audio:
  - `ConstDataSheet.CageHatchCutsceneDurationSec` = `2.25`
  - `SoundDataSheet` cues: `"CageWobble"` (`Id 35`), `"CageOpen"` (`Id 20`), `"CageRevealHigh"` (`Id 36`, play for `gradeId >= 4`)
- Pre-Synced Localization Keys (`LocalizationKeys.luau`):
  - `Cutscene_Cage_TamedTitle`, `Cutscene_Cage_BeastLine`, `Cutscene_Cage_DestPen`, `Cutscene_Cage_DestStorage`.
- Existing Client Helpers:
  - `VfxManager.spawnPoofCloud`, `VfxManager.playAt("VFX_Cage_Open", cf, { color = gradeColor })`
  - `CameraShakeDriver.triggerPreset` (optional micro rumble on pop when `cameraShake == true`)
  - `ClientSettingsStore.get()` (`reducedVfx`, `cameraShake`)

## 4. Specification & Data Contracts

### 4.1 `CageHatchCutsceneRules.luau` (Pure Luau — Zero Roblox Globals)
```luau
export type CutscenePhase = "Approach" | "Wobble" | "PopReveal" | "Settle" | "Done"

export type CutsceneConfig = {
    durationSec: number,        -- default 2.25, clamped 1.5..4.0
    approachEndU: number,       -- 0.155 (~0.35s)
    wobbleEndU: number,         -- 0.533 (~1.20s)
    revealEndU: number,         -- 0.778 (~1.75s)
    failsafePadSec: number,     -- 1.25 (hard watchdog = durationSec + 1.25)
}

export type CutsceneSample = {
    phase: CutscenePhase,
    u: number,                  -- clamped 0..1
    letterboxAlpha: number,     -- 0..1 (in during Approach, out during Settle)
    cameraBlendIn: number,      -- 0..1 (0 = player cam, 1 = hero framing)
    cameraFov: number,          -- 70 -> 56 -> 50 -> 64 -> 58 -> 70
    cageVisible: boolean,       -- true until PopReveal (u < wobbleEndU)
    cageRollDeg: number,        -- escalating wobble roll degrees (-26..+26)
    cageHopStuds: number,       -- vertical bounce height during wobble beats
    cageScale: number,          -- 1.0 -> swells to 1.16 right before pop
    cageGlowAlpha: number,      -- 0..1 intensifying core glow
    beastVisible: boolean,      -- true from PopReveal onward (u >= wobbleEndU)
    beastScale: number,         -- 0.05 -> 1.15 -> 1.0 easeOutBack pop-in
    beastHopStuds: number,      -- celebratory hop arc on reveal
    bannerAlpha: number,        -- 0..1 (in at u = 0.57, holds, fades out in Settle)
    wobbleBeatIndex: number,    -- 0 before wobble, 1..3 for the 3 escalating beats
    popped: boolean,            -- true when u >= wobbleEndU
    done: boolean,              -- true when u >= 1
}

function CageHatchCutsceneRules.defaultConfig(durationOverrideSec: number?): CutsceneConfig
function CageHatchCutsceneRules.evaluate(elapsedSec: number, config: CutsceneConfig, gradeId: number?): CutsceneSample
function CageHatchCutsceneRules.computeWatchdogSeconds(config: CutsceneConfig): number
```

### 4.2 Exact 4-Phase Kinematics & Cinematography (`CageHatchCutsceneRules` + `CageHatchCutsceneDriver`)
1. **Phase 1 — `Approach` (`u: 0.00 -> 0.155`, `0.00s -> 0.35s`)**:
   - `letterboxAlpha`: smoothstep `0 -> 1` (top & bottom black bars `7%` of screen height).
   - `cameraBlendIn`: cubic ease-out `0 -> 1`, smoothly gliding from `savedCameraCFrame` to heroic front-low-angle framing (`padPos + forward * 11 + Vector3.new(0, 3.8, 0)` looking at `padPos + Vector3.new(0, 2.2, 0)`). Choose `forward` facing toward the plot front gate / player side so the camera never clips into a back fence wall!
   - `cameraFov`: `70 -> 56`.
2. **Phase 2 — `Wobble` (`u: 0.155 -> 0.533`, `0.35s -> 1.20s`)**:
   - Divide wobble local progress `w` (`0..1`) into **3 escalating beats**:
     - **Beat 1 (`w: 0.00 -> 0.32`)**: `wobbleBeatIndex = 1`, `cageRollDeg = sin(t * pi * 2) * 12`, `cageHopStuds = sin(t * pi) * 0.35`, `cageScale = 1.0`. Trigger `SoundManager.playCue("CageWobble")` once on beat entry!
     - **Beat 2 (`w: 0.32 -> 0.65`)**: `wobbleBeatIndex = 2`, `cageRollDeg = sin(t * pi * 3) * 20`, `cageHopStuds = sin(t * pi) * 0.65`, `cameraFov` pushes `56 -> 50`. Trigger `SoundManager.playCue("CageWobble")` + small grade spark burst on beat entry!
     - **Beat 3 (`w: 0.65 -> 1.00`)**: `wobbleBeatIndex = 3`, rapid tremor `cageRollDeg = sin(t * pi * 8) * 26`, `cageScale` swells `1.0 -> 1.16`, `cageGlowAlpha -> 1.0`. For `gradeId >= 4` (Legendary/Mythic), intensify PointLight + vertical neon light pillar glow!
3. **Phase 3 — `PopReveal` (`u: 0.533 -> 0.778`, `1.20s -> 1.75s`)**:
   - On the **exact first frame** where `sample.popped == true`:
     - Destroy/hide local cutscene cage.
     - Spawn oversized grade-tinted **`VfxManager.spawnPoofCloud`** (radius `4.8` studs, tinted with `GradeDataSheet.ColorHex` blended with bright warm white) + **`VfxManager.playAt("VFX_Cage_Open", cf, { color = gradeColor })`** + expanding neon grade shockwave ring!
     - Play **`SoundManager.playCue("CageOpen")`**; if `gradeId >= 4`, ALSO play **`SoundManager.playCue("CageRevealHigh")`**!
     - Trigger short camera recoil punch (`FOV 50 -> 64 -> 58`; if `cameraShake == true and not reducedVfx`, slight damped camera jitter).
     - Invoke `onReveal()` callback so `PenWorldController` reveals the real hatched `Companion` visual right on the pad (or `CageHatchCutsceneDriver` reveals its local showcase beast clone when `destination == "Inventory"`), scaled by `sample.beastScale` (`0.05 -> 1.15 -> 1.0` `easeOutBack`) + `sample.beastHopStuds` (`sin(t * pi) * 1.4`) facing directly toward the camera!
   - Bottom-center **Grade Reveal Caption Pill** (above bottom letterbox bar, Style 1 `PanelInset` + `SlotGrade1..5` border):
     - Line 1 (gold): `Cutscene_Cage_TamedTitle` (`TAMED!`)
     - Line 2 (grade color): `Cutscene_Cage_BeastLine` (`Mythic · Ash Wyvern`)
     - Line 3 (emerald/muted): `Cutscene_Cage_DestPen` or `Cutscene_Cage_DestStorage` (`Deployed to Pen · +4.18K/s` / `Sent to Storage · +4.18K/s`).
4. **Phase 4 — `Settle` (`u: 0.778 -> 1.00`, `1.75s -> 2.25s`)**:
   - `letterboxAlpha` and `bannerAlpha` fade `1 -> 0`.
   - `cameraBlendIn` eases smoothly `1 -> 0` back to the player's normal follow camera CFrame, `cameraFov` returns `58 -> 70`.
   - At `u >= 1.0` (`sample.done == true`): run `finish()` cleanly!
5. **Input Lock, UI Hiding & Guaranteed Failsafe (`CageHatchCutsceneDriver.luau`)**:
   - **Start**:
     - If a cutscene is already active, finish/cleanup the previous one cleanly first (never leak locks or camera state!).
     - Set `LocalPlayer:SetAttribute("FullSafeModalOwner", "Cutscene")`, `LocalPlayer:SetAttribute("FullSafeModalOpen", true)`, `LocalPlayer:SetAttribute("InputLockedByCutscene", true)`.
     - Hide `ProximityPromptService.Enabled = false` and locally hide world `BillboardGui`s on the owned plot during the shot (save previous `Enabled` states and restore on finish!).
     - Bind `ContextActionService:BindActionAtPriority("WildHunterCageCutsceneSink", sinkAll, false, Enum.ContextActionPriority.High.Value + 50, ...)` sinking movement (`W/A/S/D`, `Space`, `Up/Down/Left/Right`), combat/interact (`E`, `Q`, `R`, `LeftShift`, `MouseButton1`, `MouseButton2`, `Thumbstick1`, `ButtonA/B/X/Y/R2/L2`).
     - Safely disable Roblox movement controls via `pcall` on `PlayerModule:GetControls():Disable()`.
   - **Finish / Interrupt Cleanup (idempotent)**:
     - Unbind `WildHunterCageCutsceneSink`; `pcall` `PlayerModule:GetControls():Enable()`; restore `ProximityPromptService.Enabled = true`; restore plot `BillboardGui` states; restore `CameraType = Enum.CameraType.Custom` and `FieldOfView = savedFov` (default `70`); destroy letterbox GUI & local cutscene models; clear `InputLockedByCutscene = false`; clear `FullSafeModalOwner = nil` & `FullSafeModalOpen = false` ONLY if `FullSafeModalOwner == "Cutscene"`; notify `PenWorldController` to un-suppress the hatched companion so it begins normal Pen roaming!
   - **Interrupt Guards**: Automatically call `finish()` if `elapsed >= computeWatchdogSeconds(config)`, if `LocalPlayer:GetAttribute("ActiveFloor")` becomes `> 0`, if `CharacterRemoving` fires, or if `script.Destroying` fires!
6. **Reduced VFX & Accessibility**:
   - When `ClientSettingsStore.get().reducedVfx == true`: skip extra spark bursts and camera jitter while preserving the clean camera move, cage wobble, single poof cloud, beast pop-in, and Grade Reveal caption.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/CageHatchCutsceneRules.spec.luau` verifies:
  - Exact phase transitions (`Approach -> Wobble -> PopReveal -> Settle -> Done`) across `0..durationSec`.
  - Escalating wobble beat indices (`1 -> 2 -> 3`) and peak roll amplitude progression (`12° -> 20° -> 26°`).
  - `cageVisible` flips `true -> false` and `beastVisible` / `popped` flip `false -> true` at exact `wobbleEndU`.
  - `beastScale` starts near `0.05`, overshoots (`> 1.0`) via `easeOutBack`, and settles at `1.0`.
  - `cameraFov` starts and ends at `70`, `letterboxAlpha` starts and ends at `0`.
  - `NaN`, negative `elapsedSec`, and extreme duration overrides clamp safely with `computeWatchdogSeconds(config) > config.durationSec`.
- [x] `CageHatchCutsceneDriver.luau` unconditionally restores camera, controls, prompts, and attributes on normal completion, watchdog timeout, dungeon entry, character removal, and destroy.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content checks + all `lune` tests).
- [x] Zero Roblox engine globals inside `Shared/Rules/CageHatchCutsceneRules.luau`.

## 7. Implementation Note
- `CageHatchCutsceneRules` evaluates the 2.25s timeline (`Approach -> Wobble -> PopReveal -> Settle -> Done`), 3-beat wobble, pop edge, and FOV/letterbox clamps. Watchdog is `duration + 1.25`.
- `CageHatchCutsceneDriver` hides HUD via `FullSafeModalOwner = "Cutscene"`, sinks movement/combat input, plays the camera/wobble/poof/reveal, and restores camera, prompts, controls, and attributes on completion, watchdog, dungeon entry, character removal, and destroy.
- `PenWorldController` starts the shot from `IdleStateSync` `HatchEgg` and holds the new companion until the reveal callback. `CombatController` zeroes movement and drops attacks while `InputLockedByCutscene` is set. `SettingsController` hides the top bar gear during the cutscene.
- `verify.ps1`: `PASS 673/673 (78 files)`. Localization keys stay `555`. Server, pen modal, Excel, and `WildHunter.csv` were not changed.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-115.md and docs/PEN_GUI_AND_CAGE_SYSTEM_SPEC.md (Section 3.4), then implement strictly within Scope & Files and Data Contracts.
Build pure `CageHatchCutsceneRules.luau` + Lune tests, self-contained `CageHatchCutsceneDriver.luau` (~2.25s cutscene: hide all HUD/prompts, lock user movement & combat input until end, smooth heroic camera move + letterbox, 3-beat escalating cage wobble + `CageWobble` SFX, grade-colored Poof/Shockwave explosion + `CageOpen`/`CageRevealHigh` SFX + beast pop-in reveal + Grade Reveal pill, smooth camera return, and guaranteed failsafe cleanup), and wire it cleanly in `PenWorldController`, `CombatController`, and `SettingsController`.
Do NOT modify server files, PenModalView/PenRosterController, Excel sheets, or WildHunter.csv.
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files and test summary concisely.
```
