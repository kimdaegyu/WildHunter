# TASK-349 — Launch field shots from the firing weapon and distinguish ranged audio

- **Owner**: Codex (GPT-6.3 Astra)
- **Recommended Model**: Codex (GPT-6.3 Astra)
- **Status**: DONE (1606/1606, exit 0, Studio pending)
- **Pillar**: HackAndSlash

## 1. Goal
Match the firing rig in groups of identical monsters. Distinguish casting, shooting and throwing from actual damage.

## 2. Scope & Files
FieldReplication, FieldShotRules, FieldWeaponCue, FieldMobController, CombatController, CombatRuntimeAdapter, DungeonRuntimeAdapter, SoundDataSheet.xlsx and generated table, related specs, architecture and asset docs.

### Out of Scope
Keep server trajectories, hit checks, animation timing, lob landing, attack budgets and TASK-348 locomotion intact. No Studio edits or publishing.

## 3. Reference
2027-01-02 15-15-02.mp4 at 1.33s and 4s. See scripts/studio/build_field_armory.luau and docs/ASSET_SPEC.md.

## 4. Specification & Data Contracts
- FieldReplication v2 appends u16 mobId to the spawn record. Legacy v1 decoding retains the server origin. Cache VFX_Origin or HitboxEnd on mount. Check matching visible shooter and reject stale positions over 12 studs from server origin.
- Use a fixed release point for wand and crossbow. Blend to the time-correct server path over min(8/speed, remaining flight). Keep lob trajectory and disk intact.
- SoundDataSheet 136–141 reuse existing effects. Spatial release on Spawn. Positive HP damage notifies the victim with optional fieldWeaponId. Use a separate per-weapon local cue instead of the generic damage cue. Keep the independent kettle landing.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] Shooter roundtrip, multiple identical monsters, legacy and truncated packets, attachment preference, convergence and six sound mappings.
- [x] Field 127/127, full 1606/1606, adapter and controller Luau compilation, git diff --check.

Pending Studio check in a fresh synced server. Watch grouped wand and crossbow launches up close. Compare the three launch and damage sounds, then dodge a kettle and check for landing only.

## 6. Handoff Prompt (Copy & Paste)
```text
Codex (GPT-6.3 Astra)에서 AGENTS.md와 docs/tasks/TASK-349.md를 읽고 해당 변경만 검수하세요.
기존 미커밋 작업과 Out of Scope를 보존하고 서버 판정과 착탄 원판을 변경하지 마세요.
powershell -ExecutionPolicy Bypass -File scripts/verify.ps1
전체 exit 0 확인 후 Studio 확인 사항을 별도 보고하세요. commit/push 금지.
```
