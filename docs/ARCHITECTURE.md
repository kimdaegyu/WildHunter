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
- **Slot-Instanced 3-Lane Dungeons (`DungeonRuntimeDomain` / `DungeonRuntimeAdapter`, `TASK-056..057, 075..079`)**:
  - `world.floors` is keyed by the creator's **`ownerUserId`** (NOT content floor number). `memberOwner[userId]` maps each hunter to their active instance key, while `playerFloor[userId]` retains the content floor number (`1..15`) for BGM, biome atmosphere, and lobby-vs-dungeon checks.
  - Each hunter owns at most one fence-slot height (`originY = -500 * slotIndex`). Creating a different floor dissolves the owner's previous instance and returns other party members to the 1F Lobby; when the last hunter leaves, the instance is released.
  - `EntryMode = Solo` floors are solo-only (1 player). `EntryMode = Party` floors allow creating as either `Solo` or `Party` (`CreateFloor { floor, entryMode }`) and converting `Solo -> Party` mid-run (`OpenToParty`, permitted even during an active boss barrier where joiners wait outside; blocked after `bossCleared == true`). The entrance selector lists open party instances with the dungeon master's display name (`ownerName`).
  - **Boss Arena 3-Doorway Wall, 2-Stage Aggro Seal & Clear Return**: The circular boss arena has permanent outer wall segments (`CanCollide = true`) with **3 open doorways (`South`, `West`, `East`)**. Hunters enter freely through any doorway without triggering the seal; all 3 doorways seal (`barrierActive = true`) only when the Boss acquires aggro within `AggroRadius` and begins its first attack (or receives a first strike from a hunter inside `bossZonePlayers`). Wiping/emptying `bossZonePlayers` emits a full `"BossReset"` (1P HP reset, home snap, animation `Idle` reset, telegraph/debris/break-FX restoration, doorways open). Killing the Boss sets `bossCleared = true` (immediately blocking party joins), opens the doorways, and runs a unified `10s` clear-return countdown (`BossClearReturnDelaySec`) that returns all instance members to 1F Lobby (including cage carriers).
  - **Right-Lane Buff Shrine (`DungeonShrineRules`)**: One-time per-instance shrine on the Right lane grants all instance hunters `+25%` Attack (`ShrineAtkMult`) and `+20%` MoveSpeed (`ShrineMoveSpeedBonus`) until that instance clears or the recipient leaves. `ShrineBuffActive` survives death, respawn and encounter resets. Members joining after activation receive no retroactive grant.
  - **Field pursuit** retains a living target on the same walkable field beyond the old 85-stud home radius. `FieldRouteRules` routes pursuit and return trips across deck seams. Arrival and boss-entrance protection prevent fresh aggro, hits and client pushout. Chasers follow at six studs. Boss arena entry, death or departure releases the target.
  - **Dungeon visuals** use the collidable crossing plate as the single visible deck. BridgeStyle selects the material. Side crossings share the arena Z axis and the perimeter meets the gate piers. The arrival portal only marks the spawn. Use the top-left return action to leave. Volcanic tiers retain daylight at noon. Water uses two tinted moving textures with independent U/V periods on a solid regional base.
- **Field Mobs (`FieldMobDomain` / `FieldMobController`)**:
  - `MobMotionCodec` sends absolute unreliable room snapshots. At 10 simulation ticks/s, include attacks, deaths and mobs within 75 studs every tick, other mobs through 140 every two ticks, farther every three. Join and cleave force snapshots. A living visual tolerates 0.95s without a sample. This does not throttle damage or shot emission.
  - `FieldReplication` sends reliable shot batches. Version 3 uses a 12-byte header with the adapter server timestamp, 28 bytes per spawn (including the firing mob ID and u16 aim distance at 1/64 stud) and 6 per early end. Monster IDs 1..65534, local XZ ±500, range <1024. Server advances only elapsed time since launch, evaluates relative swept XZ contact in front of arena surfaces and clips at range. Clients reconstruct straight trajectories from server time and velocity. Normal range expiry is local. Wand and crossbow visuals start at the firing rig’s VFX_Origin when available. Wand shots use one constant velocity toward the target position at launch, continuing on that line on a miss. Crossbow shots converge over eight studs. Legacy v1 batches use the server origin and v2 lacks aim distance. Field damage notifications carry the attacker’s weapon ID for local hit audio.
  - Nearby field packs take a direct line across clear deck seams within 48 studs. Water and long crossings retain the route graph. Formation slots govern attack permission. In range, waiting mobs hold position and shooters never backpedal for distance. Collision separation remains active.
  - **Second-row melee (TASK-351)**. Authored pack swords and hammers can start up to AttackRange + HitRadius / 2 (7.75 and 8.5 studs) when their normal approach point would overlap a closer front-line melee mob chasing the same hunter. Front rank requires native reach and distance <= 6.5. Resolve before attack grants each tick. Existing four melee slots per target and hit-time checks still apply.
  - Kettlebell lobs resolve their local landing at the disk center with a pooled shockwave and spatial impact cue. Early cancellations stay silent. Local field impact windows use 80 ms for sound and 50 ms for sparks, with a separate critical upgrade. Only successful emissions spend a window.
  - Lane spawns use walkable footprints at least 4.5 studs apart, including side banks outside the rectangular legacy hunt zone. Resolve whole formations before assigning IDs.
  - **On-Demand 3-Lane Pack Lifecycle (`TASK-076`)**: Packs authored in `CenterPacks` / `LeftPacks` / `RightPacks` start as lightweight `Pending` metadata and materialize into active mobs only when a hunter enters `MobPackTriggerRadiusStuds` (`95` studs), inheriting the active party `hpMultiplier`. Idle packs beyond `MobPackSleepRadiusStuds` (`165` studs) enter `Sleeping`. Mobs do not respawn (`MobRespawnSec = 0`) and are pruned from `swarm.mobs` after `deadGraceSec (0.6s)`. Left-lane `IsElite` monsters render at `1.35×` scale with gold `★` nameplates and drop guaranteed Diablo equipment.
  - `DungeonRuntimeAdapter.applyPlayerMobCleave` returns `(killedCount: number, totalHpLost: number)` (`0, 0` on miss/failure) so `CombatRuntimeAdapter` drives both field kill cooldown reduction (`FieldKillCooldown`) and actual-HP-lost Special lifesteal (`Lifesteal`).
