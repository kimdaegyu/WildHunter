# TASK-296: Studio F7 Cheat — `TriggerGymComedy` Instant Boss Gym-Comedy Spawner

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High` *(pure `CheatRules` parser + catalog entry, pure `DungeonRuntimeDomain.forceTriggerGymComedy` bypass helper, zero-cycle callback registration between `CheatRuntimeAdapter` and `DungeonRuntimeAdapter`, `CheatController` result display, EN+KO localization CSV sync, and deterministic Lune tests)*
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (verify.ps1 exit 0; 1384/1384 tests)
- **Pillar**: Infra / BossAction

## 1. Goal (1-2 sentences)
Add a Studio-only **F7 Developer Cheat (`TriggerGymComedy`)** that immediately spawns any selected boss gym-comedy pattern (`G02`, `G03`, `G01`, `G04`, or `G06`) during an active boss fight — bypassing the 12s elapsed gate, 65% HP gate, 40s cooldown, max-per-encounter cap, and candidate pool restriction — so designers and developers can rapidly playtest any specific comedy pattern in Roblox Studio without waiting on RNG or touching live encounter balance.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/CheatRules.luau` *(add `"TriggerGymComedy"` to `CheatId`, export `TriggerGymComedySpec`, add catalog entry defaulting `param1Default = "G06"`, and add `CheatRules.parseTriggerGymComedy(param1, param2)` supporting `G02`/`G03`/`G01`/`G04`/`G06` case-insensitively plus convenient aliases)*
- `src/ServerScriptService/Server/Domain/DungeonRuntimeDomain.luau` *(add pure `DungeonRuntimeDomain.forceTriggerGymComedy(world, data, userId, patternId, now, comedyContext)` that validates an active boss encounter, cleanly cancels any existing active comedy/pattern/intro freeze, runs the placement solver + state constructor for `G02`/`G03`/`G01`/`G04`/`G06`, and returns `(ok, code, nextWorld, events)` — zero Roblox globals)*
- `src/ServerScriptService/Server/Adapters/CheatRuntimeAdapter.luau` *(add `patternId: string?` to `CheatResult`, add zero-cycle `CheatRuntimeAdapter.registerGymComedyTrigger(handler)` hook — NEVER `require(DungeonRuntimeAdapter)` directly to avoid circular require!, add `runTriggerGymComedy`, wire `"TriggerGymComedy"` in `onCheatAction` & `RequestGate` (`0.25s`), and clear handler in `stop()`)*
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau` *(add `DungeonRuntimeAdapter.triggerGymComedyCheat(userId, patternId)` using the live floor `comedyContext`, clearing prior boss plans/comedy props before dispatching the returned spawn event, and register it via `CheatRuntimeAdapter.registerGymComedyTrigger(DungeonRuntimeAdapter.triggerGymComedyCheat)` inside `init`)*
- `src/StarterPlayer/StarterPlayerScripts/Client/CheatController.client.luau` *(register `GymComedyTriggered`, `NotInBossFight`, `NoPlacement`, `BossDead` in `RESULT_KEYS` and pass `{ pattern = data.patternId }` when `code == "GymComedyTriggered"`)*
- `src/localization/WildHunter.csv` *(append 8 EN+KO localization rows for `Cheat.TriggerGymComedy.*` and `Cheat.Result.*`, then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly` — NEVER hand-edit `WildHunter.rojo.csv` or `LocalizationKeys.luau`)*
- `tests/unit/CheatRules.spec.luau` *(add tests for `TriggerGymComedy` catalog presence and `parseTriggerGymComedy` valid IDs, case-insensitivity, aliases, and invalid/non-finite inputs)*
- `tests/unit/BossGymComedyDomain.spec.luau` *(add tests verifying `DungeonRuntimeDomain.forceTriggerGymComedy` triggers `G02`, `G03`, `G01`, `G04`, and `G06` immediately even at `elapsed = 0`, `HP = 100%`, and on non-pilot floors like B1F, cleanly replaces an existing active comedy, and rejects when not in a boss fight or boss is dead)*

### Out of Scope (Do NOT touch)
- `BossGymComedyRules.luau` candidate pool, cooldowns, or live balance constants (`ConstDataSheet.xlsx`)
- `BossGymComedyVfx.luau`, `DungeonHudController.client.luau`, `BossCombatFSM.luau`, `BossPoseRules.luau`
- Any Roblox Studio prefabs, `Boss.model.json`, or `default.project.json`
- `docs/HANDOFF.md`

