# TASK-226: Cage Hatch Cutscene Preservation & In-Place Claim from Cages Tab

- **Owner**: Antigravity (`Gemini Neon`)
- **Recommended Model**: Antigravity `Gemini Neon`
- **Status**: DONE (1094/1094 PASS)
- **Pillar**: Idle

## 1. Goal (1-2 sentences)
Fix the capture cage hatch cutscene so non-target incubating cages stay visible instead of vanishing, and turn the `Cages` tab `Ready` badge into a clickable **`Claim` (`획득`)** button that closes the modal and plays the hatch reveal in place without moving the player camera.

## 2. Scope & Files
### Create / Modify
- `src/localization/WildHunter.csv` (add `Pen.Cages.Btn.Claim` = `Claim` / `획득`; run `scripts/sync-content.ps1 -LocalizationOnly`)
- `src/StarterPlayer/StarterPlayerScripts/Client/UI/PenModalView.luau` (make ready incubating slot pill a clickable `TextButton` invoking `onClaimEgg(uid)`)
- `src/StarterPlayer/StarterPlayerScripts/Client/PenRosterController.client.luau` (label ready slots with `Pen_Cages_Btn_Claim`, wire `onClaimEgg` to close modal, mark `NoCameraHatchUid`, and fire `HatchEgg`)
- `src/StarterPlayer/StarterPlayerScripts/Client/PenWorldController.client.luau` (hide ONLY the hatching target cage matching `slotIndex`, pass `skipCameraMove` when claimed from Cages tab)
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/CageHatchCutsceneDriver.luau` (support `skipCameraMove: boolean?` to keep current camera CFrame/FOV/CameraType and omit letterbox bars while playing cage wobble, pop VFX/SFX, beast reveal, and claim banner)

### Out of Scope (Do NOT touch)
- Cage selling logic/UI (`TASK-224` & `TASK-227`).
- Gym terminology bulk rename (`TASK-224`).
- Offline gold dumbbell pile (`TASK-227`).

## 3. Specification & Edge Cases
1. **Non-Target Cages Stay Visible**:
   - `hidePlotCages(plot, targetSlotIndex)` only hides the cage model whose `CageSlotIndex` attribute matches `targetSlotIndex` (falling back to hiding nothing if `targetSlotIndex == nil`, rather than wiping all cages).
   - World cages in other slots remain rendered throughout the hatch cutscene.
2. **Cages Tab `'획득'` (`Claim`) Button & No-Camera-Move Reveal**:
   - In `PenModalView.luau`, ready incubating slots display a green clickable `TextButton` (`Claim` / `획득`) instead of a passive `Ready` frame.
   - Clicking `Claim` on a ready slot closes the Pen modal, sets transient player attribute `NoCameraHatchUntil` (valid ~4s) and `NoCameraHatchSlotIndex` (or `NoCameraHatchEggUid`), and sends `HatchEgg` (`{ eggUid = uid }`).
   - When `PenWorldController` receives the `HatchEgg` response matching the no-camera claim, it invokes `CageHatchCutsceneDriver.play` with `skipCameraMove = true`.
   - When `skipCameraMove == true`, `CageHatchCutsceneDriver` does NOT switch `CameraType` to `Scriptable`, does NOT alter `Camera.CFrame` or `Camera.FieldOfView`, and skips black letterbox bars, while still executing the cage wobble, pop VFX/SFX, beast scale-in reveal, and top/bottom claim caption banner.
   - Normal world `ProximityPrompt` hatches continue using the full camera hero cutscene with other cages staying visible.

## 4. Acceptance Criteria
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly` succeeds.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content + `lune`).
