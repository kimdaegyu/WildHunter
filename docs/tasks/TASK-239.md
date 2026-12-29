# TASK-239: Dedicated UI Audio Polish (`UiHover` + Crisp Pop/Tick/Chime Cues)

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High`
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (1143/1143 tests, verify.ps1 exit 0)
- **Pillar**: Infra
- **Depends On**: `TASK-238`

## 1. Goal (1-2 sentences)
Upgrade WildHunter's UI audio cues in `SoundDataSheet.xlsx` by adding a lightweight `UiHover` tick cue and tuning UI click/open/close/error/reward cues with distinct pitch/volume/cooldown profiles so every hover, button press, and modal transition feels crisp and tactile instead of reusing combat whoosh/alarm sounds.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Table/SoundDataSheet.xlsx` (edit via Python `openpyxl` script or directly, then sync)
- `src/ReplicatedStorage/Shared/Table/SoundDataSheet.txt` (generated strictly via `scripts/sync-content.ps1 -TablesOnly`, never hand-edit)
- `tests/unit/SoundTableLoader.spec.luau` (assert `UiHover` and core UI cues exist, are `Category == "UI"`, `SpatialMode == "Global2D"`, enabled, and have valid cooldown/volume ranges)

### Out of Scope (Do NOT touch)
- `SoundManager.luau` playback engine or voice budget logic
- Combat / Boss / BGM rows in `SoundDataSheet.xlsx`
- Client UI controllers (already wired to `UiHover`/`UiClick`/`UiOpen`/`UiClose` in `TASK-238`)

## 3. Reference (Optional — KDS Reuse)
- None.

## 4. Specification & Data Contracts
1. **Add Row `Id = 53`, `SoundKey = "UiHover"`** in `SoundDataSheet.xlsx`:
   - `Category = "UI"`, `SpatialMode = "Global2D"`, `Enabled = 1`
   - `AssetId`: Use a verified Roblox ProSoundEffects / creator-accessible subtle UI tick/pop asset already working in `SoundDataSheet` or clean high-pitch short tick (`rbxassetid://9113651789` at `Volume = 0.22`, `PlaybackSpeedMin = 1.48`, `PlaybackSpeedMax = 1.56`, `Cooldown = 0.06`, `MaxConcurrent = 2`, `Priority = 12`, `FadeOut = 0.03`, `MaxDuration = 0.14`) so it is guaranteed playable on live servers with zero asset-permission errors, while sounding like a crisp light hover tick.
2. **Refine Existing UI Rows (`Id = 21..26`)** in `SoundDataSheet.xlsx`:
   - `21 UiClick`: crisp tactile pop (`Volume = 0.48`, `PlaybackSpeedMin = 1.06`, `PlaybackSpeedMax = 1.14`, `Cooldown = 0.05`, `MaxDuration = 0.22`).
   - `22 UiOpen`: lighter, brighter modal pop-in (`Volume = 0.36`, `PlaybackSpeedMin = 1.24`, `PlaybackSpeedMax = 1.30`, `Cooldown = 0.10`, `MaxDuration = 0.35`, `FadeOut = 0.08`).
   - `23 UiClose`: softer, slightly lower pop-out (`Volume = 0.30`, `PlaybackSpeedMin = 0.86`, `PlaybackSpeedMax = 0.90`, `Cooldown = 0.10`, `MaxDuration = 0.30`, `FadeOut = 0.08`).
   - `24 UiError`: distinct muted low thud/reject (`Volume = 0.45`, `PlaybackSpeedMin = 0.62`, `PlaybackSpeedMax = 0.68`, `Cooldown = 0.22`, `MaxDuration = 0.40`).
   - `25 Reward`: bright chime/sparkle feel (`AssetId = rbxassetid://9125641003`, `Volume = 0.65`, `PlaybackSpeedMin = 1.22`, `PlaybackSpeedMax = 1.30`, `Cooldown = 0.18`, `MaxDuration = 1.2`) — decoupled from Boss Telegraph Beep (`9119144736`).
   - `26 Upgrade`: keep `9125641003` (`Volume = 0.72`, `PlaybackSpeedMin = 1.04`, `PlaybackSpeedMax = 1.10`).
3. **Sync Rule (Mandatory)**:
   - Run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` to regenerate `SoundDataSheet.txt` from `SoundDataSheet.xlsx`. Never hand-edit `.txt`.
   - Do not modify any non-UI row (`Id` 1–20, 27–52, 99).

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `SoundDataSheet.xlsx` and generated `SoundDataSheet.txt` stay 100% synced (`scripts/verify.ps1` Excel check passes).
- [x] `tests/unit/SoundTableLoader.spec.luau` verifies `UiHover`, `UiClick`, `UiOpen`, `UiClose`, `UiError`, `Reward`, `Upgrade` load with valid `UI` category, `Global2D`, `Enabled == true`, and `Reward` no longer shares `BossTelegraph` asset id.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0. 1143/1143 tests.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-239.md and implement strictly within its Scope & Files and Data Contracts.
Edit SoundDataSheet.xlsx cleanly (e.g., via Python openpyxl) and run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` so SoundDataSheet.txt is generated automatically. Do NOT hand-edit SoundDataSheet.txt.
Do NOT modify anything listed under Out of Scope. Do NOT update docs/HANDOFF.md.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Sound -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-239.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
