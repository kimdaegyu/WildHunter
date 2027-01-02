# TASK-338: Differentiate fifteen lane encounters

- **Owner**: Cursor (Grok 4.7 High)
- **Recommended Model**: Cursor (Grok 4.7 High)
- **Status**: DONE (scripts/verify.ps1 exit 0, 1552/1552)
- **Pillar**: HackAndSlash
- **Prerequisites**: TASK-337 DONE

## 1. Goal
Use each existing floor shape and the common six weapon silhouettes. Keep boss access, equipment rewards and party rules.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Table/MonsterDataSheet.xlsx`
- `src/ReplicatedStorage/Shared/Table/DungeonDataSheet.xlsx`
- `src/ReplicatedStorage/Shared/Table/MonsterDataSheet.txt`
- `src/ReplicatedStorage/Shared/Table/DungeonDataSheet.txt`
- `tests/sim/FieldEncounters.spec.luau`
- `docs/GDD.md`
### Out of Scope (Do NOT touch)
Do not add game modes, change boss access, legacy IDs, zone art or economic values. Preserve B1 encounter counts for early progression. Keep saves, boss combat, prefab Rojo ownership, and existing uncommitted changes intact. No new modes.

## 3. Reference
See docs/ARCHITECTURE.md and docs/ASSET_SPEC.md. docs/kds-index.md checked, use the existing WildHunter implementations.

## 4. Specification & Data Contracts
Use content-pipeline. Preserve Normal1..3 IDs, StageX/NormalN paths and IsElite, drops, name keys, stats. Assign weapon IDs from TASK-337 in order Normal1/2/3/active elite. Keep B1 IDs 1,2,3,11. Center pathT sorted from entrance. L/R specify pack counts. Keep the first side approach away from bridge seams. Stagger pathT independently between 0.18 and 0.93. Place the elite nearest existing Left:Elite, keep Right:BuffShrine accessible, retain one elite. Maintain original per-monster total per floor by redistributing existing counts across 3–9 member groups. Never add a second guaranteed equipment roll.
B1 1/2/3/1 center .22,.50,.78 L4 R4 intro
B2 1/6/3/2 center .22,.64 L4 R5 flanking volleys
B3 1/5/2/7 center .18,.40,.63,.82 L4 R3 pincer
B4 5/2/3/7 center .25,.61 L5 R4 alternating assaults
B5 1/6/3/2 center .19,.49,.78 L3 R5 island crossfire
B6 1/2/4/2 center .22,.43,.61,.81 L3 R4 hub slams
B7 7/1/3/5 center .19,.55,.81 L5 R3 staggered charges
B8 1/5/6/2 center .28,.72 L5 R4 sharpshooter ambush
B9 1/2/6/7 center .19,.38,.60,.79 L4 R4 alternating guards
B10 5/2/4/2 center .21,.56,.79 L4 R4 choke defense
B11 1/4/3/2 center .20,.67 L4 R5 arcing fire
B12 1/6/4/3 center .17,.40,.62,.80 L3 R5 hub salvo
B13 2/1/6/2 center .18,.50,.81 L5 R3 shielded marksmen
B14 5/2/4/7 center .24,.44,.63,.82 L4 R3 heavy front
B15 1/2/3/7 center .18,.45,.66,.82 L4 R4 royal guard. To cover all six weapon types on B15, split off one variant each of 1501/1502/1503 using unused IDs 1521/1522/1523 and weapons 5/4/6. Reuse exact parent stats, stage path, name and drops, replace two originals each in side packs, never add to totals. Check icon/name and loader compatibility before using variants.
- Refresh GDD §6.2 with actual per-floor packs and no timer respawn on current sheets. Run powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] B1=66, B2–5=65, B6–15=69 authored mobs. Unique tactical combinations, valid FKs, one elite, unchanged weighted drop opportunity and HP sums. All-floor nonoverlap, safety, aggro, and clear tests pass.
- [x] Full scripts/verify.ps1 exits 0. Keep Studio play checks separate.

## 6. Handoff Prompt (Copy & Paste)
```text
Select Cursor (Grok 4.7 High). Read docs/tasks/TASK-338.md and AGENTS.md. Implement only this ticket after its prerequisites. Respect Out of Scope. No CLI delegation, no push, no routine HANDOFF edits.
Run powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Field -SkipContentCheck then powershell -ExecutionPolicy Bypass -File scripts/verify.ps1.
Only mark DONE after exit 0 and acceptance. Report changed files, totals and pending checks. Stop before next ticket.
```
