# TASK-125: First-Join 200×200 Tutorial Boss Arena (`목표지형1~2.png`) & Boss-to-Cage-to-Lobby Auto-Return

- **Owner**: Cursor (Implementation + Verification) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a session/respawn race condition.
- **Status**: DONE
- **Pillar**: BossAction | Idle

## 1. Goal (1-2 sentences)
Send brand-new players on their very first join directly into a solo `200×200` flat Lego-style Tutorial Combat Area (`목표지형1.png` floor + `목표지형2.png` outer `MountainRing_200`) standing right in front of the Boss Arena, and seamlessly transition them through Boss defeat → 100% Capture Cage overhead carry → automatic return to their 1F Lobby Pen while persisting `tutorialCompleted`.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/TutorialRules.luau` *(new pure-Luau module: 200×200 walkable layout, boss-front spawn coordinates, tutorial boss HP/damage scaling, legacy-profile completion check)*
- `src/ServerScriptService/Server/Core/DataConfig.luau` *(add optional `tutorialCompleted: boolean?` to `PlayerProfile`, `default.tutorialCompleted = false`, schema-v5 compatible `check` accepting `nil | boolean`, plus pure `DataConfig.isTutorialCompleted(profile)`)*
- `src/ServerScriptService/Server/Domain/DungeonRuntimeDomain.luau` *(support `isTutorial: boolean?` flag on `FloorRuntimeState` + `createTutorialInstance(...)` using `TutorialRules` boss HP scaling and zero field mobs)*
- `src/ServerScriptService/Server/Adapters/IdleLoopAdapter.luau` *(export `needsTutorial(userId)` and `markTutorialCompleted(userId)`; suppress initial Lobby teleport when the player is in an active Tutorial instance)*
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau` *(subscribe to `IdleLoopAdapter.onSessionReady` to auto-start the solo 200×200 Tutorial instance on `slotIndex`, build the 200×200 Lego floor + `MountainRing_200` + 30-stud invisible boundary walls at `WALK_SURFACE_Y = originY`, respawn in front of the boss on death, and mark completed + trigger existing CarryingCage auto-return to 1F Lobby on boss kill)*
- `tests/unit/TutorialRules.spec.luau`, `tests/unit/DataConfig.spec.luau`, `tests/unit/DungeonRuntimeDomain.spec.luau`

### Out of Scope (Do NOT touch)
- 1F Lobby Lego map (`TASK-123`) and B1F–B15F 500×500 dungeon maps (`TASK-124`).
- Tutorial HUD dialogue overlays / arrow guides (follow-up polish ticket after core combat onboarding is verified).
- `WildHunter.csv`, Excel sheets, or Combat/Weapon damage formulas.

## 3. Specification & Data Contracts

### 3.1 Pure Tutorial Layout & Rules (`TutorialRules.luau`)
Zero Roblox engine globals.

```luau
export type TutorialLayout = {
	originY: number,
	walkableSizeStuds: number,      -- 200 (playable flat Lego square [-100, +100] on X and Z; mountains sit OUTSIDE ±100)
	playerSpawn: { x: number, y: number, z: number },   -- (0, originY + 4, +54), directly in front of Boss Arena South gate
	bossArenaCenter: { x: number, y: number, z: number }, -- (0, originY, -24)
	bossArenaRadius: number,        -- 62 (spans Z = [-86, +38], leaving Z = [+38, +100] front staging apron)
	bossSpawn: { x: number, y: number, z: number },     -- (0, originY + 4, -36), facing South (+Z) toward player
	bossGatePos: { x: number, y: number, z: number },   -- (0, originY, +38)
	bossHpMult: number,             -- 0.35 (brisk ~25-40s first-join boss clear with starter Greatsword)
	bossDamageMult: number,         -- 0.45 (forgiving first-join damage)
	guaranteedCageEggId: number,    -- 503
}

TutorialRules.WALKABLE_SIZE_STUDS = 200
TutorialRules.BOSS_ARENA_RADIUS = 62
TutorialRules.BOSS_HP_MULT = 0.35
TutorialRules.BOSS_DAMAGE_MULT = 0.45

function TutorialRules.computeLayout(originY: number): TutorialLayout
function TutorialRules.toFloorLayout(originY: number): DungeonLayoutRules.FloorLayout
function TutorialRules.shouldEnterTutorial(
	tutorialCompleted: boolean?,
	highestBossId: number,
	penMonsterCount: number,
	penEggCount: number,
	hasCarriedCage: boolean
): boolean
```

