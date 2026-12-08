# TASK-009: M5-C2 B1F Vertical Dungeon & AshWyvern Arena Adapter + Style 1 Floor Selector & Boss 4-Axis HUD

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Status**: DONE
- **Pillar**: BossAction / HackAndSlash (Milestone M5-C2 — Playable Vertical Dungeon, Boss Arena & Style 1 Boss UI)

## 1. Goal (1-2 sentences)
Wire `DungeonRuntimeDomain` (`TASK-008`) to a playable B1F vertical dungeon & `AshWyvern` Boss Arena whitebox server adapter (arena collision barrier, telegraph ground markers, boss hit/i-frame combat, and zone-aware respawn routing), and build the **Style 1 (`docs/UI_GUIDELINES.md` Section 6)** Dungeon Floor Selector modal (`ModalShell` + `PopButton`) and Boss 4-Axis HUD (`ProgressBar`: HP / Stun / Knockdown / PartBreak).

## 2. Scope & Files
### Create
- `src/ReplicatedStorage/Shared/Rules/DungeonLayoutRules.luau` (100% pure Luau `--!strict` spatial layout math for `500×500×500` vertical floors, Boss Arena bounds, entrance/respawn coordinates, and `AshWyvern` telegraph AoE shapes/hit-checks)
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau` (thin Server adapter wrapping `DungeonRuntimeDomain`: whitebox B1F + Boss Arena + Collision Barrier + `Boss_AshWyvern` with `HitZone`/`BreakPartId` parts per `docs/ASSET_SPEC.md`, `Lobby_DungeonPortal` `ProximityPrompt`, `Remotes.DungeonAction`/`DungeonStateSync`, `RequestGate`, Heartbeat boss AI/telegraphs/respawn, and `Humanoid.Died` respawn routing)
- `src/StarterPlayer/StarterPlayerScripts/Client/DungeonHudController.client.luau` (thin Client UI adapter on `ResponsiveCanvas` using Style 1 `ModalShell`, `PopButton`, `ProgressBar`, `UITheme`: Floor Selector popup B1F–B15F, Top-Left `Dungeons` / `Return to Lobby` button, and Top-Center Boss 4-Axis HUD)
- `tests/unit/DungeonLayoutRules.spec.luau`

### Modify
- `src/ReplicatedStorage/Shared/Config/RemoteNames.luau` — add `DungeonAction = "DungeonAction"` and `DungeonStateSync = "DungeonStateSync"`.
- `src/ReplicatedStorage/Shared/Rules/ResponsiveUiRules.luau` & `tests/unit/ResponsiveUiRules.spec.luau` — add `DUNGEON_HUD` constants (`topLeftAction`, `bossHud`, `floorModal`) + `computeDungeonHudLayout(metrics)` and assert zero overlap with `LOBBY_HUD` and `COMBAT_HUD` across all 10 device profiles.
- `src/ServerScriptService/Server/Adapters/IdleLoopAdapter.luau` — export `getHunterLevel(userId: number): number` and `grantHunterExp(userId: number, amount: number): (boolean, number, number)` (using pure `HunterLevelRules.addExp` + `HunterLevelDataSheet`).
- `src/ServerScriptService/Server/Adapters/CombatRuntimeAdapter.luau` — add `HitBoss` action validation (using `CombatSessionDomain` + `move.partBreakMult` -> forwards to `DungeonRuntimeAdapter.applyPlayerBossHit`) and `Dodge` i-frame window tracking (`isPlayerInvulnerable(userId: number, now: number): boolean`).
- `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau` — include live `Boss_AshWyvern` (and its `BreakPartId` parts) in `aimContext()` / `onHitWindow()` (firing `CombatAction("HitBoss", { moveSlot, partId })` when in boss reach) and notify `CombatAction("Dodge", {})` on `DodgeStarted`.
- `src/ServerScriptService/Server/ServerBootstrap.server.luau` — boot `DungeonRuntimeAdapter.init(boot)`.
- `src/localization/WildHunter.csv` (then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly` to regenerate `WildHunter.rojo.csv` and `src/ReplicatedStorage/Core/LocalizationKeys.luau`).

