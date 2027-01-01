# Codex Review Request — TASK-334 / TASK-335 before TASK-336

## Codex re-review — GO for TASK-336 only

Independent verification after the repair passed. Full scripts/verify.ps1 exited 0 with 1528/1528 across 135 files (12.7 s wall time). Focused Lune runs passed Field 59/59 and Zone1EconomyBalance 3/3. The economy spec is unchanged. TASK-334 and TASK-335 are DONE. Cursor may proceed with TASK-336 within its existing scope. The original hold below is superseded.

Before enabling charge profiles in TASK-337, add a regression for an intervening second hunter and a delayed tick after HitStart. The charge currently checks only the target at the endpoint and is not explicitly stopped by attackHitResolved. Also check mixed-weapon flank spacing near walls before stage rollout. Studio play checks below remain pending.

## Original review — superseded

Full verify exited 1 in 12.6s. Lune ran 1,521 tests across 135 files in 5.35s. Only `Zone1EconomyBalance.spec.luau:730` failed (spare weapon, material 101 count 2 at t=952). Field 52/52, FieldRouteRules 5/5 and FieldFormationRules 5/5 each exited 0. The 37-minute hang did not recur.

1. **334 — repair route regression.** Standalone Zone1EconomyBalance failed. In one Lune process, swapping only FieldRouteRules.nextPoint for the HEAD (408a866) implementation changed FAIL → PASS, restoring current code returned FAIL. This fixture uses lanePacks={} and a moving first-mob anchor. Compare elite reachability, cleave selection and material drops before changing any assumptions. Keep economy requirements, rewards and assertions intact.
2. **334 — cache and recovery.** Reproduced Circle → SquareCourt with the same cached Circle graph. Compare against the incoming layout shape. In FieldMobDomain, resetting on every return tick and every changed slot waypoint defeats escalation. Track the same route intent through offsets, reset on real progress or target change, use reachable staging. Verify 0.5/1/2s transitions. In the group test, trigger each start once, keep the target present and require arrival on the opposite bank. Outbound x>=40 is still on the bridge. Measure spread from a narrow approach.
3. **335 — weapon semantics.** Keep Sword_Heavy on its original 130-degree single-target rule until the actual hammer profile is bound in 337. Gate locked AoE by explicit hammer profile, not ID 2 alone. Current B1 synthetic attack from (0,100) aimed at (0,105) also hits (5,101) and (0,99). Committed cones must check facing even inside the point-blank radius. Cover hammer and weapons 5/7 via synthetic profiles now, including near rear, lateral miss, valid hit, blocked charge, maximum travel, no movement after contact and no crossing a hunter or canal.
4. **335 — reservations.** Weapon 1 IDs 1 and 7 on one target both receive angle 0, radius 5. Allocate unique legal positions with spacing and overflow rings. Do not fall back to the player's center on invalid ground. Test invalid flanks, crowding and slot release. Move retreat by speed × dt rather than 2 studs even on a zero-dt tick.

Re-run focused checks including Zone1EconomyBalance and the full gate. Keep 334/335 open until these cases pass. No waiver. Do not start 336 in the repair pass.

- **Date**: 2027-01-02
- **Requester**: User → Codex review, then Cursor may start `docs/tasks/TASK-336.md`
- **Implementer**: Cursor (`Grok 4.7 High`)
- **Baseline claimed by Codex**: TASK-328..333 DONE, full `scripts/verify.ps1` **1507/1507 PASS**
- **Current ticket status**: `TASK-334` TODO, `TASK-335` TODO, `TASK-336` blocked on `TASK-335 DONE`
- **Git**: no commit, no push. Existing uncommitted Codex/Cursor work must stay intact.

## 1. Why this review is needed

TASK-336 prerequisite is `TASK-335 DONE`. DONE requires full `scripts/verify.ps1` exit `0`.

