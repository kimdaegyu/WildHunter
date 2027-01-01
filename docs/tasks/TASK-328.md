# TASK-328: Fix lane spawn compression and perpetual return motion

- **Owner**: Codex (GPT-6.3 Astra)
- **Recommended Model**: Codex (GPT-6.3 Astra)
- **Status**: DONE (scripts/verify.ps1 exit 0, 1503/1503)
- **Pillar**: HackAndSlash


## 1. Goal
Resolve B15 targetless Chase at the canal, across all authored floors.

## 2. Scope & Files
### Create / Modify
- `src/ServerScriptService/Server/Domain/FieldMobDomain.luau`
- `tests/unit/FieldMobDomain.spec.luau`
### Out of Scope (Do NOT touch)
No changes to legacy pool spawning or target rules. Keep saves, boss combat, prefab Rojo ownership, and existing uncommitted changes intact. No new modes.

## 3. Reference
See docs/ARCHITECTURE.md and docs/ASSET_SPEC.md. docs/kds-index.md checked, use the existing WildHunter implementations.

## 4. Specification & Data Contracts
Keep createFloorSwarm and stepSwarm signatures. For lane packs use walkable footprints around the actual lane anchor. Avoid safe areas, boss exclusion, door approaches, and other homes. Maintain >=4.5 studs between centers after rounding. Search alternate slots deterministically if blocked, never stack a fallback. Preserve pending/active/sleep/cleared and counts.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] Materialize all B1–15 packs, verify counts, walkability, separation and idle after settling. Check B15 arrival after 10 seconds.
- [ ] Full scripts/verify.ps1 exits 0. Keep Studio play checks separate.

## 6. Handoff Prompt (Copy & Paste)
```text
Select Codex (GPT-6.3 Astra). Read docs/tasks/TASK-328.md and AGENTS.md. Implement only this ticket after its prerequisites. Respect Out of Scope. No CLI delegation, no push, no routine HANDOFF edits.
Run powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter FieldMobDomain -SkipContentCheck then powershell -ExecutionPolicy Bypass -File scripts/verify.ps1.
Only mark DONE after exit 0 and acceptance. Report changed files, totals and pending checks. Stop before next ticket.
```
