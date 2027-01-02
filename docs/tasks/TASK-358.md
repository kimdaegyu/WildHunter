# TASK-358 Integrate scoped resource loading and dungeon admission
- Owner / recommended model Codex GPT-6.3 Astra
- Status DONE (verify exit 0, 1651/1651 tests across 145 files)
- Pillar Infra

## 1. Goal
Connect TASK-357 to first join, tutorial and dungeon lifecycle in order. Preserve existing combat changes.
## 2. Scope & Files
Core ResourceManager, preload adapters, LoadingScreen and config, client resource controller, server ResourceManifest and ResourceAdmission, DungeonRuntimeAdapter and integration tests. Include PrefabRegistry and IdleLoopAdapter mirror lifetime, PenWorldController, FieldMobController and DungeonHudController transition cleanup, SoundManager, scripts/build_resource_maps.py and generated ResourceMaps.
### Out of Scope
Studio edits, standalone UI redesign, gameplay tuning, persistence, content changes and push.
## 3. Reference
docs/resources/README.md. No matching KDS resource coordinator.
## 4. Specification & Data Contracts
Server sends a sequence number and scoped typed assets to one client. Only the matching ready boolean before deadline permits server revalidation. Prepare before changing membership. Discard outstanding requests on supersession, death, exit or removal. Use PendingStage then ActiveStage and release zero-reference templates. Expose progress for the UI ticket.
## 5. Acceptance Criteria
Verify scoped ownership, failure/retry and stale completions. Run full gate. Record live checks separately.

20/20 Resource tests and 8/8 Preload tests passed. The integration suite uses Lune, mocked transport and content callbacks, real configuration tables and local test Instances. Studio live checks remain pending in docs/resources/README.md.
## 6. Handoff Prompt
```text
Codex GPT-6.3 Astra, implement docs/tasks/TASK-358.md within Scope and respect Out of Scope. Run powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 and report totals.
```
