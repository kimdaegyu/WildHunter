# TASK-313 — Freeze party first-clear status at boss start

Owner — Antigravity (Gemini Neon). Start only after TASK-312 passes and its editor stops.

## 1. Goal
Use repeat weights only when everyone participating at encounter start has cleared this floor.

## 2. Scope & Files
- src/ServerScriptService/Server/Domain/DungeonRuntimeDomain.luau
- src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau only if required for authoritative progress
- tests/unit/BossGymComedyDomain.spec.luau and tests/sim/BossGymComedy.spec.luau

### Out of Scope
Save schema, remotes, client, Studio, roster edits, timing and damage changes. Preserve the current working tree.

## 3. Reference
No equivalent in docs/kds-index.md. Reuse TASK-312 and existing IdleLoopAdapter.getHighestClearedFloor(userId) supplied to instance create/join.

## 4. Specification & Data Contracts
- Strict pure domain. Add FloorRuntimeState.comedyClearsByUser: { [number]: number }? and comedyRepeatClear: boolean? or use existing equivalent state. Store real server progression on successful create/join before accessibility defaults. Remove departing entries and clone maps in copyFloor. Never trust a client flag.
- Local helper isRepeatParty(floor: number, userIds: { number }, clears: { [number]: number }): boolean returns true only for a nonempty participant list where every value is finite, integral and >= floor. Missing data means first clear.
- Snapshot once at the successful startBossEncounter transition in both applyBossHit and the tick path. Use the actual encounter roster, including downed members still participating. Freeze through leave, late joins, down and revive. Reset on encounter teardown and recompute on retry using current progress. Pass comedyRepeatClear == true as repeatClear to trySelectComedy. No changes to eligibility, RNG cadence or network payloads.

## 5. Acceptance Criteria (Automated Tests Only)
Exercise both start paths. B6 roll 0.95 with clears [6,5] yields G03 even after the novice leaves. [6,6] yields G01. Verify solo, four members, missing/nonfinite, departure before start, newly created encounter, stale state isolation, no repeats and unchanged B15 priority. Full gate exit 0.

## 6. Handoff Prompt (Copy & Paste)
```text
Antigravity Gemini Neon으로 TASK-312 통과 후 docs/tasks/TASK-313.md만 구현하세요. 기존 변경을 보존하고 Out of Scope를 지키세요. powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 종료 코드 0과 변경 요약을 보고하세요.
```
