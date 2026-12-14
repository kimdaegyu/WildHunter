# TASK-044: Excel-Driven Mob Weapon Table & Optimized 100+ Field Mob Pure Core (Spatial Hash, Hit Timing, Projectiles & Chunked Codec)

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High` *(100% pure Luau data/rules/domain + Excel tables + Lune tests with exact schemas, spatial hash algorithm, delayed hit-timing state machine, projectile stepping, and chunked buffer layout explicitly defined below)*
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: TODO
- **Pillar**: HackAndSlash (Phase 4.7 — Stage A 100+ Lightweight Field Mob Core)

## 1. Goal (1-2 sentences)
Add the Excel-driven `MobWeaponDataSheet.xlsx` + `MonsterDataSheet.xlsx` combat columns (weapon assignment, attack speed, hit timing, melee cone & projectile specs) and upgrade WildHunter's pure-Luau field-mob engine (`FieldMobDomain`, `MobMotionCodec`, `MobMotionBuffer`, `FieldMobLodRules`) to simulate **100+ simultaneous field mobs** cleanly with $O(N)$ spatial-hash separation, delayed hit-timing windups, pure-data melee/projectile attacks, and MTU-safe chunked `UnreliableRemoteEvent` packets (`<= 856` bytes).

## 2. Scope & Files
### Create / Modify — Excel Data Sheets (edit via `openpyxl`, then run `scripts/sync-content.ps1 -TablesOnly`)
- **Create `src/ReplicatedStorage/Shared/Table/MobWeaponDataSheet.xlsx`** (+ generated `MobWeaponDataSheet.txt`)
  - Exact 17 columns & 3 initial rows in Section 4.1A (covering fast melee `Sword_Basic`, heavy melee `Sword_Heavy`, and ranged projectile `Wand_Bolt` — all referencing `Sword1` during Stage A Temp verification).
- **Modify `src/ReplicatedStorage/Shared/Table/MonsterDataSheet.xlsx`** (+ regenerated `MonsterDataSheet.txt`)
  - Append the 7 optional columns from `docs/DATA_SCHEMA.md` §9 (`MobWeaponId`, `MoveSpeed`, `AttackSpeedMult`, `AggroRadius`, `IdleAnimClip`, `MoveAnimClip`, `AttackAnimClip`) to existing rows `1, 2, 3, 101` (exact values in Section 4.1B). Keep all existing columns/values untouched.

### Create — Pure Rules & Tests (`--!strict`, ZERO Roblox globals)
- `src/ReplicatedStorage/Shared/Rules/FieldMobLodRules.luau`
  - Pure 3-tier distance LOD (`Near` / `Mid` / `Far`) for 100+ client mob rendering + pure `RightHand` weapon `GripOffset` CSV parser (`parseVec3Csv`, `resolveLod`, `shouldStepFrame`). Exact signatures in Section 4.3.
- `tests/unit/MobWeaponTableLoader.spec.luau`
  - Unit tests verifying `MobWeaponDataSheet.txt` + extended `MonsterDataSheet.txt` loading, `resolveMobCombatProfile` (effective cooldown/duration/hitTiming scaled by `AttackSpeedMult`, clamp guards, missing weapon fallback), and malformed row safety.
- `tests/unit/FieldMobLodRules.spec.luau`
  - Unit tests verifying `Near`/`Mid`/`Far` LOD boundaries, `shouldStepFrame` cadence (`1/2/4`), `parseVec3Csv` valid/malformed/NaN handling, and `resolveMobFootY`.
- `tests/sim/FieldSwarmScale.spec.luau`
  - Deterministic **120-mob stress & combat simulation** verifying:
    - 120 simultaneous mixed Melee + Projectile mobs step cleanly via spatial-hash separation without overlaps or entering boss arena/safe zones,
    - Delayed `HitTimingSec` delivers damage on the exact configured tick (and killing a mob mid-windup cancels its pending hit!),
    - Projectile mobs spawn projectiles at `HitTimingSec`, advance them at `ProjectileSpeed`, collide with players (or expire at `ProjectileMaxRange`), and enforce `MAX_ACTIVE_PROJECTILES = 128`,
    - `MobMotionCodec.encodeChunked` encodes all 120 mobs into 4 packets all `<= 900` bytes (each `<= 856` bytes) with lossless `attackSeq` roundtrip.

### Modify — Pure Config, Util & Domain (`--!strict`, ZERO Roblox globals)
- `src/ReplicatedStorage/Shared/Config/RemoteNames.luau`
  - Add `MobProjectileEvent = "MobProjectileEvent"`.
- `src/ReplicatedStorage/Shared/Config/DungeonTableLoader.luau`
  - Accept optional `mobWeapons: { { [string]: string } }?` in `DungeonTablesInput` (defaults to `{}` when omitted so all existing callers/tests stay valid).
  - Export `MobAttackMode = "Melee" | "Projectile"`, `MobWeaponConfig`, `MobCombatProfile`, and add `mobWeaponsById: { [number]: MobWeaponConfig }` + `useTempCombatPrefabs: boolean` + `tempSwarmTestCount: number` on `LoadedDungeonData`.
  - Extend `MonsterConfig` with optional fields (`mobWeaponId: number?`, `moveSpeed: number?`, `attackSpeedMult: number?`, `aggroRadius: number?`, `idleAnimClip: string?`, `moveAnimClip: string?`, `attackAnimClip: string?`) parsed with safe defaults when omitted.
  - Export `DungeonTableLoader.resolveMobCombatProfile(monster: MonsterConfig?, mobWeaponsById: { [number]: MobWeaponConfig }?): MobCombatProfile` (exact formulas in Section 4.2).
- `src/ReplicatedStorage/Shared/Util/MobMotionCodec.luau`
  - Add optional `attackSeq: number?` on `MobMotionEntry` (packed into the **existing unused byte at offset `+21`** as `u8` `0..255`; keeps `STRIDE_BYTES = 24` and `HEADER_BYTES = 16` unchanged so every existing packet-size test passes!).
  - Export `MobMotionCodec.MAX_ENTRIES_PER_PACKET = 35` (`16 + 35 * 24 = 856 <= 900`-byte `UnreliableRemoteEvent` MTU).
  - Export `MobMotionCodec.encodeChunked(floor: number, serverTime: number, entries: { MobMotionEntry }, maxEntriesPerPacket: number?): { buffer }`.
- `src/ReplicatedStorage/Shared/Util/MobMotionBuffer.luau`
  - Carry optional `attackSeq: number?` through `Sample`, `SampledPose`, and `MobMotionBuffer.push(..., attackSeq: number?)` (non-interpolated: `sample` returns `right.attackSeq` / `latest.attackSeq`, defaulting to `0` when omitted).
- `src/ServerScriptService/Server/Domain/FieldMobDomain.luau`
  - **O(N) Spatial Hash Separation**: replace the $O(N^2)$ double loop in `separateAlive` with a deterministic 2D spatial hash grid (`cellSize = SEPARATION_RADIUS = 4.5`, iterating cells in deterministic order and comparing pairs with `left.mobId < right.mobId` across the 9 neighboring cells).
  - **Table-Driven Combat, Attack Windup (`HitTimingSec`) & Attack Sequence (`attackSeq`)**:
    - Extend `FieldMobState` with `attackSeq: number`, `attackHitAt: number?`, `attackEndAt: number?`, `attackHitResolved: boolean`, `attackDirX: number`, `attackDirZ: number`, `deadAt: number?`.
    - Extend `FloorMobSwarmState` with `projectiles: { MobProjectileState }`, `nextProjectileId: number`.
    - Export `MobProjectileState` and `MobProjectileEvent` (`kind = "Spawn" | "Hit" | "Expire"`).
    - Update `FieldMobDomain.stepSwarm(...)` to return `(FloorMobSwarmState, { MobAttackEvent }, { MobProjectileEvent })` (3rd return value is backward-compatible with 2-value callers in existing tests!).
    - Implement exact attack lifecycle + projectile stepping + `MAX_ACTIVE_PROJECTILES = 128` cap (Section 4.4).
    - Export `FieldMobDomain.createCustomSwarm(floorCfg, data, customPool: { DungeonTableLoader.MobSpawnEntry }): FloorMobSwarmState` and `FieldMobDomain.toMotionEntries(swarm, now?: number, deadGraceSec?: number): { MobMotionCodec.MobMotionEntry }` (when `now` & `deadGraceSec` are passed, omits mobs dead longer than `deadGraceSec` to save bandwidth; omitting both preserves legacy full-list output!).

### Modify — Existing Tests (Backward-Compatibility + New Assertions)
- `tests/unit/MobMotionCodec.spec.luau`: add assertions for `attackSeq` (`0..255`, negative/overflow/NaN clamping) and `encodeChunked` splitting 120 mobs into 4 chunks all `<= 856` bytes.
- `tests/unit/MobMotionBuffer.spec.luau`: add assertion that `attackSeq` is preserved without interpolation.
- `tests/unit/FieldMobDomain.spec.luau`: update the existing melee attack test where `MonsterDataSheet` now gives Monster `1` `HitTimingSec = 0.34` (verify swing enters `"Attack"` with `attackSeq = 1` at `t = 50`, emits damage when stepping across `t = 50.34`, and legacy `hitTimingSec = 0` synthetic monsters still hit immediately!).

### Out of Scope (Do NOT touch)
- Roblox Runtime Adapters & Client Controllers (`DungeonRuntimeAdapter.luau`, `FieldMobController.client.luau`, `PenWorldController.client.luau`, `CombatController.client.luau`, `PrefabRegistry.luau`) — wired in **`TASK-045`**.
- `BossPartDataSheet.xlsx`, `BossPatternDataSheet.xlsx`, `BossCombatFSM.luau`, `BossPoseRules.luau`, `WildHunter.csv`.

## 3. Reference (Optional — KDS Reuse)
- Concept from `docs/kds-index.md`: `UnitMotionCodec` compact binary encoding + MTU-safe chunking for 100+ simultaneous field units.

## 4. Specification & Data Contracts

### 4.1 Excel Sheets
#### A. New `src/ReplicatedStorage/Shared/Table/MobWeaponDataSheet.xlsx`
Columns (Row 1 exact headers):
`Id,Code,PrefabName,AttackMode,AttackRange,AttackCooldownSec,AttackDurationSec,HitTimingSec,HitRadius,HitAngleDeg,ProjectileSpeed,ProjectileMaxRange,ProjectilePrefabName,ProjectileColorHex,AttackAnimClip,GripOffsetPos,GripOffsetRotDeg`

Seed rows:
| `Id` | `Code` | `PrefabName` | `AttackMode` | `AttackRange` | `AttackCooldownSec` | `AttackDurationSec` | `HitTimingSec` | `HitRadius` | `HitAngleDeg` | `ProjectileSpeed` | `ProjectileMaxRange` | `ProjectilePrefabName` | `ProjectileColorHex` | `AttackAnimClip` | `GripOffsetPos` | `GripOffsetRotDeg` |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| `1` | `Sword_Basic` | `Sword1` | `Melee` | `6` | `1.4` | `0.72` | `0.34` | `3.5` | `110` | `0` | `0` | `""` | `#F59E0B` | `Mob_R15_Attack_Melee` | `-0.1,-0.255,-1.1` | `0,0,90` |
| `2` | `Sword_Heavy` | `Sword1` | `Melee` | `6.5` | `1.8` | `0.9` | `0.46` | `4` | `130` | `0` | `0` | `""` | `#F59E0B` | `Mob_R15_Attack_Melee` | `-0.1,-0.255,-1.1` | `0,0,90` |
| `3` | `Wand_Bolt` | `Sword1` | `Projectile` | `26` | `2` | `0.8` | `0.4` | `1.8` | `0` | `38` | `34` | `""` | `#38BDF8` | `Mob_R15_Attack_Ranged` | `-0.1,-0.255,-1.1` | `0,0,90` |

