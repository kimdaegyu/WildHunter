# TASK-076: 3-Lane `DungeonDataSheet.xlsx` Pack Placement, Elite Mobs, On-Demand Lazy Spawn & No Respawn

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: HackAndSlash / Infra

## 1. Goal (1-2 sentences)
Extend `DungeonDataSheet.xlsx` with 3-lane pack columns (`CenterPacks`, `LeftPacks`, `RightPacks`, `SideFeatures`), add `IsElite` monsters (`Id = 11..13`) to `MonsterDataSheet.xlsx` plus new tuning constants to `ConstDataSheet.xlsx`, and upgrade `FieldMobDomain` to spawn packs lazily on-demand as hunters approach (`Pending -> Active -> Sleeping -> Cleared/Pruned`) with zero mob respawn and guaranteed Diablo equipment drops from Elites.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Table/DungeonDataSheet.xlsx` *(add `CenterPacks`, `LeftPacks`, `RightPacks`, `SideFeatures` columns across B1F–B15F; set `MobRespawnSec = 0`, `BossRespawnSec = 0`; keep `MobPool` for legacy fallback)*
- `src/ReplicatedStorage/Shared/Table/MonsterDataSheet.xlsx` *(add `IsElite` boolean column; add Elite rows `11=EliteMossSlime`, `12=EliteFangBoar`, `13=EliteCaveStalker` reusing `Stage1/Normal1..3` prefabs; set `AshWyvern (101)` `AggroRadius = 48`)*
- `src/ReplicatedStorage/Shared/Table/ConstDataSheet.xlsx` *(add `MobPackTriggerRadiusStuds=95`, `MobPackSleepRadiusStuds=165`, `BossClearReturnDelaySec=10`, `EliteEquipDropCount=1`, `BuffShrineDurationSec=60`, `BuffShrineAtkBonus=0.25`, `BuffShrineMoveSpeedBonus=0.20`)*
- `src/localization/WildHunter.csv` *(add EN+KO names for Elite monsters `Monster.EliteMossSlime.Name`, `Monster.EliteFangBoar.Name`, `Monster.EliteCaveStalker.Name`, plus `Monster.ElitePrefix` `★ ` / `★ `)*
- Run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1` to regenerate `.txt`, `WildHunter.rojo.csv`, and `LocalizationKeys.luau`.
- `src/ReplicatedStorage/Shared/Config/DungeonTableLoader.luau` *(parse `CenterPacks`/`LeftPacks`/`RightPacks` into structured `LanePackSpec`, parse `SideFeatures`, `MonsterConfig.isElite`, and the new `ConstDataSheet` fields)*
- `src/ServerScriptService/Server/Domain/FieldMobDomain.luau` *(implement 3-lane pack anchors via `DungeonLayoutRules.sampleLanePoint`, `Pending -> Active -> Sleeping -> Cleared` lazy pack materialization, monotonic `nextMobId`, party `hpMultiplier` inheritance on lazy spawn, `mobRespawnSec <= 0` permanent death + `deadGraceSec` prune, and `FieldMobState.isElite` / `MobHitEntry.isElite`)*
- `src/ReplicatedStorage/Shared/Rules/EquipmentDropRules.luau` *(add optional `guaranteed: boolean?` field to `DropRollInput` so Elite drops bypass the `0.75` `CHANCE_CAP` field drop gate while retaining `FieldMob` category/grade weights and MagicFind)*
- `src/ServerScriptService/Server/Adapters/EquipmentRuntimeAdapter.luau` *(add `grantEliteDrops(userId: number, floorNumber: number, dropCount: number): ({ GrantedGearDrop }, boolean)` calling `rollGear` with `guaranteed = true` and `applyRolledDrops`, preserving the 200-slot bag cap and lobby broadcast)*
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau` *(pass `isElite` kills into `EquipmentRuntimeAdapter.grantEliteDrops(userId, floorNumber, eliteKills * data.eliteEquipDropCount)` and merge into `droppedGear` / `inventoryFull`; keep `TempSwarmTestCount > 0` stress-test mode spawning eagerly as before; stay under Luau's 200 local-register limit)*
- `src/StarterPlayer/StarterPlayerScripts/Client/FieldMobController.client.luau` *(scale `IsElite` mob visuals `1.35×` and scale `footOffset *= 1.35` so feet stay grounded; prefix nameplate with `LocalizationKeys.Monster_ElitePrefix` + gold `GOLD_COLOR` text tint on both initial spawn and locale-change refresh)*
- `tests/unit/DungeonTableLoader.spec.luau`, `tests/unit/FieldMobDomain.spec.luau`, `tests/sim/FieldFarming.spec.luau` *(add unit/sim tests for 3-lane pack parsing, lazy spawn trigger/sleep/prune, zero respawn, HP multiplier inheritance on lazy spawn, and Elite drops)*

### Out of Scope (Do NOT touch)
- `DungeonSessionRules.luau`, `DungeonRuntimeDomain.luau`, or Boss 2-stage aggro/reset/10s clear return *(handled in `TASK-077`)*.
- `Solo -> Party` conversion or `DungeonHudController.client.luau` *(handled in `TASK-078`)*.
- Right-lane Buff Shrine 3D prompt/buff runtime *(handled in `TASK-079`)*.

## 3. Reference (Optional — KDS Reuse)
- Follow `docs/DATA_SCHEMA.md` §1, §9, §12 and skill `content-pipeline` (edit `.xlsx` with `openpyxl` via Python script or direct edit, then run `scripts/sync-content.ps1`).
- `FieldMobController.client.luau` already pools visuals dynamically by `mobId` and releases any `mobId` absent from motion packets for `> 0.6s`, so lazy-spawned & pruned mobs work cleanly with monotonic `mobId`s.

## 4. Specification & Data Contracts

### 4.1 Excel Sheet Values (`DungeonDataSheet.xlsx`, `MonsterDataSheet.xlsx`, `ConstDataSheet.xlsx`)
1. **`MonsterDataSheet.xlsx`** (`IsElite` column; default `FALSE` on existing rows `1, 2, 3, 101`; set `101` `AggroRadius = 48`):
   - `11`: `Monster.EliteMossSlime.Name`, `IsBoss=FALSE`, `IsElite=TRUE`, `BaseHP=450`, `BaseDamage=14`, `HunterExp=65`, `GoldDrop=80`, `EggDropId=501`, `EggDropChance=0.25`, `MatDrops=101:2-4:1.0;102:1-2:0.65`, `PrefabName=Stage1/Normal1`, `MobWeaponId=1`, `MoveSpeed=11.5`, `AttackSpeedMult=1.1`, `AggroRadius=55`, `IdleAnimClip=Mob_R15_Idle`, `MoveAnimClip=Mob_R15_Move`.
   - `12`: `Monster.EliteFangBoar.Name`, `IsBoss=FALSE`, `IsElite=TRUE`, `BaseHP=900`, `BaseDamage=24`, `HunterExp=120`, `GoldDrop=160`, `EggDropId=501`, `EggDropChance=0.28`, `MatDrops=101:3-5:1.0;102:2-3:0.80`, `PrefabName=Stage1/Normal2`, `MobWeaponId=2`, `MoveSpeed=13`, `AttackSpeedMult=1.1`, `AggroRadius=55`, `IdleAnimClip=Mob_R15_Idle`, `MoveAnimClip=Mob_R15_Move`.
   - `13`: `Monster.EliteCaveStalker.Name`, `IsBoss=FALSE`, `IsElite=TRUE`, `BaseHP=1600`, `BaseDamage=36`, `HunterExp=210`, `GoldDrop=280`, `EggDropId=502`, `EggDropChance=0.25`, `MatDrops=101:4-6:1.0;102:2-4:0.90`, `PrefabName=Stage1/Normal3`, `MobWeaponId=3`, `MoveSpeed=11`, `AttackSpeedMult=1.15`, `AggroRadius=60`, `IdleAnimClip=Mob_R15_Idle`, `MoveAnimClip=Mob_R15_Move`.
2. **`DungeonDataSheet.xlsx`** (`MobRespawnSec = 0`, `BossRespawnSec = 0` on all 15 floors; `SideFeatures = Left:Elite@0.50;Right:BuffShrine@0.50` on all 15 floors):
   - **Floors 1–2**:
     - `CenterPacks`: `1:6@0.22;1:4,2:2@0.50;2:6@0.78`
     - `LeftPacks`: `1:6;1:4,2:2;11:1,1:4;2:6`
     - `RightPacks`: `1:6;1:4,2:2;2:5;2:6`
   - **Floors 3–5**:
     - `CenterPacks`: `2:6@0.22;2:4,3:2@0.50;2:3,3:3@0.78`
     - `LeftPacks`: `2:6;2:4,3:2;12:1,2:4;3:6`
     - `RightPacks`: `2:6;2:4,3:2;2:3,3:3;3:6`
   - **Floors 6–15**:
     - `CenterPacks`: `2:6@0.22;2:3,3:3@0.50;3:6@0.78`
     - `LeftPacks`: `2:6;2:3,3:4;13:1,3:4;3:7`
     - `RightPacks`: `2:6;2:3,3:4;3:6;3:7`

### 4.2 Loader Contracts (`src/ReplicatedStorage/Shared/Config/DungeonTableLoader.luau`)
```luau
export type PackLane = "Center" | "Left" | "Right"

