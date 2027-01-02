# TASK-359 Dungeon entry progress and failure feedback
- Owner and recommended model Cursor Grok 4.7 High
- Status DONE (verify exit 0, 1653/1653 tests across 145 files)
- Integration review fixed premature 100% rounding and repeated failure notices. See [Studio results](../resources/INTEGRATION.md).
- Pillar Infra
- Escalation Codex after one failed verification retry

## 1. Goal
Show destination and confirmed fetch progress during TASK-358 admission. Keep the current encounter playable during a room switch.

## 2. Scope & Files
Create src/StarterPlayer/StarterPlayerScripts/Client/DungeonLoadingController.client.luau. Extend Shared/Rules/ResponsiveUiRules.luau and tests/unit/ResponsiveUiRules.spec.luau only for geometry. Add missing EN/KO keys in src/localization/WildHunter.csv and regenerate via scripts/sync-content.ps1 -LocalizationOnly. Read ResourceController.client.luau, docs/UI_GUIDELINES.md and responsive-roblox-ui.
### Out of Scope
No changes to networking, ResourceManager, loader logic, server, admission, combat, existing user diffs, Studio assets or HANDOFF. No new input lock or additional requests. Never edit generated files by hand.
## 3. Reference
docs/resources/README.md describes current readiness. No equivalent KDS admission HUD.
## 4. Specification & Data Contracts
- Observe LocalPlayer attributes ResourceBootFinished (boolean), ResourceLoading (boolean), ResourceTargetFloor (number), ResourceLoadedCount and ResourceTotalCount (numbers), ResourceFailed (boolean). Read initial state as well as changes. Coalesce updates so reset and prepare in one turn do not flash. Never write these attributes.
- Show only after ResourceBootFinished == true, while ResourceLoading == true and target > 0. For a lobby user show centered progress. When ActiveDungeonFloor > 0 show a compact nonblocking strip away from combat HUD. Previously active room can still deal damage. Do not hide danger indicators or intercept movement. No minimum time delaying combat.
- Pure function loadingProgress(done: number, total: number): number returns 0 for nonfinite or total <= 0 else clamp(done/total,0,1). Indeterminate state when total=0. At full fetch wait for server finish. Hide promptly on Finish/Leave. If ResourceFailed and not loading show a brief localized neutral failure/cancellation message, clear on retry. Do not imply success for missing optional assets.
- ResponsiveCanvas.create, DeviceSafeInsets, fitText, 1920x1080, minimum 20 design px. No bottom-right controls. Dispose watchers and any timer on teardown.
## 5. Acceptance Criteria
Check progress boundaries, resizing and safe zone geometry on documented phone, tablet, windowed and desktop cases. Verify localization and run full gate.
## 6. Handoff Prompt
```text
Cursor Grok 4.7 High, implement docs/tasks/TASK-359.md only. Follow AGENTS.md and Out of Scope. Preserve current changes. Run powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly if CSV changed, then powershell -ExecutionPolicy Bypass -File scripts/verify.ps1. On exit 0 mark TASK-359 DONE and report changed files, exit code and pass totals. No push.
```
