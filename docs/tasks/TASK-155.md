# TASK-155 — Pen soft collision

- Owner: Cursor CLI · Grok 4.7 High
- Status: DONE
- Sequence: first · one writer at a time

## 1. Goal
Pen soft collision

## 2. Scope & Files
Shared/Rules/PenCollisionRules.luau + tests/unit/PenCollisionRules.spec.luau ONLY
### Out of Scope
Unrelated code, save field changes, publishing, commit/push, parallel edits. Preserve existing dirty files.

## 3. Reference
Local PenWorldRules, MobCollisionRules, ASSET_SPEC.md, Dungeon_Art_Production_Master.xlsx. No KDS import.

## 4. Specification & Data Contracts
Create pure resolve(bodies: {Body}, zones: {Zone}): () mutating XZ in caller-owned array. Body={x:number,z:number,radius:number,fixed:boolean,minX:number,maxX:number,minZ:number,maxZ:number,zone:number?}. Zone={x:number,z:number,radius:number}. Deterministic 2-4 passes. Clamp to each body's supplied center bounds. Soft pair minimum distance .75*(r1+r2), equal correction or full if other fixed. Exclude zones by radius + .75*body radius except own 1-based zone. Never move fixed. Coincident centers deterministic. Test overlaps, edges, immovable workouts, assigned zones and 13 agents. No adapter changes.

## 5. Acceptance
Deterministic tests for the cases above. Keep rules pure. Sync edited content. Full scripts/verify.ps1 exit 0. Visual playtests remain separate.

## 6. Handoff Prompt
```text
Cursor CLI · Grok 4.7 High: Implement docs/tasks/TASK-155.md only. Follow AGENTS.md and respect Out of Scope. Check docs/tasks/GYM-STATUS.md and existing diff first. Run powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 and report files, exit and totals. Leave high-token checks to user.
```