export type LanePackSpec = {
	lane: PackLane,
	order: number,
	pathT: number?,            -- optional explicit [0..1] override from "@0.25"; nil = auto-evenly spaced
	spawns: { MobSpawnEntry }, -- parsed from comma-separated "MonsterId:Count,MonsterId:Count"
}

export type SideFeatureSpec = {
	lane: PackLane,
	kind: string,  -- "Elite" | "BuffShrine"
	pathT: number, -- clamped [0..1], default 0.50
}
```
- Add to `FloorConfig`: `lanePacks: { LanePackSpec }`, `sideFeatures: { SideFeatureSpec }`.
- Add to `MonsterConfig`: `isElite: boolean`.
- Add to `LoadedDungeonData`: `packTriggerRadiusStuds: number` (default `95`), `packSleepRadiusStuds: number` (default `165`), `bossClearReturnDelaySec: number` (default `10`), `eliteEquipDropCount: number` (default `1`), `buffShrineDurationSec: number` (default `60`), `buffShrineAtkBonus: number` (default `0.25`), `buffShrineMoveSpeedBonus: number` (default `0.20`).
- Parser rules:
  - Semicolon `;` separates packs; optional `@<float>` suffix sets `pathT` (clamped `[0.05, 0.95]`); comma `,` separates `MonsterId:Count` entries inside one pack. Malformed segments are safely skipped.
  - Auto-spacing when `pathT == nil` for `N` packs in a lane: `if N == 1 then 0.5 else 0.14 + ((order - 1) / (N - 1)) * 0.72` (stays cleanly between `0.14` and `0.86`).

### 4.3 On-Demand Lazy Pack Lifecycle (`src/ServerScriptService/Server/Domain/FieldMobDomain.luau`)
```luau
export type PackLifecycle = "Pending" | "Active" | "Sleeping" | "Cleared"

