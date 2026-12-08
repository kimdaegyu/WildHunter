---
name: luau-tdd-runner
description: >-
  Guide pure-Luau TDD implementation, deterministic mock injection, and
  single-command verification via scripts/verify.ps1 (StyLua + Selene + Lune).
---

# Luau TDD Runner

Use this skill when implementing or debugging any gameplay rule, economy calculation, combat FSM, or server domain module in WildHunter.

## Workflow
1. **Design the Pure Boundary**:
   - Place deterministic logic in `src/ReplicatedStorage/Shared/Rules/` or `src/ServerScriptService/Server/Domain/`.
   - Pass dependencies (`config`, `now`, `rng`, `state`) as function arguments instead of reading Roblox services.
2. **Write the Spec First** (`tests/unit/<ModuleName>.spec.luau`):
   - Mirror the golden example in `tests/unit/DamageRules.spec.luau`.
   - Cover: happy path, boundary clamps (0, max, empty table), invalid inputs, and state transitions.
3. **Run Fast Targeted Loop**:
   ```powershell
   powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter <ModuleName>
   ```
4. **Implement & Auto-Format**:
   - Keep code `--!strict` clean and `selene` warning-free.
   - If formatting fails, fix once with:
     ```powershell
     powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Fix
     ```
5. **Final Gate**:
   - Run full verification without filters before marking a task done:
     ```powershell
     powershell -ExecutionPolicy Bypass -File scripts/verify.ps1
     ```
   - On failure, inspect only the failing test block and line reported; avoid verbose debug prints.
