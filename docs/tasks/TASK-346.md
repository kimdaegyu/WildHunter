# TASK-346: Consolidate field hit feedback during wide cleaves

- **Owner**: Cursor (Grok 4.7 High)
- **Recommended Model**: Cursor (Grok 4.7 High)
- **Status**: DONE (CombatFeel 32/32, full 1601/1601, exit 0)
- **Pillar**: HackAndSlash
- **Prerequisites**: TASK-345 DONE and reviewed

## 1. Goal
Make an individual hit readable while preventing effects and sounds from stacking across a crowd.

## 2. Scope & Files
### Create / Modify
- `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau`
- `src/ReplicatedStorage/Shared/Rules/CombatFeelRules.luau`
- `tests/unit/CombatFeelRules.spec.luau`
- This ticket for verification results.

### Out of Scope
No new remote or payload fields, no combat timing or damage changes, no added camera shake, hitstop, FOV punch, music or asset IDs. Preserve boss, dummy, PvP, dodge, HUD, TASK-342–345 and all current uncommitted changes. No Studio edits or docs/HANDOFF.md updates.

## 3. Reference
See docs/ARCHITECTURE.md (Field Mobs), docs/ASSET_SPEC.md and docs/kds-index.md. Use existing WildHunter modules. No external port.

## 4. Specification & Data Contracts
1. Inspect onHitBroadcast and prediction first. DungeonRuntimeAdapter emits a field event per victim with isFieldMob, attackerUserId, position, fx/fz, damage, moveSlot and isCritical. No per-hit monsterId or kill flag is guaranteed. Do not infer target identity from proximity.
2. Add a pure CombatFeelRules.fieldImpactDecision(now: number, lastCueAt: number?, lastSparkAt: number?, crit: boolean, reduced: boolean): { sound: boolean, spark: boolean }. Use an injected monotonic clock. For confirmed local positive field hits only, allow one existing impact sound per 0.08 s and one pooled spark per 0.05 s. Permit a critical upgrade once per window using separately tracked crit timestamps. Under reduced VFX suppress decorative sparks. Reject nonfinite inputs. Update timestamps only on actual emission. Keep existing prediction suppression and sound settings. Reuse the established move-slot/crit cue selection and VFX manager. Avoid duplicating existing effects.
3. Keep damage text per confirmed target. Do not suppress rewards, lifesteal, overdrive, cooldown or defender feedback. Never flash a nearby boss for a field hit. Keep state bounded to the local controller and reset on character or floor changes using existing cleanup. No new frame loop.
4. Compare the 00:09–00:11 crowd clear in Studio separately. Preserve responsive single-hit feedback.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] Injected clocks cover first hit, simultaneous 20-target cleave, normal/critical upgrade, next window, invalid timestamps and reduced VFX.
- [x] Existing prediction, field hitstop caps, non-field combat and damage reporting tests still pass.
- [x] Full scripts/verify.ps1 exits 0. Keep Studio visual checks separate.

Pending Studio check: on a crowded field clear around 전투테스트.mp4 00:09–00:11, confirm one readable impact cue and spark for a wide cleave, per-target damage numbers, and a single-hit swing that still feels immediate. Confirm a nearby boss does not flash on field hits, Reduced VFX skips decorative sparks, and leaving the floor or respawning does not keep the previous throttle.

## 6. Handoff Prompt (Copy & Paste)
```text
Cursor (Grok 4.7 High)에서 AGENTS.md 및 docs/tasks/TASK-346.md를 읽고 TASK-346만 진행하세요.
TASK-345 완료 및 검수 후 시작하세요. 기존 미커밋 변경을 보존하고 Scope & Files와 Out of Scope를 준수하세요.
확정된 일반몹 타격의 예측 중복과 광역 공격 시 효과음·스파크 중첩을 줄이세요.
powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter CombatFeel -SkipContentCheck
powershell -ExecutionPolicy Bypass -File scripts/verify.ps1
완료 조건과 exit 0 확인 후 해당 문서만 DONE 처리하고 변경 파일, 테스트 수, 남은 Studio 확인 사항을 보고하세요.
다음 티켓 착수, Cursor CLI 위임, git push 금지.
```