### Out of Scope (Do NOT touch)
- Field Mob swarm AI / `UnitMotionCodec` replication (next ticket `M5-D`).
- Boss Accessory roll / Crafting / 8-Part Armor modals or `DataConfig.PlayerProfile` schema changes.
- `.xlsx` data sheets or M1–M4 pure rule modules (`BossCombatFSM`, `DungeonSessionRules`, `TargetSelectionRules`, `DungeonRuntimeDomain`, `CombatSessionDomain`).
- Existing Style 1 component internals (`ModalShell`, `PopButton`, `ProgressBar`, `GradeCard`, `UITheme`, `UIThemeTokens`) or `IdleHudController.client.luau` layout bounds.

## 3. Mandatory Harness Rules
- **Pure Logic Boundary**: `DungeonLayoutRules.luau` and `ResponsiveUiRules.luau` MUST be 100% pure Luau with `--!strict` (ZERO `game`, `workspace`, `Players`, `RunService`, `Instance`, `task`).
- **Cross-Platform Responsive UI (`docs/UI_GUIDELINES.md` + skill `responsive-roblox-ui`)**:
  - Mount `DungeonHudController` inside `ReplicatedStorage.Core.ResponsiveCanvas.create(playerGui, "WildHunterDungeonHud", { displayOrder = 22, resetOnSpawn = false, replaceExisting = true })`.
  - Use ONLY Style 1 tokens/components (`UITheme`, `UIThemeTokens`, `ModalShell`, `PopButton`, `ProgressBar`) — zero ad-hoc `Color3.fromRGB` in `DungeonHudController`.
  - All localized labels MUST call `ResponsiveCanvas.fitText(...)` and set `AutoLocalize = false`.
  - All 3D `BillboardGui`s on whitebox `Boss_AshWyvern` / arena markers MUST use stud-based `UDim2.fromScale(studsW, studsH)` — NEVER pixel offsets.
  - Never place buttons in the Bottom-Right Mobile Touch Zone (`Y >= 0.66`, `X >= 0.72`).
- **Asset Integration Spec (`docs/ASSET_SPEC.md`)**:
  - Check `ServerStorage.Prefabs:FindFirstChild(bossMonster.prefabName)` (`Boss_AshWyvern`) first; if absent, generate a clean Stage-1 hunched bipedal whitebox model with `PrimaryPart = HumanoidRootPart`, `Attachment`s (`VFX_Origin`, `UI_Overhead`), and attached hitbox parts (`CanCollide = false`, `CanQuery = true`) carrying exact `HitZone`, `HitZoneMult`, `BreakPartId`, `BreakThresholdRatio` attributes (`Horn`, `Tail`, `Wing`).
- **Zero Hardcoded UI Strings**:
  - Append the exact EN + KO rows from Section 4.6 to `src/localization/WildHunter.csv` and sync via `scripts/sync-content.ps1 -LocalizationOnly`.

## 4. Specification & Data Contracts

