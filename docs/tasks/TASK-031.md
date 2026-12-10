# TASK-031: Zone 1 (B1F) Official Spatial Layout & Boss Entrance Drop Preview

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High` *(well-scoped pure spatial/preview rules, FieldMobDomain safe-zone guards, whitebox-safe landmark props, and a standard ModalShell preview UI)*
- **Status**: DONE
- **Pillar**: HackAndSlash / BossAction (Phase 3-C of `docs/ROADMAP_V1.md` — Final Phase 3 Ticket)

## 1. Goal (1-2 sentences)
Upgrade dungeon floors (starting with Zone 1 / B1F) to the official 4-zone spatial progression (**Warp Arrival Safe Zone -> Field Mob Hunting Zone -> Boss Entrance Safe Zone with Gate + Boss Info/Drop Preview + Boss-Death Respawn -> Boss Arena**) with pure-Luau spatial & drop-preview rules, field-mob safe-zone protection, whitebox-safe landmark props (`Prop_DungeonWarpGate`, `Prop_BossEntranceGate`, `BossInfoSign`), and a Boss Info & Drop Preview modal.

## 2. Scope & Files
### Create
- `src/ReplicatedStorage/Shared/Rules/BossDropPreviewRules.luau`
  - 100% pure Luau (`--!strict`, ZERO Roblox globals): builds an immutable `BossEntrancePreview` DTO from floor/monster/boss-part/accessory/item/egg data (Boss stats, Gold & Hunter EXP drops, Capture Cage drop chance, material drops, part-break bonus drops, and normalized Boss Accessory drop shares).
- `tests/unit/Zone1LayoutAndPreview.spec.luau`
  - Pure Lune unit tests covering the 4-zone spatial invariants, zone classification & safe-zone queries (`WarpArrival`, `FieldHunting`, `BossEntrance`, `BossArena`, NaN/Inf safety), `FieldMobDomain` spawning inside `fieldHuntZone` & ignoring players inside Warp Arrival and Boss Entrance safe zones, `DungeonRuntimeDomain.onPlayerDeath` respawning into safe zones, and `BossDropPreviewRules.build` against real B1F (`AshWyvern`) tables.

### Modify — Pure Rules, Domain & Localization
- `src/ReplicatedStorage/Shared/Rules/DungeonLayoutRules.luau`
  - Keep ALL existing `FloorLayout` coordinates (`deckCenter`, `dungeonEntrance = (0, originY+4, 140)`, `bossArenaCenter = (0, originY, -110)`, `bossArenaRadius = 64`, `bossEntrance = (0, originY+4, -32)`, `bossSpawn = (0, originY+4, -124)`) **unchanged**.
  - Add `ZoneId`, `Bounds2D`, and additive layout fields (`warpSafeRadius`, `fieldHuntZone`, `bossEntranceSafeRadius`, `bossGatePos`, `bossInfoSignPos`, `guidePathStart`, `guidePathEnd`).
  - Export pure queries: `isInWarpSafeZone`, `isInBossEntranceZone`, `isInFieldHuntZone`, `isSafeFromFieldMobs`, and `classifyZone`.
- `src/ServerScriptService/Server/Domain/FieldMobDomain.luau`
  - Spawn field mobs strictly inside `layout.fieldHuntZone` in `isValidHome` (with safe fallback to full deck outside arena + safe zones only if `fieldHuntZone` cannot fit `needed` slots).
  - Update `isEligible(player, layout)` to ignore players where `DungeonLayoutRules.isSafeFromFieldMobs(player.x, player.z, layout)` is `true` (Boss Arena, Warp Arrival safe zone, or Boss Entrance safe zone).
  - Keep `clampAliveMob` unchanged so existing synthetic tests in `FieldMobDomain.spec.luau` pass with zero regression.
- `src/localization/WildHunter.csv` (+ regenerated `src/ReplicatedStorage/Core/LocalizationKeys.luau` via `scripts/sync-content.ps1 -LocalizationOnly`)
  - Append 13 EN+KO keys listed in Section 4.3.

### Modify — Server Adapter & Client HUD
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`
  - Upgrade `buildFloor(floorNumber)` to construct the 4-zone spatial landmarks with prefab-swap hooks (`ServerStorage/Prefabs/Prop_DungeonWarpGate`, `ServerStorage/Prefabs/Prop_BossEntranceGate`, falling back to clean whitebox structures):
    1. **Warp Arrival Zone**: safe zone floor pad (`radius = layout.warpSafeRadius`), `Prop_DungeonWarpGate` arch, stud-scaled `BillboardGui` (`UDim2.fromScale(12, 2.8)`), and a `ProximityPrompt` (`Prompt_ReturnLobby`) that calls `tryLeave(player)`.
    2. **Field Mob Hunting Zone**: distinct ground biome slab covering `layout.fieldHuntZone`, central stone guideway strip (`guidePathStart -> guidePathEnd`), and low perimeter boundary pillars.
    3. **Boss Entrance Zone**: safe threshold pad (`radius = layout.bossEntranceSafeRadius`) around `layout.bossEntrance`, `Prop_BossEntranceGate` archway at `layout.bossGatePos` with live status stud-scaled `BillboardGui` (`UDim2.fromScale(14, 3.0)`), and `BossInfoSign` board at `layout.bossInfoSignPos` (facing `+Z`) with a `ProximityPrompt` (`Prompt_InspectBossGate`) that pushes `DungeonStateSync` with `openBossPreview = true`.
    4. **Boss Arena**: circular stone arena deck plate (`diameter = layout.bossArenaRadius * 2`) beneath existing 24-segment barrier.
  - Orient arriving/respawning players facing North (`-Z`, looking along the progression path toward the Field Zone / Boss Gate) in `tryEnter` and `onCharacterAdded`.
  - Precompute `bossPreviewByFloor[floorNumber]` in `init()` via `BossDropPreviewRules.build` and include `bossPreview` + `openBossPreview: boolean` in `DungeonStateSync` payloads; keep the Boss Gate `BillboardGui` status label updated live (`Ready` / `Battle In Progress` / `Respawns in Xs`).
  - Clean up all new prompt connections on `BindToClose`.
