# TASK-353 — Validate tail access before boss damage

- **Owner**: Codex (GPT-6.3 Astra)
- **Recommended Model**: GPT-6.3 Astra
- **Status**: DONE (1616/1616, exit 0, Studio pending)
- **Pillar**: BossAction

## 1. Goal
Preserve valid body hits when a front attack overlaps the tail. Keep rear assistance and allow aimed hits while prone.

## 2. Scope & Files
BossHitboxRules, CombatController.client, CombatRuntimeAdapter, DungeonRuntimeAdapter, tests/unit/BossHitboxRules.spec.luau.

### Out of Scope
No unrelated field combat, asset, save or UI changes. No Studio, HANDOFF, commits or push.

## 3. Reference
No matching KDS contract in docs/kds-index.md. Use WildHunter modules.

## 4. Specification & Data Contracts
Use canStrikeTail(attacker: Vec3, body: Vec3, forward: Vec3, tail: Vec3, aim: Vec3, down: boolean): boolean on candidates from box and sweep. Upright uses the existing rear half-angle of 60 degrees. KnockedDown uses the projected aim line, up to 2.5 studs lateral error and 0.5 stud torso clearance, allowing close contact within 1 stud on the tail side. Resolve the server part from live geometry before range checks, skill bonuses, part damage and impact feedback. Discard a rejected tail contact and validate body reach independently. Keep current thresholds and rewards.

## 5. Acceptance Criteria
Check front, rear, close rear, side, prone aim, prone body occlusion, wrong direction and NaN. Studio feel pending. Full verify exits 0.

## 6. Handoff Prompt (Copy & Paste)
```text
Use GPT-6.3 Astra. Read docs/tasks/TASK-353.md and implement only its Scope & Files. Respect Out of Scope and existing edits.
Run powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter BossHitboxRules -SkipContentCheck
Then run powershell -ExecutionPolicy Bypass -File scripts/verify.ps1
Mark this ticket DONE with totals only on exit 0. Report changed files and results.
```
