# TASK-336: Pool custom shot visuals and landing warnings

- **Owner**: Cursor (Grok 4.7 High)
- **Recommended Model**: Cursor (Grok 4.7 High)
- **Status**: DONE (scripts/verify.ps1 exit 0, 1532/1532)
- **Pillar**: HackAndSlash
- **Prerequisites**: TASK-335 DONE

## 1. Goal
Reuse all shot models by prefab and keep dangerous shots visible against each biome.

## 2. Scope & Files
### Create / Modify
- `src/StarterPlayer/StarterPlayerScripts/Client/FieldMobController.client.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/FieldShotPool.luau`
- `src/ReplicatedStorage/Shared/Rules/FieldMobLodRules.luau`
- `tests/unit/FieldMobLodRules.spec.luau`
### Out of Scope (Do NOT touch)
No new remotes, packet format or trajectory/damage changes, no other UI changes. Keep saves, boss combat, prefab Rojo ownership, and existing uncommitted changes intact. No new modes.

## 3. Reference
See docs/ARCHITECTURE.md and docs/ASSET_SPEC.md. docs/kds-index.md checked, use the existing WildHunter implementations.

## 4. Specification & Data Contracts
FieldShotPool.new(parent:Folder,capacity:number), :acquire(path:string):BasePart, :release(part:BasePart), :destroy(). Key on actual prefab path, including empty fallback and separate landing disk pool. Retain model owner, root, original colors, cached trails and emitter references. Weld once, anchored primary only. Fix clearProjectiles currently mixing custom roots into the generic pool. One shared release path for hit, early stop, expiration, floor change and destroy. Disable + clear trails before parking, reset visibility/rotation/tint on reuse, enable after positioning. Bound combined retained roots at MAX_PROJECTILES, destroy overflow and all on teardown. O(1) active count. Avoid per-frame instance creation or descendant traversal.
- White contrast core, tint only fins and trail by floor band floor((floor-1)/3)+1. Suggested accent hex 95E640, C593FF, FFB329, FF543A, F049D5. Preserve ShotBolt gold arrowhead and ShotKettlebell weight. Never omit body or Lob danger disk. Declutter cosmetic tails after 75 studs, turn off beyond 140. Use existing impact hooks or a small capped pooled burst. No dynamic lights.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] Test pure tier and retained budget decisions at limits, fallback/reset keys and cleanup counters. Keep TASK-331/333 tests. User play check separately for streaking across floor changes.
- [x] Full scripts/verify.ps1 exits 0. Keep Studio play checks separate.

## 6. Handoff Prompt (Copy & Paste)
```text
Select Cursor (Grok 4.7 High). Read docs/tasks/TASK-336.md and AGENTS.md. Implement only this ticket after its prerequisites. Respect Out of Scope. No CLI delegation, no push, no routine HANDOFF edits.
Run powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Field -SkipContentCheck then powershell -ExecutionPolicy Bypass -File scripts/verify.ps1.
Only mark DONE after exit 0 and acceptance. Report changed files, totals and pending checks. Stop before next ticket.
```
