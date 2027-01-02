# TASK-354 — Simulate weapon hits on upright and fallen bosses

- **Owner**: Cursor (Grok 4.7 High)
- **Recommended Model**: Grok 4.7 High
- **Status**: DONE (1620/1620, exit 0)
- **Pillar**: BossAction

## 1. Goal
Extend the tail regression suite across Greatsword, Hammer, DualBlades and Staff using the actual move data.

## 2. Scope & Files
Create tests/sim/BossTailAccess.spec.luau only. Read TASK-353, BossHitboxRules, CombatTableLoader and BossCombatFSM. Update this ticket status only.

### Out of Scope
No production, content or other test edits. Escalate a production discrepancy to Codex. No Studio, HANDOFF, commits or push.

## 3. Reference
No matching KDS contract in docs/kds-index.md. Use WildHunter modules.

## 4. Specification & Data Contracts
Use deterministic table-driven cases for basic, Skill1 and Skill2 where available. Resolve a candidate via BossHitboxRules.canStrikeTail(attacker,body,forward,tail,aim,down) then pass the resolved part into BossCombatFSM.applyHit with positive partBreakDamage. Use real move hit counts and distinct valid tick serials. Test rotated copies of a body at (0,0), forward (0,-1), tail (0,5), attacker front (0,-6), rear (0,9), prone side (9,5). Treat each fixture as an in-reach overlap. Include +/-59 and +/-61 degree rear boundaries. Keep the simulation independent of Roblox Instances.

## 5. Acceptance Criteria
Assert zero front buildup with normal HP loss, unchanged intended rear buildup, prone side aim vs body aim, no repeat drop after break. Report any failing production rule without weakening expectations. Full verify exits 0.

## 6. Handoff Prompt (Copy & Paste)
```text
Use Grok 4.7 High. Read docs/tasks/TASK-354.md and implement only its Scope & Files. Respect Out of Scope and existing edits.
Run powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter BossTailAccess -SkipContentCheck
Then run powershell -ExecutionPolicy Bypass -File scripts/verify.ps1
Mark this ticket DONE with totals only on exit 0. Report changed files and results.
```