- **Combat & Boss Authority (`CombatSessionDomain` / `CombatRuntimeAdapter` / `DungeonRuntimeAdapter`)**:
  - Server owns boss FSM transitions, HP, part-break state, and authoritative hit validation (`applyPlayerBossHit` returns `(accepted: boolean, hpLost: number)`).
  - **Server-Authoritative Combat Gauge (`TASK-063`)**: Gauge increases ONLY on server-validated, non-evaded hits and is deducted immediately on Special (`Q`) activation via `CombatAction: SpecialStart { attackSerial }` (RequestGate `0.25s`, tracked by non-persisted `CombatantState.specialPaidSerial`, reset to `-1` on weapon switch/death; legacy hits without prior `SpecialStart` still deduct on first hit). Server replicates `CombatGauge` as a `Player` attribute (`syncBuffAttributes`); client predicts local deduction on `Q` and holds a `0.5s` grace window against stale higher server values.
  - **Full-Charge Overdrive & Hit Broadcasts (`TASK-060..061, 064..065`)**: Server replicates `FullChargeBuffUntilServer` (`Workspace:GetServerTimeNow() + remaining`), `FullChargeBuffMult`, and `FullChargeBuffVfx` via `Player` attributes; `CombatHitBroadcast` carries `isFieldMob`, `fullChargeBuffTriggered`, `fullChargeBuffMult`, `isOverdriveFinish`, plus targeted `FieldKillCooldown` and `Lifesteal` events.
  - **14-Slot Hybrid Equipment, Non-Overlapping Skill Tree & Replicated Stat Attributes (`TASK-068..074`)**:
    - Pure rules: `EquipmentAffixRules` (14-slot identity, 5-grade continuous/staged rolls, narrow-pool +30% overflow, 7 staged caps, Crit 80% cap, Defense `K=250`), `EquipmentDropRules` (Diablo field/boss loot + MagicFind scaling), `EquipmentUiRules` (11-stat HUD formatting, `+N Excess` badges, `TempShield` HUD bar, and `droppedGear` callout/toast extraction without duplicating legacy `accessory`).
    - Authoritative incoming player damage (`Boss`, `FieldMob`, `LobbyPVP`) routes through `CombatRuntimeAdapter.applyIncomingDamageToPlayer(player, rawDamage, { alreadyCheatResolved })` (Defense `K=250` -> 8s overheal `TempShield` absorption -> single cheat resolution -> `InCombat` 5s tag).
    - Replicated `Player` attributes for client prediction & HUD: `Skill1Unlocked`, `Skill2Unlocked`, `Skill1MoveDistMult`, `Skill1CooldownMult`, `Skill2RangeMult`, `Skill2CooldownMult`, `EquipDefense`, `MoveSpeedMult`, `MoveSpeedNonCombatBonus`, `EvadeDistMult`, `EvadePostHasteActive`, `FocusChargeReduce`, `DummyFreeSpecialActive`, `InCombat`, `TempShield`, `ShrineAtkMult`, `ShrineMoveSpeedBonus`, `ShrineBuffActive`, and `ActiveDungeonFloor` (`0` = 1F Lobby).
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


## Gym encounters and Pen workouts (TASK-155–160)

BossVisual scales unplaced clones once before measurement. Server and client derive reach from the same BossScale. Pattern ranges stay in combat data. An instance GUID and boss reset sequence identify an intro. The client joins the server timeline via introEpoch, including Tutorial and B1 sharing a floor number.

IdleLoopAdapter ticks PenWorkoutAdapter with an independent RNG. Replicated CompanionUid tokens carry the station, clip, server start, cycle, repetitions and eligibility deadline. A removed token relinquishes its station. Plot upgrades cancel active reservations. PenWorkoutDriver renders nearby pen props, motion, soft separation at 10 Hz and quiet proximity sounds. Idle income and save shape are unchanged. The plot pivot faces the entrance at local −Z. Exercise points are stable PlotGround attachments for future gym skins.

## Scoped client resources (TASK-358)

ResourceAdmission pairs client readiness with Idle session availability. ResourceManifest sends typed IDs for initial groups or a requested floor. ResourceController merges UI pages and uses ResourceManager to retain shared probes, promote pending assets on acceptance and drop released owners. DungeonRuntimeAdapter plans on domain copies, checks room identity and recalculates eligibility at commit. PrefabRegistry tracks shared field, pen and reveal models by owner. See [inventory, budgets and pending Studio checks](resources/README.md).
