# TASK-XXX: <Short Imperative Title>

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High` *(mandatory default to conserve third-party tokens — works for all pure-logic, UI, VFX/SFX, and formula-specified adapter tickets; escalate to `Claude Sonnet 5.5` ONLY for DataStore session-lock/migration races, tricky multi-actor desync debugging, or deep cross-system refactors)*
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: TODO | IN_PROGRESS | REVIEW | DONE
- **Pillar**: Idle | HackAndSlash | BossAction | Infra

## 1. Goal (1-2 sentences)
<What player-facing or system capability this task delivers.>

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Config/...`
- `src/ReplicatedStorage/Shared/Rules/...`
- `tests/unit/....spec.luau`

### Out of Scope (Do NOT touch)
- <Explicitly list unrelated systems to prevent drift and token waste.>

## 3. Reference (Optional — KDS Reuse)
- From `docs/kds-index.md`: `<exact file path>` (reason: `<what pattern to port>`).

## 4. Specification & Data Contracts
- **Inputs / Types**:
  ```luau
  -- Define exact exported types and function signatures
  ```
- **Rules & Edge Cases**:
  1. <Rule 1>
  2. <Edge case: zero, negative, overflow, race condition, etc.>

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] Unit test covers happy path + edge cases listed above.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + `lune`).
- [ ] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`** *(or the escalated model above if specified)*
```text
Read docs/tasks/TASK-XXX.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope.
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` (or the ticket's targeted `-Filter`) until exit 0, then report changed files and test summary concisely.
```
