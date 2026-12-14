# TASK-057: Slot Dungeons with Create and Join

- **Owner**: Cursor (Solo — Antigravity Review Pending)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a multi-actor desync.
- **Status**: DONE
- **Pillar**: HackAndSlash

## 1. Goal (1-2 sentences)
Spawn a dungeon at the creator's fence-slot height, keep solo rooms private, and let other hunters join a party room from a Create / Join row in the dungeon selector.

## 2. Scope & Files
### Create / Modify
- `src/ServerScriptService/Server/Domain/DungeonRuntimeDomain.luau`
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`
- `src/ServerScriptService/Server/Adapters/IdleLoopAdapter.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/DungeonHudController.client.luau`
- `src/localization/WildHunter.csv`
- `tests/unit/DungeonRuntimeDomain.spec.luau`

### Out of Scope (Do NOT touch)
- Sheet column definitions and border geometry (`TASK-056`).
- DataStore schema, `docs/GDD.md`, `docs/DATA_SCHEMA.md`.

## 3. Specification & Data Contracts
One live instance per owner, stored on `world.floors[ownerUserId]`. `memberOwner[userId]` is that owner. `playerFloor[userId]` stays the content floor number so lobby-vs-dungeon checks and BGM keep working.

- `originY = DungeonLayoutRules.originYForSlot(slotIndex)`. Slot 1 is `-500`, slot 3 is `-1500`.
- `EntryMode = Solo`: session cap is 1. Other hunters cannot join.
- `EntryMode = Party`: cap is `MaxPlayers`. The creator is inside after Create. Join adds another hunter to that owner's instance.
- Creating a different floor dissolves the owner's previous instance and returns other hunters to the lobby.
- The last hunter to leave removes the instance.
- `enterFloor` remains the shared-room path used by existing sims: join an open party instance of that floor, or create one when none exists.
- `createInstance` always makes (or re-enters) the caller's own instance.
- `joinInstance` enters a specific owner's party instance.

Selector row:
- The old Enter label becomes Create (`생성`).
- A Join button (`참가`) is always shown and is enabled only when another hunter has a party instance of that floor with a free slot.
- The runtime builds the 30-stud, 4-part rock/grass border from `TASK-056` on the instance, visible even when Smooth Terrain is the floor.

`IdleLoopAdapter.getSlotIndex(userId)` reads the assigned fence slot. Create without a slot does nothing.

## 4. Acceptance Criteria (Automated Tests Only)
- [x] Creating on slot 1 and slot 3 yields `originY` `-500` and `-1500`.
- [x] A second hunter can join a party instance and is rejected from a solo instance.
- [x] A full party instance still returns `DungeonFull` for the shared `enterFloor` path.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0.

## 5. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-057.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope.
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files and test summary concisely.
```

## 6. Result
- `verify.ps1` PASS 478/478 (67 files). Instances are keyed by the creator. Slot 1 is `OriginY=-500`, slot 3 is `OriginY=-1500`. The selector shows `생성` and `참가`. Join turns on only when another hunter's party room of that floor has a free slot. Creating a different floor dissolves the previous instance and sends the other hunters back to the lobby.
