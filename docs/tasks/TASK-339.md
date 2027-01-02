# TASK-339: Limit concurrent engagement and delay distant reinforcements

- **Owner**: Cursor (Grok 4.7 High)
- **Recommended Model**: Cursor (Grok 4.7 High)
- **Status**: DONE (scripts/verify.ps1 exit 0, 1570/1570)
- **Pillar**: HackAndSlash
- **Prerequisites**: TASK-338 DONE

## 1. Goal
Apply soft room budgets to optional reinforcement work without stranding unvisited packs or deleting live targets.

## 2. Scope & Files
### Create / Modify
- `src/ServerScriptService/Server/Domain/FieldMobDomain.luau`
- `src/ReplicatedStorage/Shared/Rules/FieldBudgetRules.luau`
- `tests/unit/FieldBudgetRules.spec.luau`
- `tests/sim/FieldSwarmScale.spec.luau`
- `tests/sim/FieldEncounters.spec.luau`
### Out of Scope (Do NOT touch)
No hard culling of visible combatants, new packets, boss/loot/HP changes or new modes. Leave custom swarms and the emergency 128 projectile ceiling intact. Keep saves, boss combat, prefab Rojo ownership, and existing uncommitted changes intact. No new modes.

## 3. Reference
See docs/ARCHITECTURE.md and docs/ASSET_SPEC.md. docs/kds-index.md checked, use the existing WildHunter implementations.

## 4. Specification & Data Contracts
Pure FieldBudgetRules.forParty(players:number):{engaged:number,shots:number} for 1/2/3/4 unique eligible hunters, clamp integer to 1..4, fallback 1. Initial soft targets 16/22/26/32 active attackers and 16/24/32/40 in-flight shots. Limit new commitments, never cancel active attacks. A slot survives the telegraph and releases on hit end, death, despawn or target loss. Count a single mob once. Defer new optional wave starts, never hold an occupied approach lane empty or delay a pack in immediate aggro range. Allow at least one pack per split group, prioritize distance, age and stable packId. Defer shooters before windup; do not drop already visible shots. Preserve no-respawn, kill rewards, safety and B15 group return behavior.
- Measure counts across 1/2/4-player scripted paths for 60 s at dt=0.1. Report peak live/engaged/shots and encoded motion bytes. Compare against unfiltered motion per viewer. Use reproducible counts not wall-clock FPS assertions.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] Cover no-player sleep, joined/leaving hunters, split lanes, busy then free slots, fairness, death cleanup and eventual availability of every pack. Existing 120 and 129 synthetic swarm stress tests stay valid.
- [x] Full scripts/verify.ps1 exits 0. Keep Studio play checks separate.

## 6. Handoff Prompt (Copy & Paste)
```text
Select Cursor (Grok 4.7 High). Read docs/tasks/TASK-339.md and AGENTS.md. Implement only this ticket after its prerequisites. Respect Out of Scope. No CLI delegation, no push, no routine HANDOFF edits.
Run powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Field -SkipContentCheck then powershell -ExecutionPolicy Bypass -File scripts/verify.ps1.
Only mark DONE after exit 0 and acceptance. Report changed files, totals and pending checks. Stop before next ticket.
```