### 4.1 `src/ReplicatedStorage/Shared/Rules/DungeonLayoutRules.luau` (100% Pure Luau)
```luau
export type Vec3 = {
	x: number,
	y: number,
	z: number,
}

export type FloorLayout = {
	floor: number,
	originY: number,
	sizeStuds: number,
	deckCenter: Vec3,
	dungeonEntrance: Vec3,   -- field spawn & field-death respawn
	bossArenaCenter: Vec3,
	bossArenaRadius: number, -- default 64 studs
	bossEntrance: Vec3,      -- just outside arena perimeter (boss-death respawn)
	bossSpawn: Vec3,         -- boss anchor inside arena
}

export type TelegraphShape = "Cone" | "Circle" | "Rect"

export type TelegraphSpec = {
	patternCode: string,
	shape: TelegraphShape,
	radius: number,          -- Circle/Cone outer radius
	length: number,          -- Rect/Cone forward length
	width: number,           -- Rect width
	halfAngleDeg: number,    -- Cone half-angle (ignored for Circle/Rect)
}
```
Required pure functions:
1. `DungeonLayoutRules.computeFloorLayout(floor: number, originY: number, sizeStuds: number?): FloorLayout`
   - Uses `size = finitePositive(sizeStuds, 500)`, `deckCenter = { x = 0, y = originY, z = 0 }`.
   - `dungeonEntrance = { x = 0, y = originY + 4, z = 140 }` (south field entry, comfortably inside `[-250, 250]`).
   - `bossArenaRadius = 64`, `bossArenaCenter = { x = 0, y = originY, z = -110 }` (north arena zone).
   - `bossEntrance = { x = 0, y = originY + 4, z = -110 + 64 + 14 }` (`z = -32`, clear outside the collision barrier!).
   - `bossSpawn = { x = 0, y = originY + 4, z = -124 }` (inside north side of Boss Arena).
2. `DungeonLayoutRules.isInsideBossArena(x: number, z: number, layout: FloorLayout): boolean`
   - Returns `false` for `NaN`/`Inf`; otherwise `(x - cx)^2 + (z - cz)^2 <= (radius - 1)^2` (1-stud inner threshold avoids barrier edge flicker).
3. `DungeonLayoutRules.getTelegraphSpec(patternCode: string): TelegraphSpec`
   - Maps `AshWyvern` patterns cleanly (with safe `"Circle"` fallback for unknown codes):
     - `"ClawSwipe"`: `{ shape = "Cone", radius = 16, length = 16, width = 14, halfAngleDeg = 55 }`
     - `"TailSweep"`: `{ shape = "Circle", radius = 22, length = 22, width = 22, halfAngleDeg = 180 }`
     - `"LungingBite"`: `{ shape = "Rect", radius = 36, length = 36, width = 12, halfAngleDeg = 20 }`
     - `"AshRoarSlam"`: `{ shape = "Circle", radius = 26, length = 26, width = 26, halfAngleDeg = 180 }`
4. `DungeonLayoutRules.isPointInTelegraph(originX: number, originZ: number, dirX: number, dirZ: number, targetX: number, targetZ: number, spec: TelegraphSpec): boolean`
   - Pure 2D XZ containment test for `"Circle"`, `"Cone"`, and `"Rect"` (returns `false` on any `NaN`/`Inf`).

### 4.2 `ResponsiveUiRules.luau` Addition (`DUNGEON_HUD`)
Add constants + pure layout function verified in `tests/unit/ResponsiveUiRules.spec.luau`:
```luau
export type DungeonHudLayout = {
	topLeftAction: Rect, -- Top-Left: Anchor(0,0), Pos(0, 24, 0, 14), Size(220, 56)
	bossHud: Rect,       -- Top-Center below TopStatusStrip: Anchor(0.5,0), Pos(0.5, 0, 0, 98), Size(760, 134)
	floorModal: Rect,    -- Center Modal: Anchor(0.5,0.5), Pos(0.5, 0, 0.5, 0), Size(1120, 760)
}
```
- `ResponsiveUiRules.computeDungeonHudLayout(metrics: CanvasMetrics): DungeonHudLayout`
- Invariant proven across all 10 devices in `tests/unit/ResponsiveUiRules.spec.luau`:
  - `topLeftAction`, `bossHud`, and `floorModal` stay strictly inside `(virtualWidth, virtualHeight)`.
  - `floorModal.w <= 1280` and `floorModal.h <= 860`.
  - `topLeftAction` and `bossHud` have **ZERO overlap** with `topStatus`, `bottomLeftGold`, `rightActionRail`, `mobileJumpZone`, `bottomHotbar`, and `touchPad` on every device profile!

