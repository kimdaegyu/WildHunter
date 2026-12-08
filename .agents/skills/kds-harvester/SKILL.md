---
name: kds-harvester
description: >-
  Pinpoint and port proven Roblox modules or CoreTemplate systems from
  D:\KDefenceSimulator into D:\WildHunter without scanning the old repository
  broadly, keeping token usage minimal and adapting code to WildHunter's pure-logic harness.
---

# KDS Reference Harvester (Token-Efficient Porting)

Use this skill whenever implementing a system that may already exist in `D:\KDefenceSimulator` (e.g., DataStore/DocumentService, Receipts, Localization, SoundVoiceBudget, BoundedCache, RequestGate, Teleport, UnitMotionCodec, VFX/UI utilities).

## Strict Token-Saving Rules
1. **NEVER recursively list or grep all of `D:\KDefenceSimulator`** unless `docs/kds-index.md` genuinely lacks the category.
2. **Start with `docs/kds-index.md`**: Locate the exact candidate file(s) and read their summary & caveats first.
3. **Read Only Target Files**: Open only the 1–3 exact source/test files listed in `docs/kds-index.md`.

## Porting Checklist
1. **Check `CoreTemplate` First**: For Persistence (`DocumentService` + `PlayerStore`), Localization, Excel Table sync, or ItemIconAtlas, prefer `D:\KDefenceSimulator\CoreTemplate` over the older game-coupled `src/` versions.
2. **Strip Game-Specific Coupling**: Remove references to `KDefenceSimulator` / `GhostRush` / `TowerDefense` / `UnitDeck` names and constants.
3. **Separate Pure Logic**:
   - Port pure rules/codecs/caches into `src/ReplicatedStorage/Shared/Rules/` or `Shared/Util/` or `Server/Domain/` with zero Roblox globals.
   - Port Roblox Service bindings into `src/ServerScriptService/Server/Adapters/`.
4. **Upgrade Tests to Lune**:
   - Do NOT copy KDS's per-file `.ps1` string-concatenation test scripts.
   - Rewrite tests as clean `tests/unit/<Name>.spec.luau` specs compatible with `scripts/run-tests.luau`.
5. **Verify**: Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` and confirm 0 lint/format/test failures.
