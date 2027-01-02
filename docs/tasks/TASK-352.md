# TASK-352 — Enable six boss combos end to end

- **Owner**: Codex (GPT-6.3 Astra)
- **Recommended Model**: GPT-6.3 Astra
- **Status**: DONE (1616/1616, exit 0, Studio pending)
- **Pillar**: BossAction

## 1. Goal
Connect N11–N15 and N19 to the server selector, combat timeline and movement adapter.

## 2. Scope & Files
Shared/Rules/{BossNeutralComboRules,BossMultiStageRules}, MonsterDataSheet.xlsx and synced txt, DungeonRuntimeDomain, DungeonRuntimeAdapter, BossNeutralComboRules.spec, BossTimelines.spec, BossNeutralPilotSim.spec, docs/BOSS_COMBAT_DIFFERENTIATION_PLAN.md.

### Out of Scope
No unrelated field combat, asset, save or UI changes. No Studio, HANDOFF, commits or push.

## 3. Reference
No matching KDS contract in docs/kds-index.md. Use WildHunter modules.

## 4. Specification & Data Contracts
Use canUseCombos(monsterId: number, isEnraged: boolean): boolean and pass isEnraged into selectPilotCombo. Preserve HP signature priority, pilot gates and cooldowns. N11 B6/B11 uses only N02 jab then N03, B11 min/max 1/2 with 0.4 continuation. N12 B4 enraged/B9 requires 14–20 studs and intact Tail through the second hit. N13 B1 uses N08 retreat only then N07. N14 B9 uses N04 then N06. N15 B6/B14 starts at 18–36 studs with N09 then N07, minimum hit gap 1.75 s. N19 B13/B14 uses N03 then N09. Bind the leap to the final locked landing.

## 5. Acceptance Criteria
Assert all ten floor/combo pairs via stepFloor with real sheets. Check N11 hit count, N12 break cancellation, N13 single landing and N15 timing. Full verify exits 0.

## 6. Handoff Prompt (Copy & Paste)
```text
Use GPT-6.3 Astra. Read docs/tasks/TASK-352.md and implement only its Scope & Files. Respect Out of Scope and existing edits.
Run powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Boss -SkipContentCheck
Then run powershell -ExecutionPolicy Bypass -File scripts/verify.ps1
Mark this ticket DONE with totals only on exit 0. Report changed files and results.
```