### 4.3 `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`
- Ensures `Remotes.DungeonAction` and `Remotes.DungeonStateSync`.
- Rate-limits `DungeonAction` via `RequestGate` (`Capacity = 10`, `RefillPerSecond = 5`, actions: `EnterFloor = 0.5`, `LeaveFloor = 0.5`, `RequestSync = 0.4`).
- Loads `DungeonTableLoader.build(...)` from `TableData` and creates initial world via `DungeonRuntimeDomain.createWorld(data)`.
- **Whitebox World Construction (`Workspace.WildHunterDungeons`)**:
  - Prebuilds `Floor_01` (B1F, `OriginY = -500`) on `init(boot)` and lazily builds any unlocked floor `Floor_XX` if entered:
    - Anchored `500 × 2 × 500` floor deck + perimeter boundary walls so players cannot fall off into the void.
    - Visual `DungeonEntrancePad` at `layout.dungeonEntrance` and `BossEntranceGate` at `layout.bossEntrance`.
    - **Boss Arena Ring + Collision Barrier**: 24 anchored perimeter segments around `layout.bossArenaCenter` (radius `64`, height `18`):
      - Unlocked (`barrierActive == false`): `CanCollide = false`, `Transparency = 0.9`, subtle cyan tint.
      - Locked (`barrierActive == true`): `CanCollide = true`, `Transparency = 0.45`, `Enum.Material.Neon`, Crimson (`#EF4444`).
    - **`Boss_AshWyvern` Whitebox Model** (cloned from `ServerStorage.Prefabs.Boss_AshWyvern` if present, otherwise generated):
      - Hunched bipedal silhouette (`HumanoidRootPart` anchored, `Torso`, `Head`, `Part_Horn`, `Part_Tail`, `Part_Wing`, `VFX_Origin`, `UI_Overhead`) with exact `HitZone`, `HitZoneMult`, `BreakPartId`, `BreakThresholdRatio` attributes from `BossPartDataSheet`.
      - Stud-scaled `BillboardGui` (`UDim2.fromScale(10, 2.2)`, `MaxDistance = 120`) displaying localized `Monster_AshWyvern_Name`.
      - When a part breaks (`Horn`/`Tail`/`Wing`), visually mute/shrink that part (`Transparency = 0.72`); restore on reset or respawn.
- **1F Portal Integration**:
  - Attaches a `ProximityPrompt` (`ActionText = LocalizationKeys.Prompt_EnterDungeon`, `ObjectText = LocalizationKeys.Lobby_DungeonPortal_Name`, `MaxActivationDistance = 18`) onto `Lobby_DungeonPortal.PortalPit` that fires `DungeonStateSync` with `openSelector = true` to the triggering player!
- **Heartbeat Loop (`0.1s` step accumulator)**:
  - Tracks players in `world.playerFloor`:
    - Detects entry into `DungeonLayoutRules.isInsideBossArena(x, z, layout)` and calls `DungeonRuntimeDomain.enterBossZone(...)`. If rejected with `"BarrierLocked"`, smoothly repositions outsider back to `layout.bossEntrance`.
    - Collects alive participant distances (`PlayerCandidateInput`) and steps `DungeonRuntimeDomain.stepFloor(...)`.
    - Smoothly faces `Boss_AshWyvern` toward `floorState.bossTargetUserId` while active.
    - **`PatternStarted`**: Spawns glowing Neon `TelegraphPad` (`CanCollide = false`) on the floor matching `DungeonLayoutRules.getTelegraphSpec(event.patternCode)` oriented from boss toward `targetUserId`.
    - **`BossHitStart`**: Flashes `TelegraphPad` bright red, checks every alive participant with `DungeonLayoutRules.isPointInTelegraph(...)`, skips players where `CombatRuntimeAdapter.isPlayerInvulnerable(userId, now) == true`, and calls `humanoid:TakeDamage(event.damage)`.
    - **`BossHitEnd`**: Destroys active `TelegraphPad`.
    - **`BossRespawned`**: Restores `Boss_AshWyvern` visibility and unbroken part visuals; if any alive player is already inside `bossZonePlayers`, calls `DungeonRuntimeDomain.enterBossZone` for that player so encounter/barrier re-arms cleanly.
