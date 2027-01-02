# TASK-355 — Check repeated boss combo selection and cancellation

- **Owner**: Cursor (Grok 4.7 High)
- **Recommended Model**: Grok 4.7 High
- **Status**: DONE (1624/1624, exit 0)
- **Pillar**: BossAction

## 1. Goal
Verify repeated exchanges, denial paths and recovery for the six additions after TASK-354.

## 2. Scope & Files
Create tests/sim/BossComboRotation.spec.luau only. Read TASK-352, BossNeutralPilotSim and BossTimelines. Update this ticket status only.

### Out of Scope
No production, content or other test edits. Escalate a production discrepancy to Codex. No Studio, HANDOFF, commits or push.

## 3. Reference
No matching KDS contract in docs/kds-index.md. Use WildHunter modules.

## 4. Specification & Data Contracts
Load real sheets via DungeonTableLoader and use DungeonRuntimeDomain.stepFloor with injected clock and RNG. Cover B4 calm/enraged and broken tail, B9 at 10 and 16 studs, B6/B14 at 10 and 23, B1 and B11 at 10, B13 at 10. Assert step cooldown exclusion until expiry, safe recovery before another exchange and signature priority at a ready boundary. Check target loss and reset clear active combo. No fixed random frequency thresholds.

## 5. Acceptance Criteria
Demonstrate blocked and eligible decisions, no stale steps on reset and no loss of signature budgets. Report production mismatches separately. Full verify exits 0.

## 6. Handoff Prompt (Copy & Paste)
```text
Use Grok 4.7 High. Read docs/tasks/TASK-355.md and implement only its Scope & Files. Respect Out of Scope and existing edits.
Run powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter BossComboRotation -SkipContentCheck
Then run powershell -ExecutionPolicy Bypass -File scripts/verify.ps1
Mark this ticket DONE with totals only on exit 0. Report changed files and results.
```
