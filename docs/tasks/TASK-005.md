# TASK-005: M5-A Persistence, 1F Lobby Idle Loop & Minimal Localized HUD

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Status**: DONE
- **Pillar**: IdleLoop / Core Infra (Milestone M5-A — Playable 1F Vertical Slice)

## 1. Goal
Connect the pure M1/M4 rules (`PenIdleRules`, `MasteryRules`, `LobbyLayoutRules`, `BigNumberRules`, `DataConfig`) to Roblox runtime so pressing **Play in Roblox Studio** delivers a complete, persistent, localized 1F Lobby Idle vertical slice:
1. Port `RequestGate` (pure Luau remote rate-limiter + per-action cooldown from `D:\KDefenceSimulator\src\ServerScriptService\Services\RequestGate.luau`).
2. Build pure `IdleSessionDomain` to drive every `PlayerProfile` idle mutation (join + 12h offline Gold catch-up, 1s gold tick, place starter egg, hatch ready egg, upgrade pen, hit training dummy, upgrade dummy, toggle PVP) and serialize clean client `IdleSnapshot` payloads.
3. Build thin `IdleLoopAdapter` (wires `PlayerStore` `DocumentService v1.2.2` with graceful Studio-unpublished fallback, `Remotes.IdleAction` / `Remotes.IdleStateSync`, `RequestGate`, and whitebox egg/companion/dummy `ProximityPrompt` interactions on the player's assigned plot).
4. Build thin `IdleHudController.client.luau` showing Gold (`BigNumberRules.format`), Gold/sec, Pen/Dummy levels, Weapon Mastery, Offline Reward toast, and 1F action buttons using **ONLY** `Localization` + `LocalizationKeys` (zero hardcoded UI text!) + `ItemIconUtil`.

## 2. Scope & Files
### Create
- `src/ReplicatedStorage/Shared/Config/RemoteNames.luau`
- `src/ServerScriptService/Server/Domain/RequestGate.luau`
- `src/ServerScriptService/Server/Domain/IdleSessionDomain.luau`
- `src/ServerScriptService/Server/Adapters/IdleLoopAdapter.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/IdleHudController.client.luau`
- `tests/unit/RequestGate.spec.luau`
- `tests/unit/IdleSessionDomain.spec.luau`

### Modify
- `src/ServerScriptService/Server/Adapters/LobbyWhiteboxAdapter.luau`
  - Increase `Lobby_Plaza` radius to `config.plotCenterDist + config.plotSideLength` so there is no floor gap between the plaza and outer plots on blank places.
  - Export `LobbyWhiteboxAdapter.getPlot(slotIndex: number): Model?`.
- `src/ServerScriptService/Server/ServerBootstrap.server.luau`
  - Boot `LobbyWhiteboxAdapter.init()` and `IdleLoopAdapter.init(boot)` cleanly; remove duplicate `Players.PlayerAdded`/`PlayerRemoving` ownership handling if moved into `IdleLoopAdapter` (keep slot assignment/release single-sourced!).

### Out of Scope (Do NOT touch)
- Dungeon/Boss runtime adapters, Player Combat action animations/input (`TASK-006` / `TASK-007`), Crafting/Equipment UI, `.xlsx` files, `src/localization/WildHunter.csv`, `scripts/sync_*.py`, or `TASK-001`–`TASK-004` pure rule modules.

## 3. Reference & Mandatory Rules
- **KDS Pinpoint Reference** (read ONLY this single file):
  - `D:\KDefenceSimulator\src\ServerScriptService\Services\RequestGate.luau` — adapt `typeof(action)` to `type(action)` so `RequestGate.luau` runs identically in both Lune and Roblox with zero Roblox globals.
- **Roblox + Lune Dual Sibling / Cross-Tree Import Rule** for `Server/Domain/IdleSessionDomain.luau`:
  - `IdleSessionDomain.luau` MUST remain 100% pure Luau (NO `game`, `workspace`, `Players`, `RunService`, `Instance`, `task`).
  - Import `Shared/Rules/*` and `Server/Core/DataConfig` with the `if script then ... else loadModule(...)` pattern so Lune (`require("../../src/ServerScriptService/Server/Domain/IdleSessionDomain")`) and Roblox Studio both resolve cleanly:
    ```luau
    local loadModule = require :: any
    local isRoblox = script ~= nil
    local ReplicatedStorage = if isRoblox then game:GetService("ReplicatedStorage") else nil
    ```
    (Wait: do NOT reference `game` in `Server/Domain/`! Instead, resolve via `script` parent traversal or pass dependencies / use `script.Parent.Parent.Core.DataConfig` when `script` exists, and check `ReplicatedStorage` ONLY in adapters, OR keep `Shared/Rules` imports inside `Server/Domain/` using a clean `if script then require((script:FindFirstAncestor("ServerScriptService") :: any).Parent.ReplicatedStorage.Shared.Rules.PenIdleRules) else loadModule(...)` — even cleaner: `local rulesRoot = if script then (script.Parent.Parent.Parent.Parent :: any).ReplicatedStorage.Shared.Rules else nil` -> zero `game` identifier in `Server/Domain/`!).
- **Zero Hardcoded UI Strings**:
  - All M5-A HUD & Prompt keys are ALREADY synced in `src/ReplicatedStorage/Core/LocalizationKeys.luau`:
    - `Common_GoldAmount`, `Common_OfflineReward`, `Common_Ready`
    - `Lobby_PvpOn_Label`, `Lobby_PvpOff_Label`, `Lobby_TrainingDummy_Name`
    - `Hud_GoldPerSec`, `Hud_PenLevel`, `Hud_DummyLevel`, `Hud_Mastery`, `Hud_MaxLevel`, `Hud_EggQueue`, `Hud_PenSlots`
    - `Hud_PlaceEgg_Btn`, `Hud_HatchEgg_Btn`, `Hud_UpgradePen_Btn`, `Hud_UpgradeDummy_Btn`, `Hud_HitDummy_Btn`
    - `Prompt_HitDummy`, `Prompt_HatchEgg`
    - `Grade_Common_Name` .. `Grade_Mythic_Name`, `Monster_*_Name`, `Egg_*_Name`
- Always use `--!strict` at the top of every Luau file.

## 4. Specification & Data Contracts

### 4.1 `src/ReplicatedStorage/Shared/Config/RemoteNames.luau`
```luau
--!strict
local RemoteNames = {
	Folder = "Remotes",
	IdleAction = "IdleAction",       -- Client -> Server RemoteEvent
	IdleStateSync = "IdleStateSync", -- Server -> Client RemoteEvent
}
return RemoteNames
```
Supported `IdleAction` payload shape (`action: string`, `payload: { [string]: any }?`):
- `"PlaceStarterEgg"`: places starter egg (`eggId = 1` / Forest Egg) if queue has room (whitebox loop trigger until Dungeon egg drops are wired in M5-C).
- `"HatchEgg"`: `{ eggUid: string?, destination: "Pen" | "Inventory"? }` — if `eggUid` omitted, hatches the first ready egg; if `destination` omitted, prefers `"Pen"` when pen has free slot else `"Inventory"`.
- `"UpgradePen"`: upgrades Pen level using Gold.
- `"UpgradeDummy"`: upgrades Dummy level using Gold.
- `"HitDummy"`: `{ weaponType: "Greatsword" | "Hammer" | "DualBlades" | "Staff"? }` (defaults to `"Greatsword"`).
- `"TogglePvp"`: toggles 1F opt-in PVP on/off for the player.

### 4.2 `src/ServerScriptService/Server/Domain/RequestGate.luau`
- Port from `D:\KDefenceSimulator\src\ServerScriptService\Services\RequestGate.luau`.
- Replace `typeof` with `type` so it runs cleanly in Lune and Roblox.
- Export `Options`, `RequestGate<K>`, `new`, `check`, `forget`, `userCount`, `keyCount`, `rejected`.

### 4.3 `src/ServerScriptService/Server/Domain/IdleSessionDomain.luau`
Pure Luau module (zero `game` / Roblox APIs).
```luau
export type IdleTablesInput = {
	consts: { { [string]: string } },
	grades: { { [string]: string } },
	monsters: { { [string]: string } },
	eggs: { { [string]: string } },
	facilities: { { [string]: string } },
}

export type IdleConfig = {
	pen: PenIdleRules.PenConfig,
	mastery: MasteryRules.MasteryConfig,
	starterEggId: number, -- default 1
}

export type IdleSnapshot = {
	gold: number,
	goldPerSec: number,
	hunterLevel: number,
	penLevel: number,
	dummyLevel: number,
	penSlotsMax: number,
	maxEggQueue: number,
	nextPenCost: number?, -- nil if max level
	nextDummyCost: number?, -- nil if max level
	masteryByWeapon: DataConfig.WeaponMastery,
	activeWeaponType: MasteryRules.WeaponType,
	eggs: { DataConfig.ProfileEgg },
	deployedMonsters: { DataConfig.ProfileMonster },
	inventoryCount: number,
	pvpEnabled: boolean,
	offlineEarned: number,
	serverNow: number,
}
```
Required pure functions (immutable — never mutate input `profile`):
1. `IdleSessionDomain.buildConfig(tables: IdleTablesInput): IdleConfig`
   - Parses `ConstDataSheet` (`MaxEggQueue`, `OfflineGoldCapHours`, `MasteryDamagePctPerPoint`), `GradeDataSheet`, `MonsterDataSheet`, `EggDataSheet` (using `WeightedRollRules.parseWeights`), `FacilityUpgradeDataSheet` (`FacilityType == "Pen"` / `"Dummy"`).
2. `IdleSessionDomain.cloneProfile(profile: DataConfig.PlayerProfile): DataConfig.PlayerProfile`
3. `IdleSessionDomain.onJoin(profile, config, now: number): (DataConfig.PlayerProfile, number)`
   - If `profile.lastActiveUnix > 0 and now > profile.lastActiveUnix`, accrues offline Gold via `PenIdleRules.accrueGold(..., true)` (respecting 12h `offlineCapSeconds` cap!).
   - Updates `lastActiveUnix = math.floor(now)`. Returns `(nextProfile, offlineEarned)`.
4. `IdleSessionDomain.tick(profile, config, now: number): (DataConfig.PlayerProfile, number)`
   - Accrues online Gold since `lastActiveUnix` via `PenIdleRules.accrueGold(..., false)` and sets `lastActiveUnix = math.floor(now)` (or tracks fractional tick via `now`; note `DataConfig.check` requires `lastActiveUnix` to be a non-negative integer, so keep `profile.lastActiveUnix = math.floor(math.max(0, now))` and only advance when `math.floor(now) > profile.lastActiveUnix`!).
5. `IdleSessionDomain.placeEgg(profile, config, eggId, eggUid, now): (boolean, DataConfig.PlayerProfile | string)`
6. `IdleSessionDomain.hatchEgg(profile, config, eggUid?, destination?, monsterUid, now, rng): (boolean, DataConfig.PlayerProfile | string, PenIdleRules.MonsterInstance?)`
   - If `eggUid == nil`, finds the first egg where `PenIdleRules.canHatch(egg, now)` is true (else returns `false, "NoReadyEgg"`).
   - If `destination == nil`, uses `"Pen"` if `#profile.penMonsters < levelCfg.penSlots` else `"Inventory"`.
7. `IdleSessionDomain.upgradePen(profile, config): (boolean, DataConfig.PlayerProfile | string)`
8. `IdleSessionDomain.upgradeDummy(profile, config): (boolean, DataConfig.PlayerProfile | string)`
9. `IdleSessionDomain.hitDummy(profile, config, weaponType): (boolean, DataConfig.PlayerProfile | string, number?)`
10. `IdleSessionDomain.buildSnapshot(profile, config, now, pvpEnabled, activeWeaponType, offlineEarned?): IdleSnapshot`

> **Important `DataConfig.check` compatibility**:
> - `DataConfig.check` requires `lastActiveUnix` to be a **non-negative integer** (`isNonNegativeInt`)!
> - Every profile returned by `IdleSessionDomain` MUST pass `DataConfig.check(profile)` (`valid == true`).

### 4.4 `src/ServerScriptService/Server/Adapters/IdleLoopAdapter.luau`
- Uses `TableData.rows(...)` to build `IdleConfig` via `IdleSessionDomain.buildConfig(...)`.
- Creates `ReplicatedStorage.Remotes` folder containing `IdleAction` (`RemoteEvent`) and `IdleStateSync` (`RemoteEvent`).
- Configures `RequestGate.new`:
  - `Capacity = 12`, `RefillPerSecond = 6`, `MaxActionLength = 32`, `Clock = os.clock`
  - `Actions = { PlaceStarterEgg = 0.25, HatchEgg = 0.25, UpgradePen = 0.25, UpgradeDummy = 0.25, HitDummy = 0.15, TogglePvp = 0.5 }`
- On `PlayerAdded`:
  - Assigns 1F Lobby plot slot via `LobbyLayoutRules.assignSlot` + `LobbyWhiteboxAdapter.setPlotOwner`.
  - Opens `PlayerStore.getDocument(player.UserId)` inside `pcall`:
    - If `ok and result.success`: uses `doc:GetCache()` and updates via `doc:SetCache(nextProfile)` on every mutation.
    - If `not ok or not result.success`:
      - In `RunService:IsStudio()`: `warn(...)` and run with an in-memory clone of `DataConfig.default` so local Studio Play testing always works cleanly without publishing!
      - Outside Studio: `player:Kick("Failed to load profile")` (never overwrite live data with defaults).
  - Runs `IdleSessionDomain.onJoin(...)`, syncs `IdleSnapshot` (with `offlineEarned`), and refreshes plot visuals (whitebox eggs on `EggSlot_1..4` with `ProximityPrompt` when ready, whitebox companion spheres/blocks inside pen, and `ProximityPrompt` on the player's `TrainingDummy` restricted to the plot owner!).
- Runs a lightweight 1-second server heartbeat loop (`task.spawn` with `task.wait(1)`) that calls `IdleSessionDomain.tick(...)` for active sessions, updates `doc:SetCache(...)` when gold changed, refreshes ready egg prompts, and fires `IdleStateSync` to each player.
- On `PlayerRemoving` & `game:BindToClose`:
  - Final tick + `doc:SetCache(...)` + `pcall(doc.Close, doc)`, `requestGate:forget(player.UserId)`, release lobby slot & clear plot dynamic visuals.

### 4.5 `src/StarterPlayer/StarterPlayerScripts/Client/IdleHudController.client.luau`
- Calls `Localization.preloadAsync()` on startup, listens to `Localization.onChanged` to re-render labels live if locale changes.
- Connects to `ReplicatedStorage.Remotes.IdleStateSync` and sends user clicks via `ReplicatedStorage.Remotes.IdleAction`.
- Creates a clean `ScreenGui` (`WildHunterHud`, `ResetOnSpawn = false`):
  - **Top HUD Card**: Gold icon via `ItemIconUtil.apply(imageLabel, 1)` (with graceful fallback badge if AssetId is still `0`) + formatted Gold (`BigNumberRules.format(snapshot.gold)`), `Hud_GoldPerSec`, `Hud_PenLevel`, `Hud_DummyLevel`, `Hud_Mastery` (for `activeWeaponType`), `Hud_EggQueue`, `Hud_PenSlots`.
  - **Offline Reward Banner**: Visible for 5 seconds when `snapshot.offlineEarned > 0`, formatted via `Localization.getText(LocalizationKeys.Common_OfflineReward, nil, { amount = BigNumberRules.format(snapshot.offlineEarned) })`.
  - **Bottom-Right Compact Action Bar**:
    - `Place Egg` (`Hud_PlaceEgg_Btn`) -> fires `"PlaceStarterEgg"`
    - `Hatch Egg` (`Hud_HatchEgg_Btn`) -> fires `"HatchEgg"`
    - `Upgrade Pen` (`Hud_UpgradePen_Btn` or `Hud_MaxLevel`) -> fires `"UpgradePen"`
    - `Upgrade Dummy` (`Hud_UpgradeDummy_Btn` or `Hud_MaxLevel`) -> fires `"UpgradeDummy"`
    - `Train Dummy` (`Hud_HitDummy_Btn`) -> fires `"HitDummy"`
    - `PVP ON / OFF` (`Lobby_PvpOn_Label` / `Lobby_PvpOff_Label`) -> fires `"TogglePvp"`

## 5. Edge Cases to Cover in Tests
1. `tests/unit/RequestGate.spec.luau`:
   - Unknown action rejected as `"BadValue"` without polluting cooldown keys (`keyCount == 0`).
   - Action within cooldown rejected as `"Cooldown"`, passes after clock advances.
   - Burst exceeding `Capacity` rejected as `"RateLimited"`, refills over time (`RefillPerSecond`).
   - `forget(user)` decrements `userCount` and clears state cleanly.
2. `tests/unit/IdleSessionDomain.spec.luau`:
   - Loads real M1 sheets (`ConstDataSheet`, `GradeDataSheet`, `MonsterDataSheet`, `EggDataSheet`, `FacilityUpgradeDataSheet`) via `CsvParser` and calls `IdleSessionDomain.buildConfig`.
   - `onJoin` caps offline gold at 12 hours (`43200s`) even if player returns after 48 hours, and keeps `DataConfig.check(profile) == true`.
   - Full loop: `placeEgg` -> `hatchEgg` (before ready fails `"NotReady"`, after ready succeeds and places in Pen; auto-routes to `"Inventory"` once Pen slots are full!) -> `tick` accrues Gold -> `upgradePen` -> `hitDummy` increases mastery -> `upgradeDummy` -> `buildSnapshot` returns accurate `goldPerSec`, `nextPenCost`, `nextDummyCost`, `inventoryCount`.
   - `DataConfig.check(profile)` passes after **every single** transition.
   - Immutability check: original `profile` table is never mutated by any domain call.

## 6. Acceptance Criteria (Automated Tests Only)
- [x] `RequestGate.luau` and `IdleSessionDomain.luau` are 100% pure Luau with `--!strict` (zero Roblox globals).
- [x] `IdleLoopAdapter.luau`, `IdleHudController.client.luau`, `LobbyWhiteboxAdapter.luau`, and `ServerBootstrap.server.luau` use `--!strict`, `LocalizationKeys` (zero hardcoded UI text), and pass `selene src` + `stylua --check`.
- [x] `rojo sourcemap default.project.json --output NUL` exits `0`.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + `content-check` + `lune`).