#### B. `src/ReplicatedStorage/Shared/Table/MonsterDataSheet.xlsx` (append 7 columns)
| `Id` | `MobWeaponId` | `MoveSpeed` | `AttackSpeedMult` | `AggroRadius` | `IdleAnimClip` | `MoveAnimClip` | `AttackAnimClip` |
|---|---|---|---|---|---|---|---|
| `1` | `1` | `11` | `1` | `55` | `Mob_R15_Idle` | `Mob_R15_Move` | `""` |
| `2` | `2` | `12.5` | `1` | `55` | `Mob_R15_Idle` | `Mob_R15_Move` | `""` |
| `3` | `3` | `10.5` | `1` | `60` | `Mob_R15_Idle` | `Mob_R15_Move` | `""` |
| `101` | `0` | `0` | `1` | `0` | `""` | `""` | `""` |

### 4.2 `DungeonTableLoader.luau` Contracts
```luau
export type MobAttackMode = "Melee" | "Projectile"

export type MobWeaponConfig = {
	id: number,
	code: string,
	prefabName: string,
	attackMode: MobAttackMode,
	attackRange: number,
	attackCooldownSec: number,
	attackDurationSec: number,
	hitTimingSec: number,
	hitRadius: number,
	hitAngleDeg: number,
	projectileSpeed: number,
	projectileMaxRange: number,
	projectilePrefabName: string,
	projectileColorHex: string,
	attackAnimClip: string,
	gripOffsetPos: string,
	gripOffsetRotDeg: string,
}

export type MobCombatProfile = {
	weaponId: number,
	weaponPrefabName: string,
	attackMode: MobAttackMode,
	attackRange: number,
	attackCooldownSec: number,
	attackDurationSec: number,
	hitTimingSec: number,
	hitRadius: number,
	hitAngleDeg: number,
	projectileSpeed: number,
	projectileMaxRange: number,
	projectilePrefabName: string,
	projectileColorHex: string,
	moveSpeed: number,
	aggroRadius: number,
	idleAnimClip: string,
	moveAnimClip: string,
	attackAnimClip: string,
}

-- Resolution rules:
-- * speedMult = clamp(monster.attackSpeedMult or 1, 0.25, 4.0)
-- * If monster has valid mobWeaponId found in mobWeaponsById:
--     cooldown = math.max(0.25, weapon.attackCooldownSec / speedMult)
--     duration = math.clamp(weapon.attackDurationSec / speedMult, 0.15, cooldown)
--     hitTiming = math.clamp(weapon.hitTimingSec / speedMult, 0, duration)
-- * If no weapon (mobWeaponId == 0 / nil / not found):
--     Melee fallback: attackRange = 5.5, cooldown = 1.4 / speedMult, duration = 0.6 / speedMult,
--     hitTiming = 0 (preserves legacy instant-hit behavior for synthetic tests without MobWeaponDataSheet!),
--     hitRadius = 2.5, hitAngleDeg = 120.
-- * moveSpeed = if valid > 0 then monster.moveSpeed else 11
-- * aggroRadius = if valid > 0 then monster.aggroRadius else 55
function DungeonTableLoader.resolveMobCombatProfile(
	monster: MonsterConfig?,
	mobWeaponsById: { [number]: MobWeaponConfig }?
): MobCombatProfile
```