- `src/StarterPlayer/StarterPlayerScripts/Client/DungeonHudController.client.luau`
  - Parse optional `openBossPreview: boolean` and `bossPreview` from `DungeonStateSync`.
  - Add a responsive Style-1 `ModalShell` (`BossPreviewModal`, width `<= 1080`, height `<= 760`) displaying Boss Name, Floor Name, Unlock Level, Boss HP, Gold & Hunter EXP rewards, Capture Cage drop chance, Material drops, Part Break bonuses, and Boss Accessories list (all localized via `LocalizationKeys`, cleaned up on `Destroying`).

### Out of Scope (Do NOT touch)
- Excel data sheets (`*.xlsx` / `*.txt`).
- Combat rules/adapters (`CombatActionFSM`, `CombatCcRules`, `CombatRuntimeAdapter`, `CombatController`) and Lobby adapters (`LobbyWhiteboxAdapter`, `IdleLoopAdapter`).
- Dropping real Tripo 3D `.rbxm`/Prefab models (`TASK-032`), Animation bindings (`TASK-033`), or Production VFX/Atlases (`TASK-034`).

## 3. Architecture & Safety Constraints
- **Pure Logic Boundary**: `DungeonLayoutRules.luau`, `BossDropPreviewRules.luau`, and `FieldMobDomain.luau` MUST use `--!strict`, contain **ZERO** Roblox globals, never mutate caller inputs, and sanitize `NaN` / `±Inf` / negative inputs.
- **Exact Coordinate Preservation**: `DungeonLayoutRules.computeFloorLayout(1, -500, 500)` MUST keep all existing field values identical (`bossArenaCenter = (0, -500, -110)`, `bossArenaRadius = 64`, `dungeonEntrance = (0, -496, 140)`, `bossEntrance = (0, -496, -32)`, `bossSpawn = (0, -496, -124)`) so `DungeonLayoutRules.spec.luau`, `FieldMobDomain.spec.luau`, and `FieldFarming.spec.luau` pass unchanged.
- **Responsive UI & 3D Billboard Rules**:
  - `BossPreviewModal` MUST live on the existing `ResponsiveCanvas` (`WildHunterDungeonHud`) using `ModalShell`, within safe modal bounds (`<= 1280×860`), with zero hardcoded strings.
  - Every 3D `BillboardGui` on Warp Gate / Boss Gate MUST use stud-scaled `UDim2.fromScale(studsW, studsH)` (NEVER pixel `UDim2.fromOffset`) with `UITextSizeConstraint` (`MinTextSize = 20`).

