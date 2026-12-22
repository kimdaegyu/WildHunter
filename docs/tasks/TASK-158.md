# TASK-158 — 등장 컷신·애니메이션·동기화

- Owner: Codex
- Status: DONE
- Sequence: after TASK-157 · one writer at a time

## 1. Goal
등장 컷신·애니메이션·동기화

## 2. Scope & Files
BossCutsceneRules, AnimationContractRules, DungeonRuntimeDomain/Adapter, DungeonHudController, BossCutsceneDriver, Shared/Table, animation manifest, specs
### Out of Scope
Unrelated code, save field changes, publishing, commit/push, parallel edits. Preserve existing dirty files.

## 3. Reference
Local PenWorldRules, MobCollisionRules, ASSET_SPEC.md, Dungeon_Art_Production_Master.xlsx. No KDS import.

## 4. Specification & Data Contracts
Replace bench entirely. Excel BossCutsceneDataSheet situation→camera/group, BossAnimationDataSheet group→weighted clips, props and SFX. Avoid repeats. Intro held dual dumbbells + flex, unchanged defeat. Server instance/encounter selection and shared time, late arrivals, tutorial vs B1 and replays. Test data resolution and replay. Share grip targeting per model.

## 5. Acceptance
Deterministic tests for the cases above. Keep rules pure. Sync edited content. Full scripts/verify.ps1 exit 0. Visual playtests remain separate.

## 6. Handoff Prompt
```text
Codex: Implement docs/tasks/TASK-158.md only. Follow AGENTS.md and respect Out of Scope. Check docs/tasks/GYM-STATUS.md and existing diff first. Run powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 and report files, exit and totals. Leave high-token checks to user.
```