### 4.3 `FieldMobLodRules.luau` Contract
```luau
export type LodTier = "Near" | "Mid" | "Far"

export type LodPolicy = {
	tier: LodTier,
	moveStride: number, -- 1 = every frame, 2 = every 2nd frame, 4 = every 4th frame
	animate: boolean, -- true for Near & Mid, false for Far (pauses Animator tracks)
	showBillboard: boolean, -- true only when dist <= BILLBOARD_MAX_DIST (55) or damaged within Near
}

FieldMobLodRules.NEAR_DIST_STUDS = 75
FieldMobLodRules.MID_DIST_STUDS = 140
FieldMobLodRules.BILLBOARD_DIST_STUDS = 55

function FieldMobLodRules.resolveLod(distanceStuds: number, isDamaged: boolean?): LodPolicy
function FieldMobLodRules.shouldStepFrame(frameIndex: number, mobId: number, moveStride: number): boolean
-- Parses "x,y,z" CSV string into (x, y, z); invalid/empty/non-finite returns (0, 0, 0).
function FieldMobLodRules.parseVec3Csv(raw: string?): (number, number, number)
-- Computes root Y so feet touch floorY: (poseY - 3) + footOffset (default footOffset = 3).
function FieldMobLodRules.resolveMobRootY(poseY: number, footOffset: number?): number
```