export type MobPackState = {
	packId: number,
	lane: DungeonTableLoader.PackLane,
	anchorX: number,
	anchorZ: number,
	triggerRadius: number,
	sleepRadius: number,
	spawns: { DungeonTableLoader.MobSpawnEntry },
	lifecycle: PackLifecycle,
	mobIds: { number },
}
```
Extend `FloorMobSwarmState`:
```luau
	packs: { MobPackState },
	nextMobId: number,
```
Rules & edge cases:
1. **`createFloorSwarm(floorCfg, data)`**:
   - When `#floorCfg.lanePacks > 0`: builds `packs` with `lifecycle = "Pending"`, `anchorX/anchorZ` computed via `DungeonLayoutRules.sampleLanePoint(layout, spec.lane, resolvedT, lateralOffset)` (for `Left`/`Right`, alternate `lateralOffset = +14 / -14` studs on odd/even packs while keeping center/elite packs aligned; ensure anchors are never inside Boss Arena or within `DungeonLayoutRules.isNearBossDoorway(..., 10)`). Initial `mobs = {}`, `nextMobId = 1`.
   - When `#floorCfg.lanePacks == 0` (legacy synthetic test configs using only `mobPool`): preserve legacy immediate `spawnFromPool` behavior (`packs = {}`) so existing legacy unit tests stay backwards-compatible unless explicitly testing lazy packs!
   - `createCustomSwarm` (used by `TempSwarmTestCount > 0` stress tests) continues spawning eagerly into `mobs` (`packs = {}`).