**Exact `toFloorLayout(originY)` Contract**:
- Returns a valid `DungeonLayoutRules.FloorLayout` with `floor = 1`, `originY = originY`, `sizeStuds = 200`, `bossArenaCenter = (0, originY, -24)`, `bossArenaRadius = 62`, `dungeonEntrance = (0, originY + 4, +54)`, `bossEntrance = (0, originY + 4, +50)`, `bossSpawn = (0, originY + 4, -36)`, `bossGatePos = (0, originY, +38)`, and **only the `South` doorway** (`angleRad = math.pi * 0.5`, `widthStuds = 20`) so the player walks straight forward ~16 studs into the Boss Arena!
- `shouldEnterTutorial` rules:
  1. If `tutorialCompleted == true` -> `false`.
  2. If `tutorialCompleted == false` -> `true` (explicit new profile!).
  3. If `tutorialCompleted == nil` (legacy Schema v5 save from before this ticket): return `false` if `highestBossId > 0 or penMonsterCount > 0 or penEggCount > 0 or hasCarriedCage == true`, otherwise `true`.

### 3.2 Persistence Contract (`DataConfig.luau`)
- Add `tutorialCompleted: boolean?` to `PlayerProfile`.
- Set `DataConfig.default.tutorialCompleted = false`.
- Keep `schemaVersion = 5` (no breaking migration required!): add `isOptionalBoolean(value.tutorialCompleted)` inside `DataConfig.check` (accepts `nil`, `true`, `false`; rejects numbers/strings/tables).
- Export `DataConfig.isTutorialCompleted(profile: PlayerProfile): boolean` delegating to `not TutorialRules.shouldEnterTutorial(...)`.