### 4.4 `FieldMobDomain.luau` Attack Windup, Projectiles & Spatial Hash Rules
1. **State Transitions**:
   - **Windup/Active Attack**: While `mob.attackEndAt ~= nil and now < mob.attackEndAt`:
     - Mob stays in `state = "Attack"` and does NOT move (faces locked `attackDir` or target).
     - When `not mob.attackHitResolved and mob.attackHitAt ~= nil and now >= mob.attackHitAt`:
       - Set `mob.attackHitResolved = true`.
       - **Melee**: Check `targetUserId` (if alive & eligible) is within `profile.attackRange + profile.hitRadius * 0.5` AND within `profile.hitAngleDeg * 0.5` of `(mob.attackDirX, mob.attackDirZ)` (or within `2.2` studs point-blank). If inside, emit `MobAttackEvent`.
       - **Projectile**: Aim from `(mob.x, mob.z)` toward live target (fallback `(mob.attackDirX, mob.attackDirZ)`), spawn `MobProjectileState` with `vx = dirX * speed`, `vz = dirZ * speed`, `y = mob.y + 0.5`, `radius = profile.hitRadius`, `maxDistSq = profile.projectileMaxRange^2`, `expiresAt = now + (profile.projectileMaxRange / math.max(1, speed)) + 0.25`. Enforce `MAX_ACTIVE_PROJECTILES = 128` (if full, drop oldest projectile with `"Expire"` event). Emit `MobProjectileEvent` (`kind = "Spawn"`).
   - **Start New Attack**: When `mob.attackEndAt == nil or now >= mob.attackEndAt`:
     - If target within `profile.attackRange` and `now >= mob.attackCooldownEnd`:
       - Face target, store normalized `(attackDirX, attackDirZ)`, set `mob.state = "Attack"`, increment `mob.attackSeq = (mob.attackSeq + 1) % 256`, set `mob.attackCooldownEnd = now + profile.attackCooldownSec`, `mob.attackEndAt = now + profile.attackDurationSec`, `mob.attackHitAt = now + profile.hitTimingSec`, `mob.attackHitResolved = false`.
       - If `profile.hitTimingSec <= 0`, resolve the hit immediately on this tick (100% legacy compatibility!).
     - Else if target within `profile.attackRange` (on cooldown): `mob.state = "Idle"` (or `"Chase"` if target stepped out of range; note: keep `"Chase"` if `profile.hitTimingSec <= 0` for legacy test line 286, OR hold `"Idle"` while waiting between swings — check `FieldMobDomain.spec.luau` line 286 and align!).
   - **Mob Death Cancellation**: In `applyPlayerCleave`, when `killed == true`, clear `mob.attackHitAt = nil`, `mob.attackEndAt = nil`, `mob.attackHitResolved = true`, set `mob.deadAt = stamp`. A dead mob NEVER lands a pending melee hit or spawns a projectile!
