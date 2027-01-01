# TASK-329: Synchronize mob shots and resolve first swept contact

- **Owner**: Codex (GPT-6.3 Astra)
- **Recommended Model**: Codex (GPT-6.3 Astra)
- **Status**: DONE (scripts/verify.ps1 exit 0, 1504/1504)
- **Pillar**: HackAndSlash


## 1. Goal
Use one trajectory on every client and server. Stop early launch steps, tunneling, and player-list-order hits.

## 2. Scope & Files
### Create / Modify
- `src/ServerScriptService/Server/Domain/FieldMobDomain.luau`
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/FieldMobController.client.luau`
- `tests/sim/FieldSwarmScale.spec.luau`
### Out of Scope (Do NOT touch)
No weapon balance changes or animation publishing. Keep saves, boss combat, prefab Rojo ownership, and existing uncommitted changes intact. No new modes.

## 3. Reference
See docs/ARCHITECTURE.md and docs/ASSET_SPEC.md. docs/kds-index.md checked, use the existing WildHunter implementations.

## 4. Specification & Data Contracts
Spawn event supplies vx, vz, max range and shared packet server time. Position = origin + velocity * elapsed seconds. Use the shared server clock at the boundary. Integrate XZ relative motion, reject safe/dead targets, clip range and arena, first contact wins (ties by userId). No per-frame remotes. Existing invulnerability and damage authority remain server-side.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] Simulate a nonzero spawn tick, fast crossing, reverse player order, moving target and range limit. Retain legacy cap/expiry tests.
- [ ] Full scripts/verify.ps1 exits 0. Keep Studio play checks separate.

## 6. Handoff Prompt (Copy & Paste)
```text
Select Codex (GPT-6.3 Astra). Read docs/tasks/TASK-329.md and AGENTS.md. Implement only this ticket after its prerequisites. Respect Out of Scope. No CLI delegation, no push, no routine HANDOFF edits.
Run powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter FieldSwarm -SkipContentCheck then powershell -ExecutionPolicy Bypass -File scripts/verify.ps1.
Only mark DONE after exit 0 and acceptance. Report changed files, totals and pending checks. Stop before next ticket.
```
