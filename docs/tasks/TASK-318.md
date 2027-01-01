# TASK-318: Charge Width Telegraph Dust, Afterimage & Shockwave Visual Sync

- **Owner**: Codex (`GPT-6.3 Astra`)
- **Recommended Model**: Codex `GPT-6.3 Astra` *(2D/3D visual polish, telegraph dust/ground trail, charge afterimage & shockwave width alignment)*
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) if network packet contract needs adjustment.
- **Status**: DONE (`scripts/verify.ps1` exit 0 — PASS 1468/1468 tests, 131 files)
- **Pillar**: BossAction
- **Prerequisites**: `TASK-317` must be `DONE`.

## 1. Goal (1-2 sentences)
Scale N06 pre-lock telegraph dust/ground markings, in-charge afterimages, and shockwave horizontal widths to match the server-sent `finalWidth` (`baseWidth * ChargeWidthMult`), and terminate afterimages cleanly on wall collision without altering boss model size, tail scale, or charge distance.

## 2. Scope & Files
### Create / Modify
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/BossTelegraphController.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/BossDebugTelegraphOverlay.luau` (only if debug rect width needs sync)

### Out of Scope (Do NOT touch)
- Server hitbox math, `MonsterDataSheet.xlsx`, `DungeonRuntimeDomain.luau`, or `DungeonRuntimeAdapter.luau`.
- Boss character body/tail scale, lava puddle radius, clone count, or projectile width.
- Studio prefab hierarchy (`ServerStorage.Prefabs`).

## 3. Reference
- Plan SSOT: `docs/BOSS_COMBAT_DIFFERENTIATION_PLAN.md` §3.2, §8 (1B).
- Existing line/rect telegraph rendering in `BossTelegraphController.luau` (`Threat.rect`, dust plumes, beam width).

## 4. Specification & Data Contracts
- **Visual Width Sync**:
  1. Read `width` from the server `Line` / `Rect` telegraph and charge VFX payload (fallback to `11.0` if missing/non-finite).
  2. Scale ONLY the horizontal cross-axis width of:
     - Pre-lock warning dust / ground scrape indicators (readable BEFORE aim lock-on).
     - Active charge afterimage streaks and ground shockwave ribbons.
  3. Keep boss rig scale, tail geometry, and charge travel length untouched.
  4. When wall-crash / cast-cancel packet arrives, immediately stop spawning and fade/clean up active charge trails and afterimages with zero leaked `Instance` or `RBXScriptConnection`.
  5. Keep visual clarity legible without audio (mobile & muted play) and for non-targeted party members.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + `lune`).
- [ ] Clean cleanup verified on cancel/wall-crash/reset paths (no orphaned connections or parts).
- [ ] Provide a short Studio visual check checklist for the user (B2 narrow `0.90x` vs B7 `1.30x` vs B10 wide `1.60x`).

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`GPT-6.3 Astra` (Codex)**
```text
Read docs/tasks/TASK-318.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope. Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-318.md` to `DONE` (with pass totals). Report changed files, exit code, and a brief user Studio check checklist concisely.
```