2. **Lazy Materialization (`stepSwarm`)**:
   - Before stepping mob AI, inspect every `pack` in `nextSwarm.packs`:
     - If `pack.lifecycle == "Pending"`: if ANY alive player in `players` is within `pack.triggerRadius` (2D XZ distance squared `<= r^2`) of `(pack.anchorX, pack.anchorZ)`, materialize all `pack.spawns` into `nextSwarm.mobs` around `(pack.anchorX, pack.anchorZ)` using `placePackMob` + monotonic `nextMobId`, **immediately scaled by `nextSwarm.hpMultiplier`** (`maxHp = math.max(1, math.floor(baseHp * mult + 0.5))`, `hp = maxHp`), and set `pack.lifecycle = "Active"`.
     - If `pack.lifecycle == "Active"`:
       - If all mobs belonging to `pack` are dead/pruned -> `pack.lifecycle = "Cleared"`.
       - Else if ALL alive mobs in `pack` are `state == "Idle"` with `targetUserId == nil` AND ALL alive players are strictly farther than `pack.sleepRadius` (`165` studs) from `(pack.anchorX, pack.anchorZ)` -> `pack.lifecycle = "Sleeping"`.
     - If `pack.lifecycle == "Sleeping"`:
       - If ANY alive player enters `pack.triggerRadius` -> `pack.lifecycle = "Active"`.
   - Skip AI, separation, and player-collision work for mobs belonging to `"Sleeping"` packs!
   - In `toMotionEntries`: omit mobs belonging to `"Sleeping"` packs so Sleeping packs cost zero network bandwidth (client `FieldMobController` auto-pools them out after `0.6s` and re-displays them smoothly on wake!).
3. **No Respawn + Dead Prune**:
   - In `applyPlayerCleave`: if `floorCfg.mobRespawnSec <= 0`, set `mob.respawnAt = nil` (NEVER respawn). Only set `mob.respawnAt = stamp + floorCfg.mobRespawnSec` when `floorCfg.mobRespawnSec > 0`.
   - In `stepSwarm`: for any mob with `not mob.alive and mob.respawnAt == nil and mob.deadAt ~= nil and isFinite(now) and (now - mob.deadAt) > 0.65`, **permanently prune** the mob from `nextSwarm.mobs`!
4. **Elite Kill Drop Integration (`EquipmentDropRules.luau`, `EquipmentRuntimeAdapter.luau`, `DungeonRuntimeAdapter.luau` & `FieldMobController.client.luau`)**:
   - Add `guaranteed: boolean?` to `EquipmentDropRules.DropRollInput`: in `rollOnce`, gate `FieldMob` chance roll on `if source == "FieldMob" and input.guaranteed ~= true then ... end` (note: do NOT just pass `baseDropChance = 1` because `CHANCE_CAP = 0.75` would cap it at 75%!).
   - In `EquipmentRuntimeAdapter.luau`: add `EquipmentRuntimeAdapter.grantEliteDrops(userId: number, floorNumber: number, dropCount: number): ({ GrantedGearDrop }, boolean)` calling `rollGear` with `source = "FieldMob"`, `guaranteed = true`, and `applyRolledDrops` (keeps MagicFind grade weights, 200-slot bag cap, and lobby broadcast).
   - Add `isElite: boolean` to `FieldMobDomain.MobHitEntry`.
   - In `DungeonRuntimeAdapter.applyPlayerMobCleave`: separate normal kills (`not hit.isElite`) for `tryGrantFieldDrops` vs elite kills (`hit.isElite == true`) for `grantEliteDrops(userId, floorNumber, eliteKills * data.eliteEquipDropCount)`, and merge both `droppedGear` lists and `inventoryFull` flags cleanly.
   - In `FieldMobController.client.luau`: read `IsElite` from `MonsterDataSheet`. When creating a fresh visual for an Elite monster (before `collectParts` / `mountMobWeapon`), call `model:ScaleTo(1.35)` and multiply `footOffset *= 1.35` so scaled feet stay grounded on the floor (since `mobPoolByMonsterId` is keyed by `monsterId`, Elite IDs `11..13` already have isolated pools). Render nameplate text as `Localization.getText(LocalizationKeys.Monster_ElitePrefix, player) .. Localization.getText(nameKey, player)` with `nameLabel.TextColor3 = GOLD_COLOR` on both spawn and locale-change refresh.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1` exits 0 with zero missing localization keys.
- [x] `tests/unit/DungeonTableLoader.spec.luau` verifies parsing `CenterPacks`/`LeftPacks`/`RightPacks`/`SideFeatures`, `IsElite`, `AshWyvern.AggroRadius == 48`, and all 7 new `ConstDataSheet` keys.
- [x] `tests/unit/FieldMobDomain.spec.luau` verifies:
  1. 3-lane floor starts with `0` active mobs (`#swarm.mobs == 0`) and all packs `"Pending"`.
  2. Moving a player near a Center pack spawns ONLY that pack (Left/Right remain `"Pending"`), and newly spawned mobs inherit `swarm.hpMultiplier` (e.g. `1.7x` at 2P).
  3. Killing mobs when `mobRespawnSec == 0` leaves `respawnAt == nil`, marks pack `"Cleared"`, and prunes dead mobs from `swarm.mobs` after `> 0.65s`.
  4. Walking beyond `sleepRadius` puts an idle pack into `"Sleeping"` (omitted from `toMotionEntries`), and walking back wakes it with preserved HP.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + Excel/Loc checks + all Lune tests).