## 4. Specification & Data Contracts

### 4.1 `DungeonLayoutRules.luau` Additive Contracts
```luau
export type ZoneId = "WarpArrival" | "FieldHunting" | "BossEntrance" | "BossArena" | "DeckPerimeter"

export type Bounds2D = {
	minX: number,
	maxX: number,
	minZ: number,
	maxZ: number,
}

export type FloorLayout = {
	-- existing fields unchanged:
	floor: number,
	originY: number,
	sizeStuds: number,
	deckCenter: Vec3,
	dungeonEntrance: Vec3,
	bossArenaCenter: Vec3,
	bossArenaRadius: number,
	bossEntrance: Vec3,
	bossSpawn: Vec3,
	-- additive Zone 1 official spatial fields:
	warpSafeRadius: number,
	fieldHuntZone: Bounds2D,
	bossEntranceSafeRadius: number,
	bossGatePos: Vec3,
	bossInfoSignPos: Vec3,
	guidePathStart: Vec3,
	guidePathEnd: Vec3,
}

function DungeonLayoutRules.isInWarpSafeZone(x: number, z: number, layout: FloorLayout): boolean
function DungeonLayoutRules.isInBossEntranceZone(x: number, z: number, layout: FloorLayout): boolean
function DungeonLayoutRules.isInFieldHuntZone(x: number, z: number, layout: FloorLayout): boolean
function DungeonLayoutRules.isSafeFromFieldMobs(x: number, z: number, layout: FloorLayout): boolean
function DungeonLayoutRules.classifyZone(x: number, z: number, layout: FloorLayout): ZoneId
```
- **Canonical Values** (for `sizeStuds = 500`, `arenaZ = -110`, `bossArenaRadius = 64`):
  - `warpSafeRadius = 22` (centered at `dungeonEntrance = (0, deckY + 4, 140)` -> safe Z band `118..162`)
  - `fieldHuntZone = { minX = -150, maxX = 150, minZ = 0, maxZ = 108 }` (clamped inside `sizeStuds * 0.5 - 10` if `sizeStuds` is smaller)
  - `bossEntranceSafeRadius = 18` (centered at `bossEntrance = (0, deckY + 4, -32)` -> safe Z band `-50..-14`, clipped against `BossArena` priority)
  - `bossGatePos = { x = 0, y = deckY, z = arenaZ + ARENA_RADIUS + 2 }` (`(0, deckY, -44)`)
  - `bossInfoSignPos = { x = -14, y = deckY, z = arenaZ + ARENA_RADIUS + 12 }` (`(-14, deckY, -34)`)
  - `guidePathStart = { x = 0, y = deckY, z = 122 }`, `guidePathEnd = { x = 0, y = deckY, z = -42 }`
- **`classifyZone(x, z, layout)`**:
  - Non-finite `(x, z)` -> `"DeckPerimeter"`.
  - Priority order: `isInsideBossArena` -> `"BossArena"`, `isInWarpSafeZone` -> `"WarpArrival"`, `isInBossEntranceZone` -> `"BossEntrance"`, `isInFieldHuntZone` -> `"FieldHunting"`, else `"DeckPerimeter"`.
