# WildHunter Architecture Contract

## 1. Core Pillar Integration
WildHunter connects three gameplay loops through a single data-driven economy:

```text
[Idle Loop: Capture Cages, Tame & Raise Beasts]
        │  passive income + companion power multipliers
        ▼
[Field Loop: Hack-and-Slash Zone Farming]
        │  fast mob clears -> crafting mats, boss keys, rare capture cages
        ▼
[Boss Loop: Monster Hunter Skill Arena]
        │  part breaks & skill clear -> mythic capture cages, endgame weapons, next zone unlock
        └─────────────────────────────────────────────────────────────▲
```

## 2. Directory & Dependency Rules
| Layer | Path | Roblox API Allowed? | Tested By |
|---|---|---|---|
| **Core Foundation** | `src/ReplicatedStorage/Core/`, `src/ServerScriptService/Server/Core/`, `src/ServerStorage/Packages/DocumentService/` | Split (`CsvParser`, `AtlasLayoutRules`, `DataConfig` pure; `Localization`, `TableData`, `AtlasUtil`, `ResponsiveCanvas`, `InputMode`, `PlayerStore`, `TerrainFloorProbe` thin adapters) | Lune unit tests + Studio smoke test |
| **Excel Data Sheets** | `src/ReplicatedStorage/Shared/Table/*.xlsx` -> `*.txt` | No (serialized via `scripts/sync_tables.py`) | `sync_tables.py --check` + Lune tests |
| **Localization** | `src/localization/WildHunter.csv` (BOM) -> `WildHunter.rojo.csv` (no BOM) | No (synced via `scripts/sync_localization.py`) | `sync_localization.py --check` |
| **Config** | `src/ReplicatedStorage/Shared/Config/` | No (pure tables / typed loaders over `TableData`) | Lune schema & balance tests |
| **Shared Rules** | `src/ReplicatedStorage/Shared/Rules/` | No (100% pure Luau) | Lune unit tests |
| **Shared Util** | `src/ReplicatedStorage/Shared/Util/` | Minimal / pure preferred | Lune unit tests |
| **Server Domain** | `src/ServerScriptService/Server/Domain/` | No (pure state machines/ledgers) | Lune unit & sim tests |
| **Server Adapters** | `src/ServerScriptService/Server/Adapters/` | Yes (DataStore, Remotes, Workspace) | Studio smoke test |
| **Client Adapters & UI** | `src/StarterPlayer/StarterPlayerScripts/Client/` | Yes (Input, VFX, Camera, HUD) | Studio smoke test |

### Dependency Direction
- `Adapters` -> may require `Domain`, `Rules`, `Config`, `Util`, `Core`
- `Domain` -> may require `Rules`, `Config`, `Util` (never `Adapters` or Roblox globals)
- `Rules` -> may require `Config`, `Util` (never `Domain` or `Adapters`)

## 3. Data-Driven Content & Global Localization Strategy
- **Excel First**: Tunable data (items, capture cages via `EggDataSheet.xlsx`, companions, zones, mob waves, boss patterns, weapons, and audio cues via `SoundDataSheet.xlsx`) is authored in `src/ReplicatedStorage/Shared/Table/*.xlsx` and serialized to `.txt` StringValues by `python scripts/sync_tables.py`.
- **Global Localization**: Primary source language is English (`en-us`), with English (`Source`) + Korean (`ko`) maintained during development and extra locale columns (`ja`, `es`, `pt`, ...) appendable later without code changes. All UI strings go through `ReplicatedStorage.Core.Localization` + `LocalizationKeys`.
- **Atlas Policy**: High-volume 2D assets (item icons, monster icons, capture cage/companion portraits) MUST use 1024×1024 sprite atlases built by `scripts/build_atlases.py` and loaded via `ReplicatedStorage.Core.AtlasUtil`.
- **Persistence**: Uses `DocumentService v1.2.2` (`ServerStorage.Packages.DocumentService`) + `Server.Core.PlayerStore` / `DataConfig` ported from `CoreTemplate`.

