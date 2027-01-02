# TASK-356 Resource inventory and residency audit

- Owner and recommended model **Codex (GPT-6.3 Astra)**
- Status DONE (inventory assertions passed, verify exit 0, 1631/1631 tests, 142 files)
- Pillar Infra

## 1. Goal
Identify first join, lobby, shared combat and per-stage dependencies before changing runtime.

## 2. Scope & Files
Read Studio Edit scene and prefab asset references and streaming settings without mutation. Inspect source, animation trees, atlas pages and serialized tables. Record findings under docs/resources, generate the review inventory with scripts/audit_resources.py and keep the Studio collector in scripts/studio.

### Out of Scope
No runtime changes, place edits, publishing, asset downloads or gameplay changes.

## 3. Reference
docs/kds-index.md has no matching inventory collector.

## 4. Specification & Data Contracts
Return sorted unique source, kind, content ID and ownership records. Separate unbound content from loadable IDs. Account for shared IDs, tutorial and nested clips.

## 5. Acceptance Criteria
Check duplicates, stage coverage, missing atlas pages, group totals and run scripts/verify.ps1.

## 6. Handoff Prompt
```text
Codex GPT-6.3 Astra, read docs/tasks/TASK-356.md and perform the read-only inventory. Respect Out of Scope. Run powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 and report totals.
```
