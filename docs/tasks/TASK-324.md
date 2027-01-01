# TASK-324: Full Roster Rollout (B1~B15 Tuning, Signature Charge Width, Remaining Combos & Enrage)

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High`
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if cross-system adapter conflicts occur or `Grok 4.7 High` fails verification after 1 retry.
- **Status**: BLOCKED *(Start ONLY after `TASK-323` is `DONE` AND the user completes the B2/B7/B10/B15 Studio pilot playtest gate and approves adopted values)*
- **Pillar**: BossAction
- **Prerequisites**: `TASK-323` `DONE` + user pilot playtest sign-off.

## 1. Goal (1-2 sentences)
Roll out the pilot-validated speed/width/rhythm tuning, charge-width coverage for `P002`, `P002_Magma`, and `P044_Hyper`, approved remaining neutral combos (`N11..N15`, `N19` where moveset-compatible), and per-floor enrage evolutions across the remaining bosses (B1, B3..B6, B8..B9, B11..B14) while keeping Tutorial Buff Chick (100) unchanged.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Table/MonsterDataSheet.xlsx` (remaining boss rows 101, 103..106, 108..109, 111..114; sync via `scripts/sync-content.ps1 -TablesOnly`)
- `src/ReplicatedStorage/Shared/Rules/BossMultiStageRules.luau`
- `src/ReplicatedStorage/Shared/Rules/BossNeutralHabitRules.luau`
- `src/ReplicatedStorage/Shared/Rules/BossNeutralComboRules.luau`
- `src/ReplicatedStorage/Shared/Rules/BossCombatFSM.luau`
- `tests/sim/BossTimelines.spec.luau`
- `tests/sim/BossNeutralPilotSim.spec.luau`

### Out of Scope (Do NOT touch)
- Tutorial Buff Chick (100) difficulty and normal mob weapon speeds.
- Downed/airborne extra damage, re-launch, wake-up i-frames, or consecutive hit protection (deferred).
- Unverified combos for bosses lacking prerequisite base moves unless explicitly approved after pilot.
- SSOT docs (`docs/GDD.md`, `docs/DATA_SCHEMA.md`, `docs/BOSS_COMBAT_REDESIGN_V3.md`) — orchestrator updates these after `TASK-324` passes.

## 3. Reference
- Plan SSOT: `docs/BOSS_COMBAT_DIFFERENTIATION_PLAN.md` §3.2, §4.2 (B8 vs B14 contrast), §5, §7, §8.

## 4. Specification & Data Contracts
- **Full-Roster Tuning**:
  1. Apply pilot-approved `ChargeWidthMult` (`B4 1.15`, `B9 1.10`, `B14 1.80` with shrunk-arena escape check), speed/interval/recovery contrast (`B8 Tiger 1.20 / 1.10 / 0.75 / 1.00` vs `B14 Mammoth 0.85 / 0.90 / 1.20 / 1.40` — do NOT force-assign N06 to B8), and per-boss aim lock lead times (`B1 0.65s`, `B4 0.55s`, `B8 0.35s`, etc.).
  2. Individually enable `ChargeWidthMult` on `P002`, `P002_Magma`, and `P044_Hyper` without blanket-applying to all `Line`/`Charge` patterns or altering lava pool radii / clone counts / projectile widths.
  3. Register only moveset-compatible combos (`N12` B4/B9 with tail-broken guard, `N13` B1, `N14` B9, `N15` B6/B14 with post-jump movement buffer, `N19` B13/B14; evaluate `N11` using B6/B11 existing N02 opener if approved).
  4. Apply 1 enrage evolution per remaining floor per Plan §7 without reviving broken tails or shrinking B6–B8 / B14 / B15 guaranteed punish windows.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `tests/sim/BossTimelines.spec.luau` passes for all 16 bosses (Tutorial + B1..B15) verifying timing floors (`0.45 / 0.65 / 0.90 / 1.30 / 1.40`), B8 vs B14 contrast, B14 shrunk-arena escape safety, and Tutorial (100) immutability.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0.
- [ ] Zero Roblox engine globals inside `Shared/Rules/`.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`** *(Start ONLY after Pilot Gate sign-off)*
```text
Read docs/tasks/TASK-324.md and implement strictly within its Scope & Files and Data Contracts.
Edit MonsterDataSheet.xlsx (never hand-edit .txt) and run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`.
Do NOT modify anything listed under Out of Scope. Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Boss -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-324.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