## 3. Reference
- Existing F7 Cheat architecture: `src/ReplicatedStorage/Shared/Rules/CheatRules.luau`, `src/ServerScriptService/Server/Adapters/CheatRuntimeAdapter.luau`, `src/StarterPlayer/StarterPlayerScripts/Client/CheatController.client.luau`
- Existing comedy spawn logic: `src/ServerScriptService/Server/Domain/DungeonRuntimeDomain.luau` (search `BossGymComedyRules.trySelectComedy` for the exact placement & `create*State` calls for `G02`, `G03`, `G01`, `G04`, `G06`)
- Circular require guard: `DungeonRuntimeAdapter.luau` already requires `CheatRuntimeAdapter.luau`, so `CheatRuntimeAdapter` MUST use a registered callback (`registerGymComedyTrigger`) rather than requiring `DungeonRuntimeAdapter`.

## 4. Specification & Data Contracts

### A. `CheatRules.luau`
```luau
export type CheatId =
	"ResetAccountData"
	| "ZeroDamage"
	| "SetGold"
	| "GrantBossCage"
	| "SetHunterLevel"
	| "DamageMult"
	| "BossDebugTelegraph"
	| "TriggerGymComedy"

export type TriggerGymComedySpec = {
	patternId: "G02" | "G03" | "G01" | "G04" | "G06",
}

function CheatRules.parseTriggerGymComedy(param1: unknown, _param2: unknown): (boolean, string?, TriggerGymComedySpec?)
```
- **Catalog entry**:
  ```luau
  {
  	id = "TriggerGymComedy",
  	nameKey = "Cheat.TriggerGymComedy.Name",
  	descKey = "Cheat.TriggerGymComedy.Desc",
  	param1LabelKey = "Cheat.TriggerGymComedy.P1",
  	param2LabelKey = "Cheat.TriggerGymComedy.P2",
  	param1Default = "G06",
  	param2Default = "",
  }
  ```
- **`parseTriggerGymComedy` accepted tokens (trimmed lowercase, `param2` ignored)**:
  - `"g02"`, `"2"`, `"mirror"` -> `"G02"`
  - `"g03"`, `"3"`, `"squat"` -> `"G03"`
  - `"g01"`, `"1"`, `"protein"` -> `"G01"`
  - `"g04"`, `"4"`, `"kettlebell"`, `"kb"` -> `"G04"`
  - `"g06"`, `"6"`, `"treadmill"`, `"tm"` -> `"G06"`
  - Anything else (empty, nil, unknown, non-string/number, > `MAX_PARAM_LENGTH`) -> `false, "InvalidParam", nil`.

### B. `DungeonRuntimeDomain.forceTriggerGymComedy`
```luau
function DungeonRuntimeDomain.forceTriggerGymComedy(
	world: DungeonWorldState,
	data: DungeonTableLoader.LoadedDungeonData,
	userId: number,
	patternId: BossGymComedyRules.ComedyPatternId,
	now: number,
	comedyContext: ComedyStepContext
): (boolean, string, DungeonWorldState, { FloorStepEvent })
```
- **Rules**:
  1. Look up `ownerId, runtime = memberRuntime(world, userId)` and `floorCfg = data.floorsByNumber[runtime.floor]`. If missing or `not runtime.session.bossEncounterActive`, return `false, "NotInBossFight", world, {}`.
  2. If `runtime.bossCleared or runtime.boss.phase == "Dead"`, return `false, "BossDead", world, {}`.
  3. Clone world (`nextWorld = copyWorld(world)`, `nextFloor = nextWorld.floors[ownerId]`).
  4. If `nextFloor.activeComedy ~= nil`, cancel/clear it cleanly (emit the corresponding `Comedy*Ended` event with `comedyReason = "Interrupted"` so adapter/client clean up old props/VFX!).
  5. Clear any blocking boss action state on `nextFloor`: `boss.phase = "Idle"`, `boss.activePattern = nil`, `boss.phaseRemaining = 0` (or `statusDuration = 0`), `nextFloor.bossIntroFreezeUntil = nil`, `nextFloor.nextPatternAllowedAt = nil`.
  6. Run the exact `resolve*Placement` + `create*State` for `patternId` (`G02` / `G03` / `G01` / `G04` / `G06`), bypassing elapsed/HP/cooldown/pool/maxPerEncounter gates.
  7. If `placement == nil`, return `false, "NoPlacement", world, {}` (leave original `world` untouched!).
  8. Increment `nextFloor.comedySeq`, assign `nextFloor.activeComedy = newState`, append the matching `Comedy*Spawned` `FloorStepEvent`, and return `true, "GymComedyTriggered", nextWorld, events`.