2. **Projectile Stepping** (runs once per `stepSwarm` over `nextSwarm.projectiles`):
   - Advance `proj.x += proj.vx * stepDt`, `proj.z += proj.vz * stepDt`, accumulate `traveled`.
   - Check hit against every alive eligible player (`distanceSq <= (proj.radius + 1.5)^2` -> emit `MobAttackEvent` + `MobProjectileEvent(kind="Hit")`, remove projectile).
   - Else if `traveledSq >= proj.maxDistSq` or `now >= proj.expiresAt` or outside deck wall or inside boss arena -> emit `MobProjectileEvent(kind="Expire")`, remove projectile.
3. **Spatial Hash Separation ($O(N)$)**:
   - Cell key `(cx, cz)` where `cx = math.floor(mob.x / SEPARATION_RADIUS)`, `cz = math.floor(mob.z / SEPARATION_RADIUS)`.
   - Insert alive mobs into `grid[cx][cz]`. Iterate alive mobs in `mobId` order; for each mob check 9 cells `(cx-1..cx+1, cz-1..cz+1)` and apply symmetric push only when `other.mobId > mob.mobId` and `distSq < SEPARATION_RADIUS^2`. Produces mathematically identical pushout to the $O(N^2)$ loop in $O(N)$ time!
4. **Chunked Codec (`MobMotionCodec.encodeChunked`)**:
   - Clamps `maxPer = math.clamp(math.floor(maxEntriesPerPacket or 35), 1, 35)`.
   - Returns `{}` for empty entries (or `{ encode(floor, serverTime, {}) }`? Return `{}` when `#entries == 0` so no empty UDP packets are sent!).
   - Every returned buffer has `buffer.len(buf) <= 856` bytes and decodes cleanly via `MobMotionCodec.decode(buf)`.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `MobWeaponDataSheet.xlsx/.txt` and extended `MonsterDataSheet.xlsx/.txt` pass `python scripts/sync_tables.py --check`.
