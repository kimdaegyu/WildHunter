# TASK-334: Cache walkable routes and divide bridge entries

- **Owner**: Cursor (Grok 4.7 High)
- **Recommended Model**: Cursor (Grok 4.7 High)
- **Status**: DONE (scripts/verify.ps1 exit 0, 1528/1528)
- **Pillar**: HackAndSlash
- **Prerequisites**: TASK-328..333 DONE

## 1. Goal
Keep moving groups off corners, spread approach lanes, preserve the new home solver.

## 2. Scope & Files
### Create / Modify
- `src/ServerScriptService/Server/Domain/FieldMobDomain.luau`
- `src/ReplicatedStorage/Shared/Rules/FieldRouteRules.luau`
- `tests/unit/FieldRouteRules.spec.luau`
- `tests/unit/FieldMobDomain.spec.luau`
### Out of Scope (Do NOT touch)
No changes to attacks, replication, spreadsheets or Studio. Keep existing FieldRouteRules.nextPoint callers valid. Keep saves, boss combat, prefab Rojo ownership, and existing uncommitted changes intact. No new modes.

## 3. Reference
See docs/ARCHITECTURE.md and docs/ASSET_SPEC.md. docs/kds-index.md checked, use the existing WildHunter implementations.

## 4. Specification & Data Contracts
1. Build pure FieldRouteRules.build(map: Terrain.DungeonWalkableMap): Graph once per floor swarm. Reuse read-only topology and the terrain map across stepSwarm copies. No global mutable per-room cache. Invalidate on floor, size, origin, layout variant or arena changes. Never cache player/aggro state inside topology.
2. Graph nodes are map.rects, edges are existing shared rectangles or seams >=4 studs. Precompute weighted next hops (centroid to seam to centroid distance, stable rectangle index ties). Never traverse the boss arena or a canal. For a destination on several plates choose the cheapest reachable route. Test footprint line-of-sight first. Preserve banner detours at both signs.
3. FieldRouteRules.nextPoint(map,x,z,tx,tz,graph:Graph?,mobId:number?,offset:number?):(number,number). For a seam length L, inset endpoints 2.5, lanes=clamp(floor((L-5)/4.5),1,4), slot=(mobId-1+offset)%lanes. Aim through the seam onto the next plate, clamp to a walkable 2-stud footprint. Never require all agents to visit the midpoint. Preserve straight moves if clear. No per-mob path service.
4. Add optional progress fields to FieldMobState and copyMob. Accumulate dt only on requested movement after actual separation and clamping. When net progress toward the same waypoint <0.5 studs for 0.5s try adjacent slot, reselect hop after 1s, switch to reachable staging position after 2s. Exclude attacks, safety standoff and intentional waits. No teleport. Clear on target loss/death.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] Deterministic B1–15 group of six crosses in each direction with dt=0.1 and staggered starts. Check nonzero lateral spread on wide bridges, no water/boss shortcuts, path progress, banner safety, copy purity and cache reuse.
- [x] Retain TASK-328 all-home, B15 safe arrival and original pursuit tests.
- [x] Full scripts/verify.ps1 exits 0. Keep Studio play checks separate.

## 6. Handoff Prompt (Copy & Paste)
```text
Select Cursor (Grok 4.7 High). Read docs/tasks/TASK-334.md and AGENTS.md. Implement only this ticket after its prerequisites. Respect Out of Scope. No CLI delegation, no push, no routine HANDOFF edits.
Run powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Field -SkipContentCheck then powershell -ExecutionPolicy Bypass -File scripts/verify.ps1.
Only mark DONE after exit 0 and acceptance. Report changed files, totals and pending checks. Stop before next ticket.
```
