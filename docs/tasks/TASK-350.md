# TASK-350 — Straight wand projectiles

- **Owner**: Codex (GPT-6.3 Astra)
- **Recommended Model**: Codex (GPT-6.3 Astra)
- **Status**: DONE (1607/1607, Studio pending)
- **Pillar**: HackAndSlash

## 1. Goal
Remove the early bend from wand shots in 영상2.mp4 around 1.45–1.95 s.

## 2. Scope & Files
FieldMobDomain, FieldReplication, FieldShotRules, FieldMobController, related specs and docs/ARCHITECTURE.md.

### Out of Scope
Preserve authoritative collision, damage, shot timing, crossbow correction, lob and audio. No live melee tuning or Studio edits.

## 3. Reference
TASK-349, docs/ARCHITECTURE.md and docs/ASSET_SPEC.md.

## 4. Specification & Data Contracts
Send the locked target distance in spawn v3. Read v1/v2. Reconstruct the target from spawn origin, direction and distance. Freeze the muzzle and visual velocity once. Bound late-packet catch-up to 1.5 times nominal speed. Keep the same line through a miss.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] Delayed high lateral muzzle, straight flight across the old bend, late packets, legacy decoding, server target distance.
- [x] Field 128/128 and verify.ps1 1607/1607 exit 0.

Studio pending separately. Compare stationary and dodging targets from above and side views.

### Separate melee design probe (영상1.mp4)
In-memory B15 simulation, stationary hunter (0,130), 14 Stage1 hammer mobs evenly spaced by angle alternating 5 and 8 stud radii, zero RNG, 10 Hz, first 2 s excluded. Over the next 8 s, attack range 6.5 / 7.5 / 8.5 gave mean XZ paths 26.41 / 12.35 / 2.42 studs and 35 / 36 / 36 hits. These trials changed range globally in memory and are not a measurement of conditional second-row eligibility. Keep the original damage reach when evaluating that design.

## 6. Handoff Prompt (Copy & Paste)
```text
Codex (GPT-6.3 Astra)에서 AGENTS.md와 docs/tasks/TASK-350.md를 읽고 마법탄 직선 비행만 검수하세요.
Out of Scope와 기존 미커밋 작업을 보존하세요. 근접 사거리 변경 및 push 금지.
powershell -ExecutionPolicy Bypass -File scripts/verify.ps1
```