- [ ] `DungeonTableLoader` parses `MobWeaponDataSheet` and `MonsterDataSheet` combat columns and exposes `resolveMobCombatProfile`.
- [ ] `FieldMobDomain` uses $O(N)$ spatial-hash separation, delayed `HitTimingSec` (with death cancellation), melee + projectile simulation (`MAX_ACTIVE_PROJECTILES = 128`), and `createCustomSwarm`.
- [ ] `MobMotionCodec` packs `attackSeq` into byte `+21` (keeping 24-byte stride) and exports `encodeChunked` (`<= 856` bytes/packet).
- [ ] `tests/unit/MobWeaponTableLoader.spec.luau`, `tests/unit/FieldMobLodRules.spec.luau`, and `tests/sim/FieldSwarmScale.spec.luau` (120-mob stress simulation) all pass.
- [ ] Zero Roblox engine globals in `Shared/Rules/`, `Shared/Config/`, `Shared/Util/`, `Server/Domain/`.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0`.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-044.md and implement strictly within its Scope & Files and Data Contracts.
Create MobWeaponDataSheet.xlsx and extend MonsterDataSheet.xlsx via Python openpyxl, then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` (never hand-edit .txt files).
Do NOT modify anything listed under Out of Scope (DungeonRuntimeAdapter, FieldMobController, PenWorldController, CombatController, PrefabRegistry, Boss sheets, or WildHunter.csv).
Keep MobMotionCodec.STRIDE_BYTES == 24 by storing attackSeq in existing byte offset +21, and make sure FieldMobDomain.stepSwarm stays 100% pure Luau (zero Roblox globals, no input mutation) with O(N) spatial-hash separation.
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files and test summary concisely.
```
