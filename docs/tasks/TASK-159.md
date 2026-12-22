# TASK-159 — 울타리 운동과 이동 통합

- Owner: Codex
- Status: DONE
- Sequence: after TASK-158 · one writer at a time

## 1. Goal
울타리 운동과 이동 통합

## 2. Scope & Files
PenWorldRules/Controller, IdleLoopAdapter, shared workout logic, assets, tests
### Out of Scope
Unrelated code, save field changes, publishing, commit/push, parallel edits. Preserve existing dirty files.

## 3. Reference
Local PenWorldRules, MobCollisionRules, ASSET_SPEC.md, Dungeon_Art_Production_Master.xlsx. No KDS import.

## 4. Specification & Data Contracts
Cosmetic from Lv1, one boss per exercise. Sync uid, exercise, point and start, equal probability, cooldown 30–60 s. Reserve approach, avoid paths, lock pose toward cages (curl 5–10) or door (squat 10–20). Hide exactly two ground props at active point, resize held props and restore on cancellation. Local close SFX. Cleanup on removal, upgrade, failed load and streaming. Use TASK-155 resolve at bounded cadence. Test schedule, repeats and release.

## 5. Acceptance
Deterministic tests for the cases above. Keep rules pure. Sync edited content. Full scripts/verify.ps1 exit 0. Visual playtests remain separate.

## 6. Handoff Prompt
```text
Codex: Implement docs/tasks/TASK-159.md only. Follow AGENTS.md and respect Out of Scope. Check docs/tasks/GYM-STATUS.md and existing diff first. Run powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 and report files, exit and totals. Leave high-token checks to user.
```
