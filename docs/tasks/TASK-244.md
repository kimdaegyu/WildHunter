# TASK-244: 3D World Signboards & Overhead `BillboardGui` Visual Unification (Deep Slate Action Pop v2)

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High`
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (1153/1153)
- **Pillar**: Idle
- **Depends On**: `TASK-238`

## 1. Goal (1-2 sentences)
Unify WildHunter's 3D world UI (`LobbySignboardController` Pen/Dummy signboards & Dungeon Portal landmark, `PenWorldController` companion/cage overhead labels, `DungeonHudController` / boss overhead labels) with the 2D HUD's **Deep Slate Action Pop v2** typography, thick dark outlines, gradient rarity/title text, and vibrant framed accents while strictly preserving Stud-based `BillboardGui` sizing.

## 2. Scope & Files
### Create / Modify
- `src/StarterPlayer/StarterPlayerScripts/Client/LobbySignboardController.client.luau` (upgrade Pen/Dummy 3D `SurfaceGui` signboards + Dungeon Portal landmark `BillboardGui` with display font, gradient title/cost text, crisp thick strokes, brighter gold/cyan inner highlight rim, and high-contrast CTA button styling)
- `src/StarterPlayer/StarterPlayerScripts/Client/PenWorldController.client.luau` (upgrade companion & incubating cage overhead `BillboardGui`s: display font, 5-grade gradient name text, gold-gradient `/s` income text, thick dark stroke, clean borderless float like `SampleUI.mp4` `00:24–00:28`)
- `src/StarterPlayer/StarterPlayerScripts/Client/DungeonHudController.client.luau` (if boss overhead `BillboardGui` is created client-side, unify its typography/stroke; otherwise check & leave server-owned labels untouched unless in scope)

### Out of Scope (Do NOT touch)
- `SignboardUiRules.luau` tier threshold math or `tests/unit/SignboardUiRules.spec.luau` expectations
- `ServerStorage/Prefabs/*` 3D geometry / Studio part positions
- Converting any `BillboardGui` to pixel offsets (MUST stay Stud-based `UDim2.fromScale(studsW, studsH)` per `docs/UI_GUIDELINES.md` Section 4!)
- Server idle/pen simulation or `PenWorkoutAdapter.luau`

## 3. Reference (Optional — KDS Reuse)
- None.

## 4. Specification & Data Contracts
1. **Mandatory Stud-Scaled `BillboardGui` Invariant (`docs/UI_GUIDELINES.md` Section 4)**:
   - Every `BillboardGui.Size` MUST remain `UDim2.fromScale(studsW, studsH)` (e.g. Portal `12 × 2.6`, Plot/Dummy `7.5 × 1.8`, Cage/Companion `5.5 × 1.5`). Never introduce `UDim2.fromOffset` on a `BillboardGui.Size`.
2. **3D Lobby Signboards (`LobbySignboardController.client.luau`)**:
   - Upgrade signboard header & cost typography to `UITheme.resolveFont("display")` (`FredokaOne`) with `UITheme.applyGradientText`:
     - Board Title -> `"Gold"` (Pen) / `"Exp"` or `"Primary"` (Dummy)
     - Upgrade Cost / Gold rate -> `"Gold"` (`strokeThickness = 3.5`)
   - Add a crisp top gloss highlight strip (`UITheme.applyGlossOverlay`) to signboard headers and upgrade CTA buttons (`PopButton` already upgraded by `TASK-238`, ensure consistent bold contrast on `SurfaceGui`).
   - Enhance corner accent pins (`SignBorderRig.corners`) with rounded corners (`UICorner`) + dark outline (`UIStroke`) so signboards match the arcade-bold frame clarity seen in `SampleUI.mp4` (`00:24–00:26`).
3. **Dungeon Portal Landmark & Companion/Cage Overheads (`PenWorldController.client.luau`, `LobbySignboardController.client.luau`)**:
   - Companion overhead `BillboardGui`:
     - Borderless floating layout (no muddy gray rectangle behind text).
     - Row 1: Rarity-colored gradient name (`Rare` / `Epic` / `Legendary` / `Mythic` / `Primary` via `UITheme.applyGradientText`, `strokeThickness = 3`) in `display` font.
     - Row 2: Crisp gold-gradient income readout (`+420/s`, `"Gold"`, `strokeThickness = 2.5`).
   - Incubating Cage overhead `BillboardGui`:
     - Crisp `display` font countdown (`02:14` / `READY!`), switching to pulsing `"Gold"` / `"Friend"` gradient text when ready to open.
   - Dungeon Portal landmark (`Underground Dungeon Gate`):
     - Use `display` font + bright `"Gold"` or `"Primary"` gradient + thick `3.5px` dark stroke + subtle cyan/gold subtitle badge so it reads as an intentional game landmark against the bright sky.
4. **Cleanup & Performance**:
   - Never create duplicate `UIGradient` / `UIStroke` instances on repeated refresh ticks; reuse existing children or replace cleanly.
   - Respect `ClientSettingsStore.get().reducedVfx` for any shimmer/pulse effects.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] All 3D `BillboardGui`s strictly keep Stud-based `UDim2.fromScale` sizing (`MaxDistance` preserved).
- [ ] Zero duplicated `UIStroke`/`UIGradient` instances on repeated state refreshes.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + `lune`).

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-244.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope. Do NOT update docs/HANDOFF.md.
Strictly preserve Stud-based UDim2.fromScale sizing on every 3D BillboardGui (never UDim2.fromOffset).
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Signboard -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-244.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