- **Death & Respawn Routing**:
  - Connects `Humanoid.Died` per player: if in a dungeon, calls `DungeonRuntimeDomain.onPlayerDeath(...)`, records pending respawn (`floor`, `destination: "BossEntrance" | "DungeonEntrance"`), and syncs updated barrier/boss state.
  - On `CharacterAdded`, if a pending dungeon respawn exists (and player is still in that floor), teleports `HumanoidRootPart` to `layout.bossEntrance` or `layout.dungeonEntrance`!
  - On `LeaveFloor` or `PlayerRemoving`: calls `DungeonRuntimeDomain.leaveFloor(...)`, clears pending respawn, and (for `LeaveFloor`) teleports player safely to 1F Lobby plaza (`Vector3.new(0, 4, 28)`).
- **Exports for `CombatRuntimeAdapter`**:
  - `DungeonRuntimeAdapter.getBossHitTarget(userId: number, partId: string?): { floor: number, pos: Vector3, hitPos: Vector3, bossRadius: number }?`
  - `DungeonRuntimeAdapter.applyPlayerBossHit(player: Player, cmd: { damage: number, stunDamage: number, knockdownDamage: number, partBreakDamage: number, partId: string?, isCritical: boolean, moveSlot: string }): boolean`
    - Calls `DungeonRuntimeDomain.applyBossHit(...)`.
    - On `accepted`: broadcasts floating damage number (`CombatHitBroadcast`), updates broken part visuals, awards `hunterExpReward` via `IdleLoopAdapter.grantHunterExp` to every `participantUserIds` on `bossKilled`, and immediately pushes `DungeonStateSync` to players on that floor!

### 4.4 `DungeonStateSync` Payload Contract (Server -> Client)
```luau
export type FloorSummaryPayload = {
	floor: number,
	nameKey: string,
	unlockHunterLv: number,
	playerCount: number,
	maxPlayers: number,
	bossNameKey: string,
	bossAlive: boolean,
}

export type BossPartHudPayload = {
	partId: string,        -- "Horn" | "Tail" | "Wing"
	accumulated: number,
	threshold: number,
	broken: boolean,
}

export type BossHudPayload = {
	monsterId: number,
	nameKey: string,
	phase: string,         -- BossCombatFSM.BossPhase
	hp: number,
	maxHp: number,
	stunAccum: number,
	stunThreshold: number,
	knockdownAccum: number,
	knockdownThreshold: number,
	barrierActive: boolean,
	respawnRemainingSec: number,
	parts: { BossPartHudPayload }, -- deterministic order: Horn, Tail, Wing
}

export type DungeonSyncPayload = {
	hunterLevel: number,
	activeFloor: number?,          -- nil when in 1F Lobby
	inBossZone: boolean,
	openSelector: boolean?,        -- true when triggered by 1F Portal prompt
	floors: { FloorSummaryPayload },
	boss: BossHudPayload?,         -- populated when activeFloor ~= nil and (inBossZone or bossEncounterActive)
}
```

### 4.5 `src/StarterPlayer/StarterPlayerScripts/Client/DungeonHudController.client.luau`
Built strictly with **Style 1 (`docs/UI_GUIDELINES.md` Section 6)** components inside `ResponsiveCanvas`:
1. **Top-Left Action Button (`PopButton`)** — positioned at `ResponsiveUiRules.DUNGEON_HUD.topLeftAction`:
   - In 1F Lobby (`activeFloor == nil`): `"Action"` (Cyan) variant, text `Dungeon_OpenMenu_Btn` -> opens Floor Selector modal & requests fresh sync.
   - Inside Dungeon (`activeFloor ~= nil`): `"Danger"` (Crimson) variant, text `Dungeon_LeaveFloor_Btn` -> fires `DungeonAction("LeaveFloor", {})`.