- **`isSafeFromFieldMobs(x, z, layout)`**:
  - Returns `isInsideBossArena(x, z, layout) or isInWarpSafeZone(x, z, layout) or isInBossEntranceZone(x, z, layout)`.

### 4.2 `src/ReplicatedStorage/Shared/Rules/BossDropPreviewRules.luau`
```luau
--!strict
local BossDropPreviewRules = {}

export type DropLabel = {
	nameKey: string,
	gradeId: number,
}

export type AccessoryRowInput = {
	id: number,
	slot: string,
	nameKey: string,
	sourceBossId: number,
	dropWeight: number,
}

export type CagePreview = {
	eggId: number,
	nameKey: string,
	gradeId: number,
	chancePct: number,
}

export type MaterialPreview = {
	itemId: number,
	nameKey: string,
	gradeId: number,
	minCount: number,
	maxCount: number,
	chancePct: number,
}

export type PartBreakPreview = {
	partId: string,
	itemId: number,
	nameKey: string,
	count: number,
}

export type AccessoryPreview = {
	accessoryId: number,
	nameKey: string,
	slot: string,
	dropSharePct: number,
}

export type BossEntrancePreview = {
	floor: number,
	floorNameKey: string,
	unlockHunterLv: number,
	bossMonsterId: number,
	bossNameKey: string,
	baseHp: number,
	goldDrop: number,
	hunterExp: number,
	bossRespawnSec: number,
	captureCage: CagePreview?,
	materials: { MaterialPreview },
	partBreakRewards: { PartBreakPreview },
	accessories: { AccessoryPreview },
}

export type BuildPreviewInput = {
	floorCfg: DungeonTableLoader.FloorConfig,
	bossMonster: DungeonTableLoader.MonsterConfig,
	bossParts: { BossCombatFSM.BossPartConfig },
	accessories: { AccessoryRowInput },
	eggLabels: { [number]: DropLabel },
	itemLabels: { [number]: DropLabel },
}

function BossDropPreviewRules.build(input: BuildPreviewInput): BossEntrancePreview

return BossDropPreviewRules
```
- **Rules**:
  - `chancePct`: clamp finite `chance` (`0..1`) to `[0, 100]` rounded to 1 decimal (`math.floor(chance * 1000 + 0.5) / 10`).
  - `captureCage`: present only when `bossMonster.eggDropId ~= nil` and `bossMonster.eggDropChance > 0`; falls back to `nameKey = "Carry.Cage.Name"`, `gradeId = 1` if label missing.
  - `materials`: include entries with `chance > 0` and `maxCount > 0`; sort deterministically by `itemId` ascending.
  - `partBreakRewards`: include boss parts with `breakRewardItemId > 0` and `breakRewardCount > 0` (preserve input order `Horn`, `Tail`, `Wing`).
  - `accessories`: filter rows where `sourceBossId == bossMonster.id` and finite `dropWeight > 0`; compute `dropSharePct = math.floor((weight / totalWeight) * 1000 + 0.5) / 10`; sort by `accessoryId` ascending.