### C. `CheatRuntimeAdapter.luau` & `DungeonRuntimeAdapter.luau`
- `CheatRuntimeAdapter.registerGymComedyTrigger(handler: ((number, string) -> (boolean, string))?)`
- `runTriggerGymComedy(player, param1, param2)`:
  - Parses via `CheatRules.parseTriggerGymComedy(param1, param2)`.
  - If `gymComedyTriggerHandler == nil`, returns `{ cheatId = "TriggerGymComedy", ok = false, code = "Failed" }`.
  - Calls `local ok, code = gymComedyTriggerHandler(player.UserId, spec.patternId)` and returns `{ cheatId = "TriggerGymComedy", ok = ok, code = code, patternId = spec.patternId }`.
- `DungeonRuntimeAdapter.triggerGymComedyCheat(userId, patternId)`:
  - Resolves `world`, `dungeonData`, `ownerId = world.playerFloor[userId]`, `visual = visuals[ownerId]`.
  - Builds the live `ComedyStepContext` (using the same `bossX/bossZ/arenaCenter/arenaRadius/bossScale/doorways/forbiddenCircles` fields already passed to `stepFloor`).
  - Calls `DungeonRuntimeDomain.forceTriggerGymComedy(...)`.
  - On `ok`: calls `Present.cancelPlan(visual)`, updates `world = nextWorld`, dispatches every returned event through `Present.handleFloorEvent` (same handler used in `stepFloor` loop so old props clear, new prop spawns, and spawn packet broadcasts!), updates `Present.presentBoss(visual, true)`, and calls `pushFloor(ownerId)`.

### D. Localization (`src/localization/WildHunter.csv`)
Append these 8 rows and run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly`:

| Key | Source (EN) | ko (KO) |
|---|---|---|
| `Cheat.TriggerGymComedy.Name` | `Trigger Gym Comedy` | `헬스 코미디 즉시 발동` |
| `Cheat.TriggerGymComedy.Desc` | `Immediately starts a boss gym-comedy pattern (G02/G03/G01/G04/G06), bypassing timers & cooldowns.` | `타이머·쿨다운을 무시하고 보스 헬스 코미디 패턴(G02/G03/G01/G04/G06)을 즉시 발동합니다.` |
| `Cheat.TriggerGymComedy.P1` | `Pattern (G02/G03/G01/G04/G06)` | `패턴 (G02/G03/G01/G04/G06)` |
| `Cheat.TriggerGymComedy.P2` | `Unused` | `미사용` |
| `Cheat.Result.GymComedyTriggered` | `Triggered gym comedy: {pattern}` | `헬스 코미디 발동 완료: {pattern}` |
| `Cheat.Result.NotInBossFight` | `Enter a boss fight first.` | `먼저 보스전에 입장해 주세요.` |
| `Cheat.Result.NoPlacement` | `No valid arena space for this pattern.` | `아레나에 배치할 수 있는 공간이 없습니다.` |
| `Cheat.Result.BossDead` | `Boss is already defeated.` | `보스가 이미 처치되었습니다.` |

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `tests/unit/CheatRules.spec.luau` verifies `TriggerGymComedy` in `CheatRules.catalog()` and `parseTriggerGymComedy` for all 5 patterns (`G02`, `G03`, `G01`, `G04`, `G06`), case-insensitivity, aliases (`mirror`, `squat`, `protein`, `kettlebell`, `treadmill`, `1/2/3/4/6`), and invalid/empty/non-finite inputs.
- [ ] `tests/unit/BossGymComedyDomain.spec.luau` verifies `DungeonRuntimeDomain.forceTriggerGymComedy` spawns all 5 patterns immediately at `elapsed = 0` & `HP = 100%` (including on non-pilot floors like B1F), replaces an active comedy cleanly with a cancel event, and rejects `NotInBossFight` / `BossDead`.
- [ ] `scripts/sync-content.ps1 -LocalizationOnly` ran cleanly (no stale generated files).
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + content check + all `lune` tests).
- [ ] Zero circular `require` between `CheatRuntimeAdapter.luau` and `DungeonRuntimeAdapter.luau`.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-296.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope (especially BossGymComedyRules.luau, ConstDataSheet.xlsx, BossGymComedyVfx.luau, DungeonHudController.client.luau, or any Studio prefabs).
CRITICAL: Do NOT `require(DungeonRuntimeAdapter)` inside `CheatRuntimeAdapter.luau` (circular require!). Use `CheatRuntimeAdapter.registerGymComedyTrigger(handler)` registered from `DungeonRuntimeAdapter.init`.
Never hand-edit generated files (WildHunter.rojo.csv, LocalizationKeys.luau): edit WildHunter.csv and run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly`.
Do NOT update docs/HANDOFF.md.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Cheat -SkipContentCheck` and `-Filter BossGymComedy -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-296.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
