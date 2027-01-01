# TASK-335: Reserve approach slots and assign combat roles

- **Owner**: Cursor (Grok 4.7 High)
- **Recommended Model**: Cursor (Grok 4.7 High)
- **Status**: DONE (scripts/verify.ps1 exit 0, 1528/1528, Sword_Heavy kept until TASK-337)
- **Pillar**: HackAndSlash
- **Prerequisites**: TASK-334 DONE

## 1. Goal
Avoid clumps and synchronised volleys without reducing valid cleave targets.

## 2. Scope & Files
### Create / Modify
- `src/ServerScriptService/Server/Domain/FieldMobDomain.luau`
- `src/ReplicatedStorage/Shared/Rules/FieldFormationRules.luau`
- `tests/unit/FieldFormationRules.spec.luau`
- `tests/sim/FieldSwarmScale.spec.luau`
### Out of Scope (Do NOT touch)
Do not add networking, clips, modes or sheet changes. Preserve the custom stress pool and solo legacy tests. Keep saves, boss combat, prefab Rojo ownership, and existing uncommitted changes intact. No new modes.

## 3. Reference
See docs/ARCHITECTURE.md and docs/ASSET_SPEC.md. docs/kds-index.md checked, use the existing WildHunter implementations.

## 4. Specification & Data Contracts
FieldFormationRules.plan(candidates:{Candidate}):{[number]:Slot} where Candidate={mobId:number,targetId:number,weaponId:number,distance:number,range:number,wasAttacking:boolean}, Slot={angle:number,radius:number,canStart:boolean}. Pure and deterministic. Apply to authored packs per target, not to custom stress pools. Honor active attacks before sorting by distance then mobId. Use 4 melee and 3 ranged concurrent windup slots per target, reserve before starting. Waiting mobs can move to a free flank, never stack on player, never delay an attack already committed. Release reservations when target changes or dies.
- Weapon IDs 1 sword, 2 hammer, 3 wand, 4 lob, 5 spear, 6 crossbow, 7 charge (use the spear distance). Stable ingress sectors with 4.5 stud spacing, aim for min(range-0.5, desired) where desired = 5, 6, 22, 23, 10, 28 respectively. Outside the inner ring, approach via TASK-334. Resolve legal ground before moving. Prefer current spot if already in range with clear shot. Retreat only if a shooter is inside 0.55*desired and next step is on land. No cooldown skating.
- Hammer has a visible committed slam: lock facing on Telegraph, resolve the forward half disc at HitStart once per eligible hunter. Spear uses a narrow committed thrust. Charge (ID 7) uses the same committed aim but advances up to 4 studs through clear ground before contact, no teleport or crossing. Weapon-specific timing comes only from sheet/clip markers. Existing targetless return, safe pads, death cancellation, pack aggro and cooldown scaling stay intact.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] Test deterministic permutation, occupied slot release, simultaneous attackers, different targets, invalid ground, no firing from safety, hammer cone misses behind, spear collision and no overlap at spawn. Preserve existing hit and expiry tests.
- [x] Full scripts/verify.ps1 exits 0. Keep Studio play checks separate.

## 6. Handoff Prompt (Copy & Paste)
```text
Select Cursor (Grok 4.7 High). Read docs/tasks/TASK-335.md and AGENTS.md. Implement only this ticket after its prerequisites. Respect Out of Scope. No CLI delegation, no push, no routine HANDOFF edits.
Run powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Field -SkipContentCheck then powershell -ExecutionPolicy Bypass -File scripts/verify.ps1.
Only mark DONE after exit 0 and acceptance. Report changed files, totals and pending checks. Stop before next ticket.
```
