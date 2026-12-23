# TASK-XXX: <Short Imperative Title>

- **Owner**: Cursor (`Grok 4.7 High`) / Antigravity (`Gemini Neon`) / Codex (`GPT-6.3 Astra`)
- **Recommended Model**: Cursor `Grok 4.7 High` *(default for pure-logic, UI, VFX/SFX, and well-scoped adapter tickets; complex cross-system server/client sync, concurrency, save migrations, difficult debugging, or retries after Grok 4.7 High fail are handled directly by Antigravity `Gemini Neon`; 2D/3D art & visual placement by Codex `GPT-6.3 Astra`)*
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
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

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`** *(or the escalated model above if specified; also works directly in local Codex)*
```text
Read docs/tasks/TASK-XXX.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope. Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter <keyword> -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-XXX.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