## 4. Network, Instancing & Combat Authority Boundaries
- **Slot-Instanced Dungeons (`DungeonRuntimeDomain` / `DungeonRuntimeAdapter`, `TASK-056..057`)**:
  - `world.floors` is keyed by the creator's **`ownerUserId`** (NOT content floor number). `memberOwner[userId]` maps each hunter to their active instance key, while `playerFloor[userId]` retains the content floor number (`1..15`) for BGM, biome atmosphere, and lobby-vs-dungeon checks.
  - Each hunter owns at most one fence-slot height (`originY = -500 * slotIndex`). Creating a different floor dissolves the owner's previous instance and returns other party members to the 1F Lobby; when the last hunter leaves, the instance is released.
  - `EntryMode = Solo` caps at 1 player; `EntryMode = Party` allows up to `MaxPlayers` via `CreateFloor` / `JoinFloor` actions (`Dungeon.CreateFloor.Btn` / `Dungeon.JoinFloor.Btn`).
- **Field Mobs (`FieldMobDomain` / `FieldMobController`)**:
  - Batch spawn/state replication via compact `MobMotionCodec` buffers (never per-frame RemoteEvents per mob).
  - Mobs spawn in 5–7 mob packs with pack-aggro chaining (`PACK_AGGRO_RADIUS_STUDS = 24`); death knockback tumble is client-cosmetic inside the existing `Workspace:BulkMoveTo` pass.
  - `DungeonRuntimeAdapter.applyPlayerMobCleave` returns `(killedCount: number, totalHpLost: number)` (`0, 0` on miss/failure) so `CombatRuntimeAdapter` drives both field kill cooldown reduction (`FieldKillCooldown`) and actual-HP-lost Special lifesteal (`Lifesteal`).
- **Combat & Boss Authority (`CombatSessionDomain` / `CombatRuntimeAdapter` / `DungeonRuntimeAdapter`)**:
  - Server owns boss FSM transitions, HP, part-break state, and authoritative hit validation (`applyPlayerBossHit` returns `(accepted: boolean, hpLost: number)`).
  - **Server-Authoritative Combat Gauge (`TASK-063`)**: Gauge increases ONLY on server-validated, non-evaded hits and is deducted immediately on Special (`Q`) activation via `CombatAction: SpecialStart { attackSerial }` (RequestGate `0.25s`, tracked by non-persisted `CombatantState.specialPaidSerial`, reset to `-1` on weapon switch/death; legacy hits without prior `SpecialStart` still deduct on first hit). Server replicates `CombatGauge` as a `Player` attribute (`syncBuffAttributes`); client predicts local deduction on `Q` and holds a `0.5s` grace window against stale higher server values.
  - **Full-Charge Overdrive & Hit Broadcasts (`TASK-060..061, 064..065`)**: Server replicates `FullChargeBuffUntilServer` (`Workspace:GetServerTimeNow() + remaining`), `FullChargeBuffMult`, and `FullChargeBuffVfx` via `Player` attributes; `CombatHitBroadcast` carries `isFieldMob`, `fullChargeBuffTriggered`, `fullChargeBuffMult`, `isOverdriveFinish`, plus targeted `FieldKillCooldown` and `Lifesteal` events.
  - **14-Slot Hybrid Equipment, Non-Overlapping Skill Tree & Replicated Stat Attributes (`TASK-068..073`)**:
    - Pure rules: `EquipmentAffixRules` (14-slot identity, 5-grade continuous/staged rolls, narrow-pool +30% overflow, 7 staged caps, Crit 80% cap, Defense `K=250`), `EquipmentDropRules` (Diablo field/boss loot + MagicFind scaling), `EquipmentUiRules` (11-stat HUD formatting & `+N Excess` badges).
    - Authoritative incoming player damage (`Boss`, `FieldMob`, `LobbyPVP`) routes through `CombatRuntimeAdapter.applyIncomingDamageToPlayer(player, rawDamage, { alreadyCheatResolved })` (Defense `K=250` -> 8s overheal `TempShield` absorption -> single cheat resolution -> `InCombat` 5s tag).
    - Replicated `Player` attributes for client prediction & HUD: `Skill1Unlocked`, `Skill2Unlocked`, `Skill1MoveDistMult`, `Skill1CooldownMult`, `Skill2RangeMult`, `Skill2CooldownMult`, `EquipDefense`, `MoveSpeedMult`, `MoveSpeedNonCombatBonus`, `EvadeDistMult`, `EvadePostHasteActive`, `FocusChargeReduce`, `DummyFreeSpecialActive`, `InCombat`, `TempShield`, and `ActiveDungeonFloor` (`0` = 1F Lobby).
    - `IdleLoopAdapter` lazy-requires `EquipmentRuntimeAdapter` to pull `EnclosureGoldRate` / `DummyMasteryRate` bonuses (`resolveIdleBonuses`) without circular dependency.
