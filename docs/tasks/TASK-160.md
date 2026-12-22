# TASK-160 — 통합 검증 및 인계

- Owner: Codex
- Status: DONE
- Sequence: after TASK-159 · one writer at a time

## 1. Goal
통합 검증 및 인계

## 2. Scope & Files
docs/GDD.md, ARCHITECTURE.md, DATA_SCHEMA.md, ASSET_SPEC.md, BOSS_CUTSCENE_CONTI.md, docs/tasks, regression specs
### Out of Scope
Unrelated code, save field changes, publishing, commit/push, parallel edits. Preserve existing dirty files.

## 3. Reference
Local PenWorldRules, MobCollisionRules, ASSET_SPEC.md, Dungeon_Art_Production_Master.xlsx. No KDS import.

## 4. Specification & Data Contracts
Record actual contracts and remaining art dependencies. Verify all gates, preserve pre-existing user changes. Pending user checks for extreme scales, 13 bosses, two clients, intro replay, upgraded plots, dismantle mid-workout. No publish.

## 5. Acceptance
Deterministic tests for the cases above. Keep rules pure. Sync edited content. Full scripts/verify.ps1 exit 0. Visual playtests remain separate.

## 6. Handoff Prompt
```text
Codex: Implement docs/tasks/TASK-160.md only. Follow AGENTS.md and respect Out of Scope. Check docs/tasks/GYM-STATUS.md and existing diff first. Run powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 and report files, exit and totals. Leave high-token checks to user.
```
