# TASK-341: Rotate attack opportunities among eligible field mobs

- **Owner**: Codex (GPT-6.3 Astra)
- **Recommended Model**: Codex (GPT-6.3 Astra)
- **Status**: DONE (Field 105/105, full 1576/1576, both exit 0)
- **Pillar**: HackAndSlash
- **Prerequisites**: TASK-340 DONE and reviewed

## 1. Goal
Prevent long waits at the formation gate while preserving committed attacks, safe navigation and TASK-339 limits. Start only after TASK-340 is verified and Cursor has stopped.

## 2. Scope & Files
### Create / Modify
- `src/ServerScriptService/Server/Domain/FieldMobDomain.luau`
- `src/ReplicatedStorage/Shared/Rules/FieldFormationRules.luau`
- `tests/unit/FieldFormationRules.spec.luau`
- `tests/sim/FieldSwarmScale.spec.luau`
- `tests/sim/FieldEncounters.spec.luau`
- This ticket for status and verification results.

### Out of Scope (Do NOT touch)
No change to attack or shot caps, weapon stats, hit windows, damage, route graph, spawn radii, safe areas, rewards or custom swarm behavior. Do not undo TASK-340 or make distant packs activate earlier. No changes to adapters, client, remotes, codecs, content, saves, bosses, Studio assets or docs/HANDOFF.md. Preserve unrelated working-tree edits.

## 3. Reference
See docs/ARCHITECTURE.md (Field Mobs), docs/tasks/TASK-339.md and docs/kds-index.md. FieldFormationRules.plan precedes FieldBudgetRules.grantAttacks. Waiting time at the second gate alone cannot help rejected formation candidates. Reuse these local rules. No external module needed.

## 4. Specification & Data Contracts
1. Reproduce first on B12 with createFloorSwarm, one living hunter (userId=1) at swarm.packs[2] anchor (observed x=0, z=128.4), zeroRng, 600 ticks at now=i*0.1 and dt=0.1, no player attacks. Review saw mobs 14/15/18 in range for 597/580/575 ticks with zero starts. Identify by runtime mobId and weapon, avoid hardcoding expected spawn order or counts.
2. Keep FieldFormationRules.plan(candidates: { Candidate }): { [number]: Slot } and Slot unchanged. Extend Candidate with optional ready: boolean? and waitSince: number? for backward compatibility. Default missing readiness to legacy eligibility and missing/invalid wait to no priority. Separate attack permission from stable flank geometry to avoid reassigning positions on every cooldown.
3. For each target and class retain winding attackers first. New starts per class <= max(0, cap - committed), cap = 4 melee or 3 ranged. Prefer eligible ready waiters by oldest finite waitSince, then distance, then mobId. Skip cooldown, out-of-range, protected and retreating candidates for new starts. Keep approaching mobs moving. Use current per-tick profile cache. Never interrupt an existing telegraph or drop a shot.
4. Start engageWaitAt on first eligible denial by either gate. Retain while still waiting, clear on attack start, death, loss/switch of target, sleep, return, or loss of eligibility. Track target identity through copy/reset paths. Avoid a permanent advantage after leaving range. Apply existing room grants and shot reservations before starting the attack. Preserve RNG order where targeting is unchanged.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] Add failing-first B12 regression. Count starts using attackSeq transitions. For each initially spawned ranged mob accumulating >=500 ready in-range ticks over 60s, require at least one start. Assert the fixture has real ranged contention and track per-mob maximum waiting streak, including end-of-run waits. Prevent vacuous passes by checking the affected ranged group gets turns.
- [x] Deterministic stationary groups with 5 melee and 4 ranged rotate under continuous contention. Verify wait priority, equal-time ties, cooldown exclusion, committed attacks, target switch, re-entry, death and party split. Keep formation, shot and room limits, safe pads and wake/clear tests.
- [x] Recheck TASK-340 routes for counts and motion cost. Attack ordering may change. Keep existing collision, swept charge and projectile regressions.
- [x] Strict pure Luau. Focused Field run and full scripts/verify.ps1 exit 0. No timing thresholds. Studio checks remain separate.

## 6. Handoff Prompt (Copy & Paste)
```text
Codex (GPT-6.3 Astra)에서 TASK-340 완료와 Cursor 종료를 확인하고 AGENTS.md 및 docs/tasks/TASK-341.md를 읽으세요.
B12 재현 테스트부터 작성하고 TASK-341 범위에서만 공격 기회 배분을 수정하세요. Out of Scope 및 기존 변경을 보존하세요.
powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Field -SkipContentCheck
powershell -ExecutionPolicy Bypass -File scripts/verify.ps1
통과 후 TASK-341만 DONE 처리하고 B12 개체별 공격 횟수와 대기 시간, 성능 비교, 검증 결과를 보고하세요. git push 금지.
```

## 7. Verification and balance notes

- TASK-340 review passed 1572/1572. With repeated profile resolution and duplicate party work restored in memory, four-run mean stepSwarm time across the four routes fell about 15–19% when caching was enabled. The earlier 53–60% estimate was not reproduced. Per-route peaks and encoded motion byte counts matched.
- The pre-fix B12 fixture failed. In the 60 s stationary replay the ranged group started 72 attacks before and 172 after. Peak concurrent ranged commitments stayed within three. The table tracks consecutive ticks with engageWaitAt set, sampled every 0.1 s. Pre-fix age could persist outside eligibility.

| Mob | Starts before | Starts after | Longest queued seconds after |
|---|---:|---:|---:|
| 8 | 23 | 19 | 0.7 |
| 9 | 23 | 20 | 0.7 |
| 12 | 1 | 21 | 0.6 |
| 13 | 23 | 20 | 0.7 |
| 14 | 0 | 21 | 1.1 |
| 15 | 0 | 20 | 0.6 |
| 16 | 1 | 17 | 0.4 |
| 17 | 1 | 17 | 0.5 |
| 18 | 0 | 17 | 0.6 |

Local Lune comparisons use four alternating repetitions of B1/B7/B12/B15 walks, 600 steps each. Times are mean aggregate stepSwarm milliseconds across the four floors. Motion counts are filtered payload bytes summed across viewers and floors. Peaks are maxima across floors. These figures exclude transport overhead and reliable projectile events.

| Party | TASK-340 → 341 ms | Motion bytes before → after | Peak engaged | Peak shots |
|---|---:|---:|---:|---:|
| 1 | 287 → 286 | 1,022,280 → 1,022,280 | 7 → 7 | 3 → 4 |
| 2 | 807 → 819 | 3,177,568 → 3,224,080 | 13 → 14 | 7 → 8 |
| 4 | 933 → 937 | 7,436,336 → 7,659,824 | 16 → 21 | 7 → 10 |

Pending Studio check at B12 center pack 2 and B15 split lanes. Assess sustained ranged pressure, dodge windows, flank motion and actual bandwidth before tuning. No changes to damage, cooldowns or caps.