2. **Dungeon Floor Selector Popup (`ModalShell`)** — `width = 1120`, `height = 760`, title `Dungeon_SelectModal_Title`, badge `Dungeon_SelectModal_Badge`:
   - Inside `modal.content`, a clean `ScrollingFrame` + `UIListLayout` listing all 15 floors (`B1F..B15F`) as Deep Slate `SurfaceCard` rows (`UITheme.applyCorner` + `UITheme.applyStroke`):
     - Left: Floor name (`Dungeon.FloorN.Name`), Boss name (`Monster.AshWyvern.Name`), Player occupancy pill (`{count}/{max} Hunters`).
     - Right: Status / CTA `PopButton`:
       - Unlocked & not full: `"Primary"` (Emerald) enabled button (`Dungeon_EnterFloor_Btn`) -> fires `DungeonAction("EnterFloor", { floor = floorCfg.floor })` and closes modal.
       - Locked (`hunterLevel < unlockHunterLv`): `"Neutral"` disabled button showing `Dungeon_LockedLv_Label`.
       - Full (`playerCount >= maxPlayers`): `"Neutral"` disabled button showing `Dungeon_FloorFull_Label`.
3. **Boss 4-Axis HUD (`BossHud`)** — positioned at `ResponsiveUiRules.DUNGEON_HUD.bossHud` (`760 × 134` design px), Deep Slate `UITheme.applyPanelStyle`:
   - Visible whenever `sync.boss ~= nil` and `sync.activeFloor ~= nil`.
   - **Header Row**: Boss localized name (`Monster_AshWyvern_Name`, `GothamBlack`) + dynamic Phase/Barrier badge (`WARNING` / `STUNNED` / `KNOCKED DOWN` / `Respawns in {sec}s`) + exact numeric HP (`hp / maxHp`).
   - **Axis 1 (HP)**: Full-width `ProgressBar.create({ variant = "BossHp" })` smoothly tweening `hp / maxHp`.
   - **Axes 2 & 3 (Stun & Knockdown)**: Side-by-side compact sub-bars:
     - `Stun`: `ProgressBar.create({ variant = "Stun" })` (`stunAccum / stunThreshold`) + label `Boss_Hud_Stun`.
     - `Knockdown`: `ProgressBar.create({ variant = "CombatGauge" })` (or `"Stun"`) (`knockdownAccum / knockdownThreshold`) + label `Boss_Hud_Knockdown`.
   - **Axis 4 (PartBreak)**: Compact 3-column strip (`Horn`, `Tail`, `Wing`) each with a `ProgressBar.create({ variant = "PartBreak" })` (`accumulated / threshold`) and localized part label that switches to `Boss_Part_Broken` (gold/muted accent) once `broken == true`!
- Listens to `Localization.onChanged` to re-render all text live, and cleans up every `ModalShell`, `PopButton`, `ProgressBar`, connection, and `ResponsiveCanvas` on `script.Destroying`.

