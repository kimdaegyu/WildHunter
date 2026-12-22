# TASK-156 — 울타리 뒤쪽 확장 및 운동 지점

- Owner: Codex
- Status: DONE
- Sequence: independent of blocked TASK-155 · one writer at a time

## 1. Goal
울타리 뒤쪽 확장 및 운동 지점

## 2. Scope & Files
LobbyLayoutRules, LobbyWhiteboxAdapter, lobby specs, Studio plot and fence geometry
### Out of Scope
Unrelated code, save field changes, publishing, commit/push, parallel edits. Preserve existing dirty files.

## 3. Reference
Local PenWorldRules, MobCollisionRules, ASSET_SPEC.md, Dungeon_Art_Production_Master.xlsx. No KDS import.

## 4. Specification & Data Contracts
Keep entrance, pads, spawn, signs and width fixed. Extend depth ~30% away from door. Match bounds, ground, ten fence tiers and fallback. Place four dumbbell candidates on left and three squat candidates nearer cages as viewed from entrance. Stable local anchors for future gym. Test depth and door invariance.

## 5. Acceptance
Deterministic tests for the cases above. Keep rules pure. Sync edited content. Full scripts/verify.ps1 exit 0. Visual playtests remain separate.

## 6. Handoff Prompt
```text
Codex: Implement docs/tasks/TASK-156.md only. Follow AGENTS.md and respect Out of Scope. Check docs/tasks/GYM-STATUS.md and existing diff first. Run powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 and report files, exit and totals. Leave high-token checks to user.
```
