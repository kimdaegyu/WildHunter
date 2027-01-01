# TASK-330: Build the shared field armory and shot prefabs

- **Owner**: Codex (GPT-6.3 Astra)
- **Recommended Model**: Codex (GPT-6.3 Astra)
- **Status**: DONE (scripts/verify.ps1 exit 0, 1504/1504. Cloud save 212, 8 models, 225 grip alignment checks)
- **Pillar**: HackAndSlash


## 1. Goal
Produce grip-aligned R15 weapons and distinct low-part-count projectile silhouettes.

## 2. Scope & Files
### Create / Modify
- `scripts/studio/build_field_armory.luau`
- `docs/ASSET_SPEC.md`
- `ServerStorage.Prefabs.MonsterWeapon (Studio Edit)`
### Out of Scope (Do NOT touch)
No asset publishing, existing prefab replacement, workbook changes or gameplay wiring. Keep saves, boss combat, prefab Rojo ownership, and existing uncommitted changes intact. No new modes.

## 3. Reference
See docs/ARCHITECTURE.md and docs/ASSET_SPEC.md. docs/kds-index.md checked, use the existing WildHunter implementations.

## 4. Specification & Data Contracts
Five WeaponGrip models plus three -Z forward shot models. Use PrimaryPart, weightless noncolliding pieces, VFX_Origin, no runtime scripts, no light sources. Build in Edit only, preserve Sword1 and refuse name collisions.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] Builder assertions cover counts, required attachments and collision flags. Record Studio placement separately.
- [ ] Full scripts/verify.ps1 exits 0. Keep Studio play checks separate.

## 6. Handoff Prompt (Copy & Paste)
```text
Select Codex (GPT-6.3 Astra). Read docs/tasks/TASK-330.md and AGENTS.md. Implement only this ticket after its prerequisites. Respect Out of Scope. No CLI delegation, no push, no routine HANDOFF edits.
Run powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Prefab -SkipContentCheck then powershell -ExecutionPolicy Bypass -File scripts/verify.ps1.
Only mark DONE after exit 0 and acceptance. Report changed files, totals and pending checks. Stop before next ticket.
```
