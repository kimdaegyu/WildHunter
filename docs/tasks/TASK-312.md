# TASK-312 — Load floor comedy pools and select without replacement

Owner — Cursor (Grok 4.7 High). Ready. Preserve existing TASK-311 working changes.

## 1. Goal
Replace the B13/B15 pilot selection with the 15 authored pools. Default to first-clear mode until TASK-313 supplies party state.

## 2. Scope & Files
- src/ReplicatedStorage/Shared/Config/DungeonTableLoader.luau
- src/ReplicatedStorage/Shared/Rules/BossGymComedyRules.luau
- src/ServerScriptService/Server/Domain/DungeonRuntimeDomain.luau (selection context only)
- tests/unit/BossGymComedy{Rules,Domain}.spec.luau and tests/sim/BossGymComedy.spec.luau

### Out of Scope
Party state, saves, adapters, timing, VFX, grip/scale overrides, manual force commands, Studio, generated tables. Preserve unrelated changes.

## 3. Reference
docs/kds-index.md has no matching scheduler. Use docs/DATA_SCHEMA.md §12 and the synced DungeonDataSheet.BossComedyPool as the sole roster.

## 4. Specification & Data Contracts
- Strict pure Luau. Add BossGymComedyRules.parsePool(raw: string?): { ComedyPatternId }. Split on semicolons, trim, preserve order. Empty, unknown, duplicate, empty segments or >3 entries disable the pool. Assert all 15 real rows valid in tests.
- Add bossComedyPool: { BossGymComedyRules.ComedyPatternId }? beside bossMonsterId in loaded floor config. Pass it as ComedySelectContext.pool: { ComedyPatternId }? alongside candidateRoll. Add repeatClear: boolean? to this context. Replace pilot getCandidatePool lookup in both canSelectComedy and trySelectComedy with the supplied pool. Missing pool, tutorial or monster outside integer 101..115 disables automatic selection. Never mutate shared arrays.
- With usedCount == 0 and repeatClear ~= true choose pool[1]. For repeat clear, use existing injected roll r clamped to [0,1), nonfinite/missing defaults to 0. Size 1 always first. Size 2 index 1 if r < 0.70 else 2. Size 3 index 1 if r < 0.60, 2 if r < 0.80, else 3. Later draws in both modes use remaining[1 + floor(r * #remaining)] or nil if exhausted. Only consume on actual start.
- Preserve 12s AND (HP <=65% OR 35s), HP >15%, 40s after end, cap 3, action safety and B15 signature priority. Retain independent cheat access to all eight patterns.

## 5. Acceptance Criteria (Automated Tests Only)
Test first clear, 0.59999/0.60/0.69999/0.70/0.79999/0.80/1/NaN/Inf, exhaustion, malformed pools and cooldown boundaries. Assert exact 15 pools from serialized data, B1 only G02, all eight introduced by B9. Replace pilot-only assertions. Inject explicit small fixture pools for individual mechanics so all eight retain domain/sim coverage. Run focused BossGymComedy then full gate.

## 6. Cursor Handoff Prompt (Copy & Paste)
```text
Cursor Grok 4.7 High로 docs/tasks/TASK-312.md만 구현하세요. 기존 미커밋 변경을 보존하고 Out of Scope를 지키세요. powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 종료 코드 0과 변경 요약을 보고하세요. TASK-313은 시작하지 마세요.
```