- [x] Zero Roblox engine globals inside `Shared/Config/`, `Shared/Rules/`, or `Server/Domain/`.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-076.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope (no DungeonSessionRules, DungeonRuntimeDomain, DungeonHudController, or Buff Shrine runtime edits).
Update DungeonDataSheet.xlsx, MonsterDataSheet.xlsx, ConstDataSheet.xlsx, and src/localization/WildHunter.csv, then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1` so all .txt tables and LocalizationKeys stay 100% synced.
Keep legacy MobPool-only synthetic test floors backwards-compatible in FieldMobDomain, add `guaranteed: boolean?` to EquipmentDropRules.DropRollInput + EquipmentRuntimeAdapter.grantEliteDrops (so Elites bypass the 75% FieldMob chance cap), scale Elite `footOffset *= 1.35` in FieldMobController, and verify monotonic nextMobId, lazy pack HP multiplier inheritance, sleep omission from toMotionEntries, and permanent dead-mob pruning when mobRespawnSec == 0.
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, update TASK-076.md (Status -> DONE + Completion Note) and Section 6 of docs/CURSOR_SOLO_PROTOCOL.md, and report changed files and test summary concisely.
```

## 7. Completion Note
- **Date**: `2026-12-15`
- **Model**: `Grok 4.7 High`
- **verify.ps1**: `PASS 562/562 (72 files)` (`555 -> 562`; two `DungeonTableLoader` cases, four `FieldMobDomain` cases, one `FieldFarming` case). Localization `365 keys` (`361 -> 365`).
- B1F–B15F keep `MobPool` and add Center/Left/Right packs plus `Left:Elite@0.50;Right:BuffShrine@0.50`. `MobRespawnSec` and `BossRespawnSec` are `0`. Elites `11/12/13` reuse `Stage1/Normal1..3`. Ash Wyvern aggro is `48`.
- Floors with lane packs start empty (`Pending`, `nextMobId = 1`) and materialize on a 95-stud trigger. Party `hpMultiplier` is applied at materialize (`120 * 1.7 = 204`). Ids only increase. `mobRespawnSec <= 0` leaves `respawnAt = nil`, the pack becomes `Cleared`, and dead mobs are removed after `0.65s`. Sleeping packs are omitted from `toMotionEntries` and wake with the same HP. Empty `lanePacks` and `createCustomSwarm` still spawn from the pool immediately.
- Elite kills call `grantEliteDrops` with `guaranteed = true`, so a FieldMob roll at rng `0.99` still hits when `baseDropChance = 1` (the 75% cap stays for non-guaranteed rolls). Fresh elite visuals `ScaleTo(1.35)` and `footOffset *= 1.35` before the weapon mount, and the nameplate uses `★ ` in gold.
- `BossRespawnSec = 0` is loaded, but `DungeonRuntimeDomain` (out of scope) still sets `bossRespawnAt = now + sec`, so a kill at t=12 respawns at t=12. No-respawn bosses stay on `TASK-077`. Legacy field tests clone B1 with `lanePacks = {}` and `mobRespawnSec = 5`.