### 4.6 Localization Keys to Add (`src/localization/WildHunter.csv`)
Append these exact EN + KO rows and run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly`:
```csv
Prompt.EnterDungeon,Enter Dungeon,,,던전 입장
Dungeon.SelectModal.Title,Underground Dungeons,,,지하 던전
Dungeon.SelectModal.Badge,B1F - B15F,,,B1F - B15F
Dungeon.EnterFloor.Btn,Enter,,,입장
Dungeon.LeaveFloor.Btn,Return to Lobby,,,로비로 귀환
Dungeon.OpenMenu.Btn,Dungeons,,,던전
Dungeon.LockedLv.Label,Requires Lv.{level},,,헌터 Lv.{level} 필요
Dungeon.FloorFull.Label,Full ({count}/{max}),,,만원 ({count}/{max})
Dungeon.PlayersCount.Label,{count}/{max} Hunters,,,{count}/{max} 헌터
Boss.Hud.Stun,Stun,,,기절
Boss.Hud.Knockdown,Down,,,다운
Boss.Hud.PartBreak,Parts,,,부위 파괴
Boss.Part.Horn,Horn,,,뿔
Boss.Part.Tail,Tail,,,꼬리
Boss.Part.Wing,Wing,,,날개
Boss.Part.Broken,BROKEN,,,파괴됨
Boss.Phase.Telegraph,WARNING,,,경고
Boss.Phase.Stunned,STUNNED,,,기절
Boss.Phase.KnockedDown,KNOCKED DOWN,,,다운
Boss.Phase.Respawning,Respawns in {sec}s,,,{sec}초 후 리스폰
Boss.ArenaLocked.Label,Arena Locked,,,아레나 봉쇄 중
```

## 5. Edge Cases to Cover in Tests
1. `tests/unit/DungeonLayoutRules.spec.luau`:
   - `computeFloorLayout(1, -500, 500)` places `dungeonEntrance`, `bossEntrance`, `bossSpawn`, and `bossArenaCenter` inside the `[-250, 250]` floor footprint at `y = -500` (`+4` spawn height).
   - `bossEntrance` is strictly OUTSIDE `isInsideBossArena(...)`, while `bossSpawn` and `bossArenaCenter` are strictly INSIDE.
   - `isInsideBossArena` and `isPointInTelegraph` return `false` safely for `NaN`/`Inf` inputs.
   - All 4 `AshWyvern` patterns (`ClawSwipe` Cone, `TailSweep` Circle, `LungingBite` Rect, `AshRoarSlam` Circle) hit targets inside their AoE and miss targets outside / behind cones, plus unknown pattern code falls back cleanly.
2. `tests/unit/ResponsiveUiRules.spec.luau`:
   - Verifies `computeDungeonHudLayout(metrics)` rects (`topLeftAction`, `bossHud`, `floorModal`) stay strictly inside canvas across all 10 devices (Phone, Tablet, Windowed, 1080p/1440p/4K).
   - Verifies `floorModal` stays within `<= 1280 × 860`.
   - Verifies `topLeftAction` and `bossHud` have **ZERO overlap** with `topStatus`, `bottomLeftGold`, `rightActionRail`, `mobileJumpZone`, `bottomHotbar`, and `touchPad` across all 10 devices!

## 6. Acceptance Criteria (Automated Tests Only)
- [x] `DungeonLayoutRules.luau` and updated `ResponsiveUiRules.luau` are 100% pure Luau with `--!strict` (zero Roblox globals).
- [x] `tests/unit/DungeonLayoutRules.spec.luau` and updated `tests/unit/ResponsiveUiRules.spec.luau` cover every happy path and edge case above.
- [x] `DungeonRuntimeAdapter.luau` wraps `DungeonRuntimeDomain` cleanly with `RequestGate`, whitebox B1F + `Boss_AshWyvern` (`HitZone`/`BreakPartId` attributes), arena barrier toggle, telegraph pads, i-frame-aware boss hits, and `BossEntrance`/`DungeonEntrance` respawn routing.
- [x] `DungeonHudController.client.luau` uses `ResponsiveCanvas`, `ModalShell`, `PopButton`, `ProgressBar`, `UITheme`, and `LocalizationKeys` (zero hardcoded UI text, zero ad-hoc `Color3.fromRGB`, zero pixel-offset `BillboardGui`).
- [x] `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly` keeps `WildHunter.csv`, `WildHunter.rojo.csv`, and `LocalizationKeys.luau` in sync.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + `content-check` + `lune`).
