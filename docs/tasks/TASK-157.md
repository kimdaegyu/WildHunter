# TASK-157 — 보스 크기·꼬리·케이지 통합

- Owner: Codex
- Status: DONE
- Sequence: after TASK-156 · one writer at a time

## 1. Goal
보스 크기·꼬리·케이지 통합

## 2. Scope & Files
Shared/Table Excel, DungeonRuntimeAdapter, CombatController, PenWorldController, CageHatchCutsceneDriver, Boss presentation rules, Studio tails, tests and art workbook
### Out of Scope
Unrelated code, save field changes, publishing, commit/push, parallel edits. Preserve existing dirty files.

## 3. Reference
Local PenWorldRules, MobCollisionRules, ASSET_SPEC.md, Dungeon_Art_Production_Master.xlsx. No KDS import.

## 4. Specification & Data Contracts
BossScale by floor [1,.9,1.05,1.1,1.2,1.25,1.2,1.15,1.2,1.35,1.25,1.4,1.3,1.5,.85]. TutorialBossScale .75. PenBossScale [.5,.55,.6,.675,.75] * PenBodyScale [.9,1.1] for bosses only. Respect base scale, foot, hit radius, camera, props, unchanged attacks. Four tail types Round/Straight/CurlUp/Droop with tint, accent, TailScale. Strip on tame. Guarantee matching species from new boss cages, preserve rolled grade, save fields and old cages. Test grades, ids, scales, fallbacks. Runtime species currently 100/101, never substitute missing assets silently.

## 5. Acceptance
Deterministic tests for the cases above. Keep rules pure. Sync edited content. Full scripts/verify.ps1 exit 0. Visual playtests remain separate.

## 6. Handoff Prompt
```text
Codex: Implement docs/tasks/TASK-157.md only. Follow AGENTS.md and respect Out of Scope. Check docs/tasks/GYM-STATUS.md and existing diff first. Run powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 and report files, exit and totals. Leave high-token checks to user.
```
