# TASK-340: Reuse field combat profiles within each simulation tick

- **Owner**: Cursor (Grok 4.7 High)
- **Recommended Model**: Cursor (Grok 4.7 High)
- **Fallback Escalation**: Codex after one unsuccessful retry.
- **Status**: DONE (scripts/verify.ps1 exit 0, 1572/1572)
- **Pillar**: HackAndSlash
- **Prerequisites**: TASK-339 DONE

## 1. Goal
Reduce repeated work in stepSwarm without changing gameplay. TASK-339 review found four profile lookups per awake mob in common paths. A tick-local prototype reduced local simulation time by roughly 14–18% on the sampled routes. Treat this as a hypothesis to retest.

## 2. Scope & Files
### Create / Modify
- `src/ServerScriptService/Server/Domain/FieldMobDomain.luau`
- `tests/unit/FieldMobDomain.spec.luau`
- `tests/sim/FieldEncounters.spec.luau`
- This ticket for status and verification results.

### Out of Scope (Do NOT touch)
Do not change formation order, aggro thresholds, slot eligibility, RNG sequence, movement, damage, projectile logic, party limits, pack scheduling or TASK-341. No global cache, persistent swarm fields or production timing instrumentation. No changes to adapters, client, remotes, codecs, content, saves, bosses, Studio assets or docs/HANDOFF.md. Preserve unrelated working-tree edits.

## 3. Reference
See docs/ARCHITECTURE.md (Field Mobs), docs/tasks/TASK-339.md and docs/kds-index.md. Use the existing combatProfile(data, monsterId) and FieldBudgetRules.forParty. The LRU/TTL pattern at D:\KDefenceSimulator\src\ReplicatedStorage\Shared\Util\BoundedCache.luau is unnecessary for one tick.

## 4. Specification & Data Contracts
1. Preserve the exported stepSwarm(swarm, floorCfg, data, players, now, dt, rng) tuple. Inside each call use a fresh local {[number]: DungeonTableLoader.MobCombatProfile} and local profileFor(monsterId: number): DungeonTableLoader.MobCombatProfile. Resolve a missing key once via combatProfile(data, monsterId). Treat cached values as read-only. Key on monsterId because move speed and other attributes can vary for the same weapon.
2. Share this lookup across formation, attack admission, movement/attack execution and collision. Do not precompute for sleeping/dead mobs. Do not cache targets, slots or per-mob timers. Preserve custom swarm behavior and missing weapon fallback.
3. For authored packs compute the count of distinct eligible finite user IDs once and reuse one FieldBudgetRules.PartyBudget for pack and attack decisions. Preserve the separate activationHunters semantics, including safe pads. Keep zero-player sleep and custom swarm bypass. Do not reuse stale mob indexes or sleeping sets across materialization or lifecycle transitions.
4. Before edits capture the current working tree as the baseline, including uncommitted TASK-339. HEAD predates it. Use the FieldEncounters 600-step walk (dt=0.1, zeroRng, same lanes and full snapshot every sixth tick) for B1/B7/B12/B15 × 1/2/4 hunters before and after. Compare deterministic per-tick attack and shot events, position/state, peak live/engaged/in-flight and filtered motion bytes per viewer. Report any differences. Time only stepSwarm outside the domain with os.clock in a local Lune harness, four repetitions per case, report median cumulative ms and percent change = 100*(after-before)/before for positive baselines. Never assert timing or claim live FPS. Keep timing runs separate from normal CI.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] Repeated IDs reuse one resolution per distinct requested monsterId per tick. Verify with a test-scoped count (e.g. injected counting lookup on a cloned data table in an isolated custom swarm). Cover two IDs sharing a weapon with distinct speeds, changed data next tick, separate rooms and fallback.
- [x] Deterministic replay regression covers attack and projectile events and motion output. Keep existing Field tests including party transitions, sleep/wake, charge and 120/129 synthetic stress cases. Preserve existing assertions.
- [x] Strict pure Luau. Focused Field run and full scripts/verify.ps1 exit 0. No timing thresholds. Studio checks remain separate.

## 7. Verification
- Baseline captured on the uncommitted TASK-339 working tree before edits. HEAD was not used.
- Focused `scripts/verify.ps1 -Filter Field -SkipContentCheck`: 101/101, exit 0.
- Full `scripts/verify.ps1`: 1572/1572, exit 0.
- Local Lune harness (not CI): B1/B7/B12/B15 × 1/2/4, 600 ticks, dt=0.1, zeroRng, 4 reps. Median `stepSwarm` time fell about 53–60%. Attack/shot hashes, peaks, positions/state and filtered motion bytes matched the baseline on every case.
- Studio play checks remain pending and separate.

## 6. Handoff Prompt (Copy & Paste)
```text
Cursor (Grok 4.7 High)에서 AGENTS.md와 docs/tasks/TASK-340.md를 읽고 TASK-340만 구현하세요.
수정 전 현재 작업 트리의 TASK-339 상태로 기준값을 먼저 측정하세요. HEAD는 이전 버전입니다.
틱별 monsterId 전투 프로필 캐시와 유효 파티 예산 중복 계산 제거만 진행하세요.
명세의 Out of Scope와 기존 미커밋 변경을 지키고 공격 순서, 판정, 패킷, 데이터는 변경하지 마세요.
powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Field -SkipContentCheck
powershell -ExecutionPolicy Bypass -File scripts/verify.ps1
검증 통과 및 전후 동작 일치 확인 후 TASK-340만 DONE 처리하세요. 변경 파일, 테스트 수와 종료 코드, 층별·인원별 전후 시간과 이동 바이트, 전투 결과 비교를 보고하세요.
실패 시 한 번 재시도 후 미해결 사항은 Codex에 인계하세요. TASK-341 착수, Cursor CLI 위임, git push 금지.
```
