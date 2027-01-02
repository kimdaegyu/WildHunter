# TASK-351 — Allow blocked melee mobs to attack from the second row

- **Owner**: Codex (GPT-6.3 Astra)
- **Recommended Model**: Codex (GPT-6.3 Astra)
- **Status**: DONE (Field 131/131, full 1610/1610, exit 0, Studio pending)
- **Pillar**: HackAndSlash

## 1. Goal
Reduce shoving around a stationary hunter in 영상1.mp4. Preserve normal approach on open ground.

## 2. Scope & Files
- src/ServerScriptService/Server/Domain/FieldMobDomain.luau
- tests/sim/FieldSwarmScale.spec.luau
- docs/ARCHITECTURE.md and this ticket

### Out of Scope
No attack stat, damage, hit cone, timing, cap, separation, routing, projectile, network or Studio changes. TASK-348 owns the client animation follow-up.

## 3. Reference
TASK-350 B15 probe, docs/ARCHITECTURE.md, existing FieldFormationRules and FieldBudgetRules.

## 4. Specification & Data Contracts
1. Index live awake melee pack members per eligible hunter inside min(native range, 6.5). Compute eligibility before movement so row two cannot create a third row.
2. Sword and hammer only. Project a normal stand point on the hunter-to-mob ray at AttackRange. If a closer front member is within the 4.5 stud separation radius of that point, use AttackRange + HitRadius / 2 for attack entry. The current limits are 7.75 and 8.5 studs.
3. Reuse that decision for formation, room budget and chase versus attack this tick. Retain normal hit-time validation. Reevaluate the approach on subsequent decisions.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] Boundary, unblocked, other target, ranged blocker, no third row, dead blocker, cooldown hold, dodge and resumed pursuit.
- [x] B15 14-hammer test at 10 Hz, two seconds of settling then eight measured seconds. Mean path 26.41 to 2.42 studs, hits 35 to 31, at most four active melee windups. The moving-hunter regression checks pre-separation distance for route intent.
- [x] Field 131/131, full 1610/1610 across 140 files, exit 0.

Pending Studio check after TASK-348. Compare a solo sword, two packed rows and opening a gap by killing the front mob. Run away and verify pursuit.

## 6. Handoff Prompt (Copy & Paste)
```text
Codex (GPT-6.3 Astra)에서 AGENTS.md와 docs/tasks/TASK-351.md를 읽고 조건부 2열 공격을 검수하세요.
Out of Scope 및 기존 미커밋 작업을 보존하고 TASK-348 클라이언트 작업은 분리하세요.
powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Field -SkipContentCheck
powershell -ExecutionPolicy Bypass -File scripts/verify.ps1
전체 exit 0 확인 후 Studio 확인 사항을 별도로 기록하세요. commit/push 금지.
```