### 4.3 Localization Keys (`src/localization/WildHunter.csv`)
Append these 13 rows and run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly`:

| Key | Source (EN) | ko (KO) |
|---|---|---|
| `Dungeon.Zone.WarpArrival` | `Warp Arrival (Safe Zone)` | `워프 도착 지점 (안전 구역)` |
| `Dungeon.Zone.FieldHunting` | `Field Hunting Zone` | `필드 사냥터` |
| `Dungeon.Zone.BossEntrance` | `Boss Entrance (Safe Zone)` | `보스 입구 (안전 구역)` |
| `Dungeon.Zone.BossArena` | `Boss Arena` | `보스 아레나` |
| `Prompt.ReturnLobby` | `Return to 1F Lobby` | `1층 로비로 귀환` |
| `Prompt.InspectBossGate` | `Boss Info & Drops` | `보스 정보 및 드랍 보기` |
| `Boss.Gate.StatusReady` | `Boss Ready` | `보스 출현 중` |
| `Boss.Gate.StatusBattle` | `Battle In Progress` | `전투 진행 중` |
| `Boss.Preview.Title` | `Boss Hunt Guide` | `보스 사냥 정보` |
| `Boss.Preview.Rewards` | `Rewards & Drops` | `보상 및 드랍` |
| `Boss.Preview.PartBreaks` | `Part Break Bonus` | `부위 파괴 보너스` |
| `Boss.Preview.Accessories` | `Boss Accessories (5 Slots)` | `보스 장신구 (5슬롯)` |
| `Boss.Preview.CageDrop` | `Capture Cage Drop` | `포획 케이지 드랍` |

## 5. Edge Cases to Verify
1. **Strict Zone Separation**: For B1F (`500` studs), `dungeonEntrance` classifies as `"WarpArrival"`, `fieldHuntZone` center `(0, 54)` classifies as `"FieldHunting"`, `bossEntrance` classifies as `"BossEntrance"`, `bossSpawn` classifies as `"BossArena"`, and `bossInfoSignPos` classifies as `"BossEntrance"` (safe from field mobs while inspecting!).
2. **Safe-Zone Immunity from Field Mobs**:
   - All 16 B1F mobs from `FieldMobDomain.createFloorSwarm` spawn strictly inside `fieldHuntZone` (`isInFieldHuntZone == true` and `isSafeFromFieldMobs == false`).
   - Stepping `FieldMobDomain.stepSwarm` with a player standing at `dungeonEntrance (0, 140)` or `bossEntrance (0, -32)` produces ZERO aggro/chase/attacks even if a mob is within 55 studs.
3. **Boss-Death Respawn Safety**: Dying inside the Boss Arena (`DungeonRuntimeDomain.onPlayerDeath`) returns `"BossEntrance"`, whose coordinates `(0, -32)` satisfy `isSafeFromFieldMobs == true` and `isInsideBossArena == false`.
4. **Drop Preview Integrity on B1F `AshWyvern`**:
   - `BossDropPreviewRules.build` returns `baseHp == 4500`, `goldDrop == 450`, `hunterExp == 350`, `captureCage.eggId == 503`, `captureCage.chancePct == 35`, all 3 part breaks (`Horn`, `Tail`, `Wing`), 3 material drops (`101`, `102`, `105`), and 6 accessories whose `dropSharePct` sums to `100` (±0.5 rounding).
   - Missing labels, `0`/negative/`NaN` drop weights, or empty accessory/part lists never crash or produce `NaN`.
5. **Zero Regression**: All 316 existing tests + new `Zone1LayoutAndPreview.spec.luau` pass, and `scripts/verify.ps1` exits `0`.

## 6. Acceptance Criteria (Automated Tests Only)
- [ ] `DungeonLayoutRules.luau` extended with 4-zone fields/queries and `BossDropPreviewRules.luau` created (`--!strict`, zero Roblox globals).
- [ ] `FieldMobDomain.luau` spawns mobs inside `fieldHuntZone` and ignores players in safe zones with zero regressions on `FieldMobDomain.spec.luau` and `FieldFarming.spec.luau`.
- [ ] `WildHunter.csv` updated with 13 EN+KO keys and synced via `scripts/sync-content.ps1 -LocalizationOnly`.
- [ ] `DungeonRuntimeAdapter.luau` builds Warp Arrival (`Prop_DungeonWarpGate` + Return prompt), Field Hunting ground, Boss Entrance (`Prop_BossEntranceGate` + `BossInfoSign` + Inspect prompt + live gate status), and Boss Arena plate; `DungeonHudController.client.luau` renders `BossPreviewModal`.
- [ ] `tests/unit/Zone1LayoutAndPreview.spec.luau` passes and `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0`.
