# TASK-357 Resolve resource groups and track ownership

- Owner and recommended model **Cursor (Grok 4.7 High)**
- Status DONE (verify exit 0, 1646/1646 tests, 144 files)
- Pillar Infra
- Escalation to Codex after one failed verification retry

## 1. Goal
Provide deterministic selection and ownership rules for first join, tutorial, dungeon swaps and returns. The next Codex ticket will integrate these rules with game services.

## 2. Scope & Files
Create only the following files and update this ticket's status.
- src/ReplicatedStorage/Shared/Rules/ResourceManifestRules.luau
- src/ReplicatedStorage/Shared/Rules/ResourceLifecycleRules.luau
- tests/unit/ResourceManifestRules.spec.luau
- tests/unit/ResourceLifecycleRules.spec.luau

### Out of Scope
No changes to existing code, Studio, UI, adapters, data, generated files, user changes or HANDOFF. No runtime reads of audit files. No CLI agent or Git push.

## 3. Reference
Read docs/resources/README.md and relevant inventory.psv rows only. No matching module in docs/kds-index.md. Follow AGENTS.md and luau-tdd-runner. Use --!strict and pure Luau, dual import for siblings.

## 4. Specification & Data Contracts
Manifest module
```luau
export type Asset = {kind: string, id: string, priority: number}
export type Entry = {asset: Asset, scopes: {string}}
export type Assets = {[string]: Asset}
key(asset: Asset): string?
select(entries: {Entry}, scopes: {string}): Assets
```
- Accept Image, Mesh, Animation and Sound. Trim ID, strip optional rbxassetid:// prefix and leading zeroes, require positive ASCII digits. No tonumber precision loss. Validate priority integer 0..2. Key is kind .. "/" .. digits. Return nil for invalid. Normalized copies store digit strings.
- Match any exact scope supplied by adapter (Global, Lobby, DungeonCommon, Tutorial, StageN, ZoneN or feature scopes). No implicit selection. Ignore empty scopes and invalid assets. Deduplicate by key retaining lowest numeric priority. Never modify inputs. Adapter supplies only active facilities, gear and deployed pets.

Lifecycle module
```luau
export type Keys = {[string]: boolean}
export type State = {owners: {[string]: Keys}, refs: {[string]: number}, generations: {[string]: number}, serial: number}
export type Delta = {acquire: {string}, release: {string}, token: number}
new(): State
replace(state: State, owner: string, desired: Keys): Delta
current(state: State, owner: string, token: number): boolean
```
- Mutate only the passed State. Owner is a stable slot such as Global, Lobby, DungeonCommon, ActiveStage or PendingStage. One desired set per slot. Copy true nonempty keys. refs[k] equals number of owner sets containing k. Return sorted keys crossing 0 to 1 and 1 to 0 respectively. Purge zero refs. Identical repeated replace yields empty arrays but a fresh token. Increment serial on every replace. Empty desired drops that owner and generation. current is true only for a nonempty owner with matching active token. Reacquisition must never revive an old token.
- During swap, prepare PendingStage, replace ActiveStage with the pending keys on success, then clear PendingStage. Cancellation clears only PendingStage. Never evict keys still owned. No engine cache or actual async code.

## 5. Acceptance Criteria
Test first join vs tutorial vs Stage1, mixed scopes, invalid IDs, nonfinite priority, distinct kinds, normalized copies, lowest priority, disabled keys, duplicates, shared ownership, same-stage retry, cancellation, stale tokens, empty return and 30 cycles of 15 stages ending with only baseline refs. Verify deterministic sorted deltas and no input aliasing. Run full gate.

## 6. Handoff Prompt
```text
Cursor Grok 4.7 High, implement docs/tasks/TASK-357.md only. Follow AGENTS.md, its Scope and Out of Scope. Preserve existing uncommitted changes. Run powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Resource -SkipContentCheck then powershell -ExecutionPolicy Bypass -File scripts/verify.ps1. On exit 0 mark TASK-357 DONE with totals and report changed files, exit code and totals. No push.
```
