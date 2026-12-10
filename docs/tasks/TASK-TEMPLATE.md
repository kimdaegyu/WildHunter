# TASK-XXX: <Short Imperative Title>

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High` *(default for standard pure-logic, runtime, and UI tickets to minimize token cost; escalate to `Claude Sonnet 5.5` / `Claude Opus 5.5` / `GPT-6.2 Astra` ONLY for high-complexity combat physics, multi-actor sync, or tricky race-condition debugging)*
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
