# TASK-348 — Stop stationary field mobs from running in place

- **Owner**: Cursor (Grok 4.7 High)
- **Recommended Model**: Cursor (Grok 4.7 High)
- **Status**: DONE (MobMotionBuffer 11/11, Field 131/131, full 1615/1615, exit 0, Studio pending)
- **Pillar**: HackAndSlash

## 1. Goal
Waiting mobs retain Chase on the server. Choose Idle when their sampled XZ motion stops so they do not run in place.

## 2. Scope & Files
- src/ReplicatedStorage/Shared/Util/MobMotionBuffer.luau
- src/StarterPlayer/StarterPlayerScripts/Client/FieldMobController.client.luau
- tests/unit/MobMotionBuffer.spec.luau
- docs/tasks/TASK-348.md

### Out of Scope
No server, route, formation, packets, combat, animation asset, VFX, SFX, table, HUD or damage text changes. Preserve existing uncommitted work. No Studio edits, HANDOFF changes, commits or pushes.

## 3. Reference
Read AGENTS.md, docs/ARCHITECTURE.md (Field Mobs), docs/ASSET_SPEC.md and docs/kds-index.md. Use WildHunter modules only. SampleMovie/몬스터테스트1.mp4 5.65–7.0s and 몬스터테스트2.mp4 6.55–7.30s, 12.6–13.43s.

## 4. Specification & Data Contracts
1. Add pure MobMotionBuffer.isWalking(history: History, renderTime: number, wasWalking: boolean): boolean. Use the latest two distinct-time samples bracketing renderTime or the last pair during bounded extrapolation. Ignore Y and yaw. Require finite positive dt <= MAX_VELOCITY_SAMPLE_GAP_SEC. Return false on insufficient history, death, stale extrapolation or reset. Use squared XZ speed. Start at >= 1.0 stud/s, remain walking above 0.5 stud/s. These initial thresholds reject position jitter.
2. In presentMob use the helper only to choose Move vs Idle for a sampled Chase. Pass existing history and renderTime from renderMobs. Use visual.lastAnimState for hysteresis. Keep Attack sequence, marker connections, telegraph, pooling, death, LOD and world position intact. No new loops, per-frame tables or connections.
3. Do not restart clips every frame. Keep chase state on the wire and server.
4. TASK-351 lets a blocked sword or hammer hold position in the second row. When the mob waits for a slot, Chase can be stationary. Test Chase moving → Chase stationary with yaw jitter → Attack → Chase moving after the gap opens. Keep existing attack markers and the TASK-349/350 projectile code untouched.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] Test stationary Chase, turn in place, jitter, threshold equality, walk-stop-resume, 10/5 Hz samples, stale time, reset and death.
- [x] Cover the second-row wait and pursuit transition without stale movement across Attack or pool reuse.
- [x] Run MobMotionBuffer and Field filters then full verify.ps1 with exit 0.

MobMotionBuffer 11/11, Field 131/131, full 1615/1615 across 140 files, exit 0. Added 5 `isWalking` tests.

Studio pending separately. B15 waiting mobs should stand facing the hunter, resume running when pulled and still finish attacks. Check a second-row sword or hammer: approach uses Move, blocked wait uses Idle, attack permission uses Attack, then Move again after the front mob dies or the hunter moves. Confirm Attack markers, telegraph, weapon cue, LOD pause/resume, pool reuse and death knock still play.

## 6. Handoff Prompt (Copy & Paste)
```text
Cursor (Grok 4.7 High)에서 AGENTS.md와 docs/tasks/TASK-348.md를 읽고 TASK-348만 진행하세요.
TASK-351 서버 구현은 완료되었습니다. 2열 대기와 재추적 전환을 검증하고 서버 Chase 상태를 유지하세요. 실제 이동이 멈춘 일반몹의 제자리 달리기만 수정하세요. MobMotionBuffer 테스트를 먼저 추가하세요.
기존 미커밋 작업과 Out of Scope를 지키세요. Studio 편집, 다음 티켓, Cursor CLI, commit/push 금지.
powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter MobMotionBuffer -SkipContentCheck
powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Field -SkipContentCheck
powershell -ExecutionPolicy Bypass -File scripts/verify.ps1
전체 exit 0 확인 후 해당 티켓에 결과와 남은 Studio 확인 사항을 기록하세요.
```
