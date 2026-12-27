# TASK-188: Remove Boss Arena Gimmick/Boss Name Billboard Texts & B12 Pattern Hint Callouts

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High`
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (verify.ps1 exit 0; 1008/1008 tests, 108 files)
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Clean up visual clutter in boss arenas by removing floating world-space text billboards on the boss and boss gimmicks (including B6 `'Cover Rock'` and the boss overhead name) and removing B12 pattern hint banner texts (`'Face the boss'`, `'Look away'`, `'Enter the safe dome'`).

## 2. Scope & Files
### Create / Modify
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/DungeonHudController.client.luau`

### Out of Scope (Do NOT touch)
- Boss combat rules, damage formulas, telegraphs, or VFX (`TASK-186` and `TASK-187`).
- Field mob nameplates (`FieldMobController.client.luau`), lobby signboards (`LobbySignboardController.client.luau`), pen world nameplates (`PenWorldController.client.luau`), or dungeon gate signs outside the boss arena.
- Localization CSVs (`WildHunter.csv`) — keep keys intact so nothing breaks localization validation.

## 3. Reference (Optional — KDS Reuse)
- N/A.

## 4. Specification & Data Contracts

### A. Remove Boss Overhead Nameplate & Boss Arena Gimmick World Texts (User item #3)
In `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`:
1. **Boss overhead name (`BossNameplate`)**:
   - Do NOT attach `BossNameplate` (`attachBossBillboard(overhead, monster.nameKey)`) at lines ~1059 and ~1415 (leave `visual.nameGui = nil`, and remove unused `attachBossBillboard` if nothing else calls it so `selene` reports zero unused-variable warnings).
2. **Pure-text boss gimmick billboards — remove completely**:
   - `CoverRockHud` (B6 Gorilla `'Cover Rock'` text, around line 4726) — remove the `BillboardGui` creation.
   - `BrazierHud` (B13 Warmth Brazier text, around line 4105) — remove the `BillboardGui` creation.
   - `MovingSafeHud` (B15 Moving Safe Ring text, around line 4311) — remove the `BillboardGui` creation.
   - `BossCloneHud` (Boss Clone label text, around line 3572) — remove the `BillboardGui` creation (also remove unused `labelText` parameter or underscore it if unused for `selene`).
3. **Destructible gimmick billboards — remove text label, keep HP bar only**:
   - `PrisonWeakWallHud` (around line 3287): remove the `TextLabel` (`Boss_Gimmick_PrisonWeakWall`) and adjust `BillboardGui.Size` / `barBg` layout so only the clean HP progress bar remains (matching `WhiteSpearHud` style).
   - `FlowerHud` (around line 5039): remove the `TextLabel` (`Boss_Gimmick_CleanseFlower`) and adjust `BillboardGui.Size` / `barBg` layout so only the clean HP progress bar remains.
   - `WhiteSpearHud` (around line 3914): already has no text label (HP bar only) — keep as-is.
4. **Verify no other boss-arena gimmick `BillboardGui` with `TextLabel` remains** inside `DungeonRuntimeAdapter.luau` (only external `gateSignGuis` / portal prompts outside the arena should remain untouched).

### B. Remove B12 Pattern Description Callout Texts (User item #11)
In `src/StarterPlayer/StarterPlayerScripts/Client/DungeonHudController.client.luau`:
- Remove the `showCallout` listeners (around lines 2360-2375) for B12 pattern hint texts:
  - `BossGazeLookAwaySeq` → `BossGazeLookAway` (`"LOOK AWAY!"`)
  - `BossGazeLookAtSeq` → `BossGazeLookAt` (`"FACE THE BOSS!"`)
  - `BossEnterSafeDomeSeq` → `BossEnterSafeDome` (`"ENTER THE SAFE DOME!"`)
- Keep all non-B12 callouts and the B13 frost bar untouched.
- Ensure no unused local variables or callout table entries trigger `selene` warnings.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] Zero `BossNameplate`, `CoverRockHud`, `BrazierHud`, `MovingSafeHud`, or `BossCloneHud` text billboards created in `DungeonRuntimeAdapter.luau`.
- [ ] `PrisonWeakWallHud` and `FlowerHud` contain only HP bars (no `TextLabel`).
- [ ] `DungeonHudController.client.luau` no longer displays `BossGazeLookAway`, `BossGazeLookAt`, or `BossEnterSafeDome` callouts.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + `lune`).

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-188.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope. Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Boss -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-188.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