### 3.3 Domain Support (`DungeonRuntimeDomain.luau`)
- Add `isTutorial: boolean?` to `FloorRuntimeState` (copied in `copyFloor`).
- Add `DungeonRuntimeDomain.createTutorialInstance(world, data, userId, slotIndex, now)`:
  - Uses Floor 1 config (`data.floorsByNumber[1]`) and `originY = DungeonLayoutRules.originYForSlot(slotIndex)` (reuses player's own 1..12 slot, guaranteeing zero overlap among concurrent new players!).
  - Sets `entryMode = "Solo"`, `maxPlayers = 1`, `isTutorial = true`.
  - Scales boss `maxHp = math.max(1, math.floor(bossMonster.baseHp * TutorialRules.BOSS_HP_MULT))` and `currentHp = maxHp`.
  - Sets `boss.phase = "Idle"` ready for immediate encounter when the player steps across `South` doorway into the arena.

### 3.4 Runtime Adapters (`IdleLoopAdapter.luau` + `DungeonRuntimeAdapter.luau`)
1. **`IdleLoopAdapter.luau`**:
   - Export `IdleLoopAdapter.needsTutorial(userId: number): boolean` (checks active session profile via `not DataConfig.isTutorialCompleted(session.profile)`).
   - Export `IdleLoopAdapter.markTutorialCompleted(userId: number)`: sets `session.profile.tutorialCompleted = true`, calls `document:SetCache(session.profile)`, sets `player:SetAttribute("TutorialActive", false)`, and pushes state.
   - In `onPlayerAdded` / `CharacterAdded`: if `player:GetAttribute("TutorialActive") == true`, skip `teleportToLobbySpawn(player)` so `DungeonRuntimeAdapter` controls tutorial spawn/respawn without fighting over character position!
2. **`DungeonRuntimeAdapter.luau`**:
   - On `IdleLoopAdapter.onSessionReady(player)`:
     - If `IdleLoopAdapter.needsTutorial(player.UserId)`:
       - Set `player:SetAttribute("TutorialActive", true)`.
       - Call `DungeonRuntimeDomain.createTutorialInstance(...)` using `slotIndex = IdleLoopAdapter.getSlotIndex(player.UserId)`.
       - Build the **200×200 Tutorial Lego Map** inside `Instance_<userId>` at exact **`WALK_SURFACE_Y = originY`**:
         - Green Lego grass floor `204 × 1.0 × 204` (`Top Y = originY - 0.08`, `CanCollide = true, CanQuery = true`, 2×2 Lego stud `Texture`).
         - Circular Boss Arena Lego stone disc (`radius = 62`, **`Top Y = originY`**, `thickness = 0.2`, `CanCollide = true, CanQuery = true`) + South approach path & spawn pad (`Top Y = originY`).
         - Stepped Lego perimeter walls + 30-stud invisible safety walls (`CanCollide = true, CanQuery = true`) along `X = ±100, Z = ±100`.
         - Clone `ServerStorage/Prefabs/Maps/MountainRing_200` at `(0, originY, 0)` (green hills + rocks matching `목표지형2.png`; gracefully skip if missing in unit/headless test).
         - Do **NOT** spawn any field mobs (`swarms[userId]` stays empty) or Buff Shrine / Warp Return Gate (focus 100% on the Boss straight ahead!).
       - Teleport player to `layout.dungeonEntrance` (`(0, originY + 4, +54)`) facing North (`(0, originY + 4, -36)` — directly looking at the Boss!) and set `ActiveDungeonFloor = 1` so combat, weapon grip, boss HUD, and Intro/KO cutscenes work automatically!
   - **Tutorial Boss Damage Scaling**: When `runtime.isTutorial == true`, multiply outgoing boss pattern damage by `TutorialRules.BOSS_DAMAGE_MULT`.
   - **Tutorial Death Protection**: When a player dies while `runtime.isTutorial == true`, set `pendingRespawn[userId] = { floor = 1, ownerUserId = userId, destination = "TutorialStart" }` and respawn them right back at `(0, originY + 4, +54)` with full HP (never send to Lobby before boss clear).
   - **Tutorial Boss Defeat → Capture Cage → Lobby Auto-Return**:
     - When `outcome.bossKilled == true` and `runtime.isTutorial == true`:
       1. Immediately call `IdleLoopAdapter.markTutorialCompleted(userId)` (so disconnect/rejoin never loops tutorial).
       2. Execute the standard guaranteed **100% Capture Cage grant (`eggId = 503`) → `CarryingCage` overhead carry → `CageCarryAutoReturnDelaySec` automatic return to 1F Lobby right in front of the player's Pen (`Plot_XX`)**.
       3. Dissolve and destroy the Tutorial instance on return so the player's slot (`Y = -500 * slotIndex`) is freed for regular B1F–B15F runs!

## 4. Acceptance Criteria (Automated Tests Only)
- [x] `TutorialRules.spec.luau` proves:
  - `200×200` walkable bounds fully contain `playerSpawn`, `bossArenaCenter ± bossArenaRadius`, and `bossSpawn`.
  - `playerSpawn` sits directly in front of the South Boss Arena gate (`z > bossGatePos.z`) and outside the arena (`not isInsideBossArena`).
  - `shouldEnterTutorial` returns `true` for brand-new profiles (`tutorialCompleted = false`), `false` when `tutorialCompleted = true`, and `false` for legacy profiles (`nil`) that already have `highestBossId > 0` or any beast/cage.
- [x] `DataConfig.spec.luau` proves `default.tutorialCompleted == false`, `check` accepts `nil | true | false` and rejects invalid types, and existing v1→v5 migration tests remain 100% green.
- [x] `DungeonRuntimeDomain.spec.luau` proves `createTutorialInstance` creates a Solo `isTutorial = true` instance with scaled boss HP and cleans up cleanly on `leaveFloor`.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content sync + `lune`).
- [x] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.

## 6. Completion Note
- `verify.ps1`: `PASS 710/710 (82 files)`.
- New `tutorialCompleted` stays on schema v5. `IdleSessionDomain.cloneProfile` copies it so the next idle tick does not drop the flag.
- Tutorial boss HP is `floor(baseHp * 0.35)` (`1575` for Ash Wyvern). Boss pattern damage is multiplied by `0.45` only while `isTutorial`. Boss kill grants egg `503`, then returns to the pen after `CageCarryAutoReturnDelaySec`.

## 5. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-125.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope.
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files and test summary concisely.
```
