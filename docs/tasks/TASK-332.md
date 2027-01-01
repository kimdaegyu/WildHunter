# TASK-332: Author five field R15 attack sequences

- **Owner**: Codex (GPT-6.3 Astra)
- **Recommended Model**: Codex (GPT-6.3 Astra)
- **Status**: DONE (scripts/verify.ps1 exit 0, 1506/1506. Cloud save 213, 5 Studio sequences, not published)
- **Pillar**: HackAndSlash
- **Prerequisites**: TASK-330

## 1. Goal
Create readable anticipation, contact and recovery on field rigs.

## 2. Scope & Files
### Create / Modify
- `scripts/studio/build_field_attacks.luau`
- `ReplicatedStorage.LocalMonsterKFS (Studio Edit)`
- `docs/ASSET_SPEC.md`
### Out of Scope (Do NOT touch)
No boss clips, live asset publication or runtime marker handling. Keep saves, boss combat, prefab Rojo ownership, and existing uncommitted changes intact. No new modes.

## 3. Reference
See docs/ARCHITECTURE.md and docs/ASSET_SPEC.md. docs/kds-index.md checked, use the existing WildHunter implementations.

## 4. Specification & Data Contracts
Create non-looping Action sequences named Mob_R15_Attack_{Slam,Throw,Shoot,Thrust,Charge}. Author marker times on the animation source. Preserve current melee/ranged clips and all other sequences.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] Builder verifies pose hierarchy, keyframe order and unique Telegraph, HitStart, HitEnd and SFX markers.
- [ ] Full scripts/verify.ps1 exits 0. Keep Studio play checks separate.

## 6. Handoff Prompt (Copy & Paste)
```text
Select Codex (GPT-6.3 Astra). Read docs/tasks/TASK-332.md and AGENTS.md. Implement only this ticket after its prerequisites. Respect Out of Scope. No CLI delegation, no push, no routine HANDOFF edits.
Run powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Animation -SkipContentCheck then powershell -ExecutionPolicy Bypass -File scripts/verify.ps1.
Only mark DONE after exit 0 and acceptance. Report changed files, totals and pending checks. Stop before next ticket.
```