| Gate | Result |
|---|---|
| TASK-334 Field loop `verify.ps1 -Filter Field -SkipContentCheck` | **45/45 PASS** |
| TASK-335 Field loop `verify.ps1 -Filter Field -SkipContentCheck` | **52/52 PASS** (7 files) |
| Full `scripts/verify.ps1` after TASK-334 | Started, ran **37+ minutes** with Lune still using CPU, then **killed at user request**. No PASS total, no exit `0`. |
| Full `scripts/verify.ps1` after TASK-335 | **Not run** |

Do not start TASK-336 until Codex either:
1. Confirms full verify exit `0` and marks 334/335 DONE, or
2. Explicitly authorizes continuing with the current Field-only evidence.

## 2. Scope actually changed in this Cursor session

### TASK-334
- `src/ReplicatedStorage/Shared/Rules/FieldRouteRules.luau`
- `src/ServerScriptService/Server/Domain/FieldMobDomain.luau`
- `tests/unit/FieldRouteRules.spec.luau` *(new)*
- `tests/unit/FieldMobDomain.spec.luau`

Compatibility edits outside the ticket file list, needed so existing deep-equal clone helpers keep route-cache fields:
- `tests/sim/FieldFarming.spec.luau`
- `tests/sim/FieldSwarmScale.spec.luau`

### TASK-335
- `src/ReplicatedStorage/Shared/Rules/FieldFormationRules.luau` *(new)*
- `src/ServerScriptService/Server/Domain/FieldMobDomain.luau`
- `tests/unit/FieldFormationRules.spec.luau` *(new)*
- `tests/sim/FieldSwarmScale.spec.luau`

Not touched by 334/335: Excel sheets, Studio prefabs, remotes, `FieldReplication`, Lob landing, save schema, boss combat.

## 3. Automated checks Codex should rerun

```powershell
powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Field -SkipContentCheck
powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter FieldRouteRules -SkipContentCheck
powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter FieldFormationRules -SkipContentCheck
powershell -ExecutionPolicy Bypass -File scripts/verify.ps1
```

Review questions:
1. Does full verify still finish near the previous 1507-test runtime, or is it hung/regressed?
2. If it is slow, which spec is the long pole: new B1–15 six-mob crossing test, Field swarm sims, or pre-existing boss sims?
3. After a successful full run, record the new PASS total and only then mark TASK-334 and TASK-335 DONE.

## 4. TASK-334 review checklist

Contract: `docs/tasks/TASK-334.md`

- [ ] `FieldRouteRules.build(map)` is pure, built once per floor swarm, stored on the swarm, reused across `stepSwarm` copies.
- [ ] Cache invalidates on floor, size, origin, layout variant, arena identity. No player/aggro state inside the graph. No global per-room cache.
- [ ] Nodes are `map.rects`. Edges are shared seams `>= 4` studs. Next hops use centroid→seam→centroid cost and stable rect-index ties.
- [ ] Routing never uses a canal or boss-arena shortcut. Destination on several plates picks the cheapest reachable route.
- [ ] Footprint LOS is tested first. Clear straight moves stay straight. Banner detours still work for both plaza signs.
- [ ] `nextPoint(map,x,z,tx,tz,graph?,mobId?,offset?)` remains valid for old 4-arg callers.
- [ ] Wide seams split lanes: inset `2.5`, `lanes=clamp(floor((L-5)/4.5),1,4)`, `slot=(mobId-1+offset)%lanes`. Agents are not forced through the midpoint.
- [ ] Progress fields are optional, copied by `copyMob`, accumulated only after separation/clamping, cleared on target loss/death. No teleport.
- [ ] Recovery: `<0.5` stud progress for `0.5s` → adjacent slot; `1s` → reselect hop; `2s` → reachable staging.
- [ ] Existing TASK-328 all-home, B15 safe arrival, banner pursuit, canal, and start-bridge return tests still pass.
- [ ] New test `B1-15 groups of six cross both ways...` actually proves spread, land safety, cache reuse, and copy purity.

