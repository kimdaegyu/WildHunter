# TASK-347 — Keep packs together and sync field impacts

- **Owner**: Codex (GPT-6.3 Astra)
- **Recommended Model**: Codex (GPT-6.3 Astra)
- **Status**: DONE (1603/1603, exit 0, Studio pending)
- **Pillar**: HackAndSlash

## 1. Goal
Restore fast pulls, remove shooter retreat, show kettlebell landings and release the wand on its downswing. Include the TASK-346 integration retry.

## 2. Scope & Files
FieldMobDomain, FieldRouteRules, FieldMobController, FieldShotPool, VfxManager, MobR15AnimFallback, MobWeaponDataSheet.xlsx and its generated table, CombatController, CombatFeelRules, related tests and architecture/asset docs.

### Out of Scope
Preserve damage, cooldowns, ranges, packet format, spawn and attack caps, published animations and boss behavior. Preserve existing uncommitted work. No Studio edits, HANDOFF changes, commits or pushes.

## 3. Reference
Read AGENTS.md, docs/ARCHITECTURE.md (Field Mobs), docs/ASSET_SPEC.md and docs/kds-index.md. Use WildHunter modules only. SampleMovie/몬스터테스트1.mp4 5.65–7.0s and 몬스터테스트2.mp4 6.55–7.30s, 12.6–13.43s.

## 4. Specification & Data Contracts
- Use direct clear approaches up to 48 studs across seams. Keep bridge recovery. Remove retreat and waiting-slot travel, retain separation and attack queue fairness.
- Wand_Bolt HitTimingSec 0.60, duration 0.80. Use sheet-driven HitStart in Studio fallback. Server emits once at release.
- Natural landing callback uses disk center once. Pooled VFX_Field_KettleImpact and spatial BossSlam at 0.65 volume multiplier. Cancel silently.
- Separate field and generic sound debounce. Count successful emissions only. Skip predicted field sparks under Reduced VFX. Keep per-target text.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] FieldSwarmScale covers close shooters, shot budget wait, caps and projectile travel. FieldRouteRules covers seams and canals.
- [x] FieldShotPool tests natural release versus cancellation and duplicate release. FieldMobDomain tests no early wand projectile.
- [x] Full verify.ps1 passed, 1603/1603 tests across 139 files.

Pending Studio checks include B15 central pack turn and pull, close shooters, right shrine disk dodge and floor exit, wand downstroke, and Reduced VFX. Video 2 around 8.9s also shows overlapping damage text. Check again after movement changes before changing popup layout.

## 6. Handoff Prompt (Copy & Paste)
```text
Codex (GPT-6.3 Astra)에서 AGENTS.md와 docs/tasks/TASK-347.md를 읽고 TASK-347만 진행하세요.
기존 구현을 먼저 검토하고 Excel 변경 시 scripts/sync-content.ps1 -TablesOnly 실행 후 검증하세요.
기존 미커밋 작업과 Out of Scope를 지키세요. Studio 편집, 다음 티켓, Cursor CLI, commit/push 금지.
powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Field -SkipContentCheck
powershell -ExecutionPolicy Bypass -File scripts/verify.ps1
전체 exit 0 확인 후 해당 티켓에 결과와 남은 Studio 확인 사항을 기록하세요.
```
