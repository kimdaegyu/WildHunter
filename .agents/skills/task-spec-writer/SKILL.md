---
name: task-spec-writer
description: >-
  Convert a WildHunter gameplay or infrastructure requirement into a compact,
  Cursor-ready implementation ticket under docs/tasks/TASK-XXX.md with explicit
  file scope, Luau type contracts, edge cases, and Lune test criteria.
---

# Task Spec Writer (Antigravity -> Cursor Handoff)

Use this skill when breaking down a feature from `docs/GDD.md` or user requirements into an executable ticket for Cursor.

## Procedure
1. **Check Existing State**: Read `docs/ARCHITECTURE.md` and list `docs/tasks/` to pick the next sequential ID (`TASK-001`, `TASK-002`, ...).
2. **Check KDS Reuse First**: Inspect `docs/kds-index.md` to see if `D:\KDefenceSimulator` already has a proven pattern or `CoreTemplate` module. Record only exact file paths in the ticket.
3. **Split Pure Logic from Roblox Adapters**:
   - Prefer shipping Pure Logic (`Shared/Config/`, `Shared/Rules/`, `Server/Domain/`) + Lune unit tests first, or keep Adapter glue minimal and isolated in its own subsection.
   - Keep each ticket small enough for a **single Cursor session** (ideally 2–5 files, <400 LOC).
4. **Select Cursor Model Tier (Strict Token Budget)**:
   - Default to **`Grok 4.7 High`** for all standard pure-logic, UI, VFX/SFX, data-table, and clearly specified adapter tickets. Write exact Luau types, formulas, file touchpoints, and edge cases in the ticket so `Grok 4.7 High` needs zero guesswork.
   - Recommend **`Claude Sonnet 5.5`** ONLY for genuinely high-risk work: DataStore session-lock/migration concurrency, tricky multi-actor server-client race/desync debugging, or deep cross-system refactors (or retries after `Grok 4.7 High` fails).
5. **Author `docs/tasks/TASK-XXX.md`** following `docs/tasks/TASK-TEMPLATE.md`:
   - State exact exported Luau types and function signatures so Cursor does not invent conflicting interfaces.
   - Enumerate edge cases (0 values, NaN/Inf Remote payloads, concurrent requests, pity/clamp bounds, i-frame overlaps).
   - List explicit `Out of Scope` items to prevent context drift and wasted tokens.
   - Include the standardized **`## 6. Cursor Handoff Prompt`** copy-paste block with exact ticket path, model tier, verify command, and Out-of-Scope guard.
6. **Define Automated Verification**:
   - Every acceptance criterion MUST be verifiable via `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` (never require AI to run Roblox Studio).