Known implementation notes for review:
- `nextPoint` also accepts optional `hopSkip` / `staging` used by domain recovery.
- `createFloorSwarm` / `createCustomSwarm` attach the route cache immediately so existing `deepEqual(output, input)` tests remain valid.
- Floyd-Warshall must not treat a plate as its own next hop. An earlier bug did this and made mobs aim across canals.

## 5. TASK-335 review checklist

Contract: `docs/tasks/TASK-335.md`

- [ ] `FieldFormationRules.plan` is pure/deterministic. Candidate/Slot shapes match the ticket.
- [ ] Applied only to authored packs (`#swarm.packs > 0`). Custom 120-mob stress pools stay on the old free-attack path.
- [ ] Active attacks are honored first, then distance, then `mobId`. 4 melee + 3 ranged windup slots per target. Committed attacks are never delayed.
- [ ] Waiting mobs flank, do not stack on the player, and reservations drop on target change/death.
- [ ] Desired radii: sword 5, hammer 6, wand 22, lob 23, spear 10, crossbow 28, charge uses spear distance. Aim radius is `min(range-0.5, desired)`.
- [ ] Out of inner ring uses TASK-334 routing. Illegal flank points fall back to walkable ground.
- [ ] Shooter retreats only if inside `0.55 * desired` and the next step is on land. No cooldown skating.
- [ ] Weapon 2 locks facing and resolves a forward half-disc at HitStart once per eligible hunter.
- [ ] Weapon 5/7 use a narrow committed thrust. Weapon 7 may advance up to 4 studs on clear ground, no teleport/crossing.
- [ ] Timing still comes from sheet/clip markers. Targetless return, safe pads, death cancel, pack aggro, cooldown scaling stay intact.
- [ ] Existing hit/expiry tests still pass.

Acceptance gaps to judge:
- Ticket asks for **invalid ground**, **spear collision**, and **hammer cone misses behind**.
- Current sheets still have weapon 2 = `Sword_Heavy` and no weapon 5/7 rows. Those rows arrive in TASK-337.
- Domain currently keys hammer/spear/charge behavior off weapon IDs `2/5/7` already. Confirm this is acceptable before sheet binding, or whether Sword_Heavy should keep its old 130° cone until TASK-337.
- Spear collision has no live authored spear yet. Decide whether a synthetic/profile test is required now.

## 6. Regression / ownership checks

- [ ] Server projectile sync, swept contact, `FieldReplication`, and Lob landing from TASK-329/331/333 are unchanged.
- [ ] No new dungeon mode, no Studio prefab edit, no invented animation IDs, no save-schema change.
- [ ] Codex uncommitted work remains: `DungeonRuntimeAdapter`, `FieldMobController`, `FieldReplication`, `DungeonTableLoader`, docs, armory/attack builders, TASK-328..333 files.
- [ ] `FieldFarming` / `FieldSwarmScale` clone helpers only gained route-cache fields; no behavior rewrite.

## 7. Pending Studio / play checks

Leave these to the user unless Codex is asked to run Studio:

1. B1 and one later floor: 6+ pack members crossing a wide start/side bridge, visible lane spread, no water or boss-arena shortcut.
2. Plaza banners: pursuit detours both signs, no stuck Chase.
3. Authored pack around one hunter: not all melee/ranged mobs wind up together; waiting mobs take a flank; cleave still hits the pack.
4. Arrival/safety pad: no new shots or hits from the safe zone.
5. Custom debug/stress spawn, if used: still behaves like the old 120-mob pool.

## 8. Suggested Codex reply

Please return:
1. Full verify exit code and PASS total, or the failing/hung spec.
2. TASK-334 accept / reject, with required fixes.
3. TASK-335 accept / reject, especially weapon-ID-2 behavior before TASK-337 and the missing spear test.
4. Whether TASK-336 may start.