- **Persistence**: Uses `DocumentService v1.2.2` session locking via `Server.Core.PlayerStore` / `DataConfig` (Schema v5: 14-slot `Belt`/`Bracers`/`Earring`/`Charm` alignment + per-item `affixes`).

## 5. Cross-Platform Responsive UI Standard
- **Single Design Space (`1920 × 1080`)**: All client HUDs and modals mount under `ReplicatedStorage.Core.ResponsiveCanvas`, backed by pure `Shared.Rules.ResponsiveUiRules`. `ScreenGui.ScreenInsets = DeviceSafeInsets`, uniform `UIScale` (`min(safeW / 1920, safeH / 1080)`), and live resize listeners keep UI proportions consistent across Mobile Phones, Tablets/iPads, PC 1080p/1440p/4K, and PC Windowed mode.
- **Touch Safe Zones & Input Detection**: Bottom-right (`Y >= 0.66`) is reserved for the 6-button Mobile Jump/Combat Touch pad (`Attack`, `Jump`, `Dodge`, `Skill1`, `Skill2`, `Special`); `ReplicatedStorage.Core.InputMode` switches between `"Keyboard"`, `"Touch"`, and `"Gamepad"` dynamically.
- **3D World Labels**: All `BillboardGui`s use stud-based `UDim2.fromScale(studsW, studsH)` (never pixel offsets). Full spec in `docs/UI_GUIDELINES.md`.

## 6. Smooth Terrain, Floor Elevation & Biome Atmosphere Contract (`TASK-050..058`)
- **Pure Elevation & Biome Rules (`Shared.Rules.EnvironmentRules`)**:
  - `Server.Core.TerrainFloorProbe.hasFloorAt(originY)` samples 5 XZ voxel points (`ReadVoxels` at 4-stud resolution inside `pcall`); when authored Smooth Terrain is present (`>= 3/5` solid), `LobbyWhiteboxAdapter` and `DungeonRuntimeAdapter` hide overlapping whitebox floor slabs while keeping anchors and invisible safety boundaries intact.
  - **Single-Plane Occupancy Standard (`TASK-058`)**: `scripts/studio/generate_flat_terrain.luau` (kept outside `src/` so Rojo never syncs it) fills every 500×500 lobby (`Y = 0`) and stage-slot (`Y = -500 * slotIndex`) column using the uniform `flatFillLayers` profile (`0.5 / 1 / 0.5` across `surfaceY - 12 / -8 / -4`) and does **NOT** use `flatTerrainCap` (a full top voxel lifts the collision plane ~2 studs). Only materials vary across regions.
  - **Materials & Anti-Wave Guarantees**:
    - `Terrain.Decoration = false` (`LOBBY_FLOOR_PAINT.decorationEnabled = false`).
    - 1F Lobby (`Y = 0`): `LeafyGrass` lawn, `Pavement` `(164, 158, 146)` central disc (`radius = 75`) and radial paths *(replaces `Cobblestone`/`Slate` which introduced surface waves)*, `Ground` pen interiors and dummy pads.
    - B1F–B3F (`ForestCavern`): `Grass` field, `Ground` path/pads, and **`Limestone`** boss arena *(replaces `Rock`, whose collision mesh waves even on flat voxels)*.
  - **Boss Telegraph Surface Elevation (`TASK-053`)**: `DungeonRuntimeAdapter` raycasts `Workspace.Terrain` downward at telegraph spawn (`EnvironmentRules.resolveTelegraphSurfaceY`) and places telegraph base/fill slabs at `+0.65 / +0.95` studs above the walk surface (`thickness = 0.18`) so danger markers never clip under Terrain while keeping hit-detection logic unchanged.
  - **Perimeter Borders & Client Atmosphere**: Dungeon perimeters use four 30-stud-high, 10-stud-thick `Part` walls (not terrain voxels). `EnvironmentController.client.luau` tweens per-biome `Lighting`/`Atmosphere`/`SunRays` presets keyed by `DungeonStateSync.activeFloor` and disables `SunRays` under `ReducedVfx`.
