# TASK-333: Synchronize ballistic telegraphs and area damage

- **Owner**: Codex (GPT-6.3 Astra)
- **Recommended Model**: Codex (GPT-6.3 Astra)
- **Status**: DONE (scripts/verify.ps1 exit 0, 1507/1507, synthetic Lob profile. Sheet assignment pending)
- **Pillar**: HackAndSlash
- **Prerequisites**: TASK-331

## 1. Goal
Resolve lobbed attacks once at the same destination shown by the local warning.

## 2. Scope & Files
### Create / Modify
- `src/StarterPlayer/StarterPlayerScripts/Client/FieldMobController.client.luau`
- `src/ServerScriptService/Server/Domain/FieldMobDomain.luau`
- `src/ReplicatedStorage/Shared/Config/DungeonTableLoader.luau`
- `tests/sim/FieldSwarmScale.spec.luau`
- `docs/DATA_SCHEMA.md`
### Out of Scope (Do NOT touch)
No sheet authoring, VFX pooling or role tuning. Keep saves, boss combat, prefab Rojo ownership, and existing uncommitted changes intact. No new modes.

## 3. Reference
See docs/ARCHITECTURE.md and docs/ASSET_SPEC.md. docs/kds-index.md checked, use the existing WildHunter implementations.

## 4. Specification & Data Contracts
New AttackMode Lob. Aim once at release, cap distance by ProjectileMaxRange. Flight duration = max range / nominal speed. Encode actual velocity and travel in TASK-331 protocol. Render a parabolic arc locally. At touchdown damage eligible hunters in HitRadius once, never on the way. Clear warnings on early stops, floor transitions and cleanup.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] Inject Lob profile. Simulate interception, multiple victims, movement out of impact, range and expiry. Existing bolt cases stay green.
- [ ] Full scripts/verify.ps1 exits 0. Keep Studio play checks separate.

## 6. Handoff Prompt (Copy & Paste)
```text
Select Codex (GPT-6.3 Astra). Read docs/tasks/TASK-333.md and AGENTS.md. Implement only this ticket after its prerequisites. Respect Out of Scope. No CLI delegation, no push, no routine HANDOFF edits.
Run powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Field -SkipContentCheck then powershell -ExecutionPolicy Bypass -File scripts/verify.ps1.
Only mark DONE after exit 0 and acceptance. Report changed files, totals and pending checks. Stop before next ticket.
```
