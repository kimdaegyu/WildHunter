# TASK-331: Reduce room replication without suppressing attacks

- **Owner**: Codex (GPT-6.3 Astra)
- **Recommended Model**: Codex (GPT-6.3 Astra)
- **Status**: DONE (scripts/verify.ps1 exit 0, 1506/1506)
- **Pillar**: HackAndSlash
- **Prerequisites**: TASK-329

## 1. Goal
Align authoritative projectile lifecycle and per-viewer swarm replication with unreliable snapshot recovery.

## 2. Scope & Files
### Create / Modify
- `src/ServerScriptService/Server/Domain/FieldMobDomain.luau`
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/FieldMobController.client.luau`
- `src/ReplicatedStorage/Shared/Util/FieldReplication.luau`
- `tests/unit/FieldReplication.spec.luau`
- `docs/ARCHITECTURE.md`
### Out of Scope (Do NOT touch)
Do not implement new attack modes, AI quotas or reward rules. Keep saves, boss combat, prefab Rojo ownership, and existing uncommitted changes intact. No new modes.

## 3. Reference
See docs/ARCHITECTURE.md and docs/ASSET_SPEC.md. docs/kds-index.md checked, use the existing WildHunter implementations.

## 4. Specification & Data Contracts
Encode room-local shots in reliable versioned buffers. Omit range-only expiration. No player identifiers on the wire. Filter motion cadence by viewer, retain attack and dead samples and immediate join/damage snapshots. Clear state at room teardown. Share mob index per simulation tick.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] Round-trip spawns, mixed hits, invalid buffers, missing range expiry and distance cadence. Ensure dropped far samples do not cause immediate client despawn.
- [ ] Full scripts/verify.ps1 exits 0. Keep Studio play checks separate.

## 6. Handoff Prompt (Copy & Paste)
```text
Select Codex (GPT-6.3 Astra). Read docs/tasks/TASK-331.md and AGENTS.md. Implement only this ticket after its prerequisites. Respect Out of Scope. No CLI delegation, no push, no routine HANDOFF edits.
Run powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Field -SkipContentCheck then powershell -ExecutionPolicy Bypass -File scripts/verify.ps1.
Only mark DONE after exit 0 and acceptance. Report changed files, totals and pending checks. Stop before next ticket.
```
