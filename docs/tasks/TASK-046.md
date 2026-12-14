# TASK-046: Official Prefab Folder Architecture (`StageN/`, `UserWeapon/`, `MonsterWeapon/`) & Cutover From `Temp`

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High` *(exact folder hierarchy, path resolvers, PrefabRegistry subfolder mirroring, Boss animation prefix fallback, Stage Normal1 fallback, Excel values, and unit test updates are all explicitly specified below)*
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: TODO
- **Pillar**: Infra / BossAction / HackAndSlash (Phase 4.7 — Stage B Official Cutover)

## 1. Goal (1-2 sentences)
Switch WildHunter from temporary `Temp/` prefabs to the developer's finalized `ServerStorage.Prefabs` folder hierarchy — **`Stage<N>/{Boss, Normal1, Normal2, Normal3, ...}`**, **`UserWeapon/<WeaponName>`**, and shared **`MonsterWeapon/<WeaponName>`** (usable by any monster on any stage) — ensuring automatic client mirroring, clean boss/mob animation clip fallback, and zero-error Studio & Lune verification.

## 2. Official Studio Prefab Layout (Already Set Up by Developer)
```text
ServerStorage.Prefabs
├── Stage1/                     -- StageN (N = 1..15) per-stage monsters
│   ├── Boss                    -- Model (HumanoidRigDescription + AnimationController + Tail RigidConstraint)
│   └── Normal1                 -- Model (Humanoid-less R15 + AnimationController; Normal2, Normal3... added later)
├── UserWeapon/                 -- Player weapons
│   └── Weapon_Greatsword_01    -- Model (existing player greatsword; Hammer/DualBlades/Staff added later)
└── MonsterWeapon/              -- Shared monster weapons usable by ANY monster on ANY stage
    └── Sword1                  -- MeshPart (Bow1, Wand1, Axe1... added later)
```

## 3. Scope & Files
### Modify — Excel Data Sheets (edit via `openpyxl`, then run `scripts/sync-content.ps1 -TablesOnly`)
- `src/ReplicatedStorage/Shared/Table/ConstDataSheet.xlsx` (+ regenerated `ConstDataSheet.txt`)
  - Set `UseTempCombatPrefabs` from `true` to **`false`** (keep `TempSwarmTestCount = 0`).
- `src/ReplicatedStorage/Shared/Table/MonsterDataSheet.xlsx` (+ regenerated `MonsterDataSheet.txt`)
  - Update `PrefabName` to the official `Stage1/` paths (keep all other columns unchanged):
    - `Id = 1` (`MossSlime`): `PrefabName = "Stage1/Normal1"`
    - `Id = 2` (`FangBoar`): `PrefabName = "Stage1/Normal2"` *(falls back cleanly to `Stage1/Normal1` until `Normal2` is dropped into `Stage1`!)*
    - `Id = 3` (`CaveStalker`): `PrefabName = "Stage1/Normal3"` *(falls back cleanly to `Stage1/Normal1` until `Normal3` is dropped into `Stage1`!)*
    - `Id = 101` (`AshWyvern`): `PrefabName = "Stage1/Boss"`
- `src/ReplicatedStorage/Shared/Table/MobWeaponDataSheet.xlsx` (+ `.txt`)
  - Keep `PrefabName = "Sword1"` on rows `1..3` (automatically resolved to `"MonsterWeapon/Sword1"` by `PrefabContractRules.resolveCombatPrefabPath("MobWeapon", ...)` so Excel authors only need to type the weapon name, OR may optionally type `"MonsterWeapon/Sword1"`).
- `src/ReplicatedStorage/Shared/Table/WeaponDataSheet.xlsx` (+ `.txt`)
  - No edit needed! Existing `ModelAssetId = "Weapon_Greatsword_01"` (`Weapon_Hammer_01`, `Weapon_DualBlades_01`, `Weapon_Staff_01`) automatically resolves to `"UserWeapon/<ModelAssetId>"` with fallback to root `"<ModelAssetId>"`.

### Modify — Pure Rules (`--!strict`, ZERO Roblox globals)
- `src/ReplicatedStorage/Shared/Rules/PrefabContractRules.luau`
  - **Update `inferCategory(prefabPath: string): PrefabCategory?`**:
    - Match structured folder paths FIRST (preserving all existing root prefix matches for backward compatibility):
      - `^UserWeapon/` -> `"Weapon"`
      - `^MonsterWeapon/` -> `"MobWeapon"`
      - `^Stage%d+/Boss` -> `"Boss"`
      - `^Stage%d+/Normal` or `^Stage%d+/Mob_` -> `"FieldMob"`
  - **Export `PrefabContractRules.resolveWeaponPrefabPath(weaponType: string, explicitModelAssetId: string?): string`**:
    - Calls `resolveWeaponPrefabName(weaponType, explicitModelAssetId)`.
    - If the name already contains `"/"`, return it as-is; otherwise return `"UserWeapon/" .. name`.
    - Keep `resolveWeaponPrefabName` unchanged for backward compatibility!
  - **Update `PrefabContractRules.resolveCombatPrefabPath(category, prefabName, useTempPrefabs?)`**:
    - Keep `useTempPrefabs == true` behavior (`Temp/Boss1`, `Temp/Normal1`, `Temp/Sword1`) for backward compatibility.
    - When `useTempPrefabs ~= true`:
      - If `name == ""` -> return `"", false`.
      - If `category == "Weapon"` and no `"/"` in `name` -> return `"UserWeapon/" .. name, false`.
      - If `category == "MobWeapon"` and no `"/"` in `name` -> return `"MonsterWeapon/" .. name, false`.
      - Otherwise (including `Stage1/Boss`, `Stage1/Normal1`, or already-prefixed paths) -> return `name, false`.
  - **Export `PrefabContractRules.resolveStageFallbackPath(prefabPath: string?): string?`**:
    - If `prefabPath` matches `^(Stage%d+)/Normal(%d+)$` where the index is `~= "1"`, returns `stageFolder .. "/Normal1"` (e.g., `"Stage1/Normal2"` -> `"Stage1/Normal1"`). Otherwise returns `nil`.
  - **Update `PrefabContractRules.defaultZone1Manifest()`**:
    - Update Zone 1 combat entries to match the official structure:
      - Player weapons (`4`): `UserWeapon/Weapon_Greatsword_01`, `UserWeapon/Weapon_Hammer_01`, `UserWeapon/Weapon_DualBlades_01`, `UserWeapon/Weapon_Staff_01` (category `"Weapon"`)
      - Monster weapon (`1`): `MonsterWeapon/Sword1` (category `"MobWeapon"`)
      - Stage 1 field mobs (`3`): `Stage1/Normal1`, `Stage1/Normal2`, `Stage1/Normal3` (category `"FieldMob"`)
      - Stage 1 boss (`1`): `Stage1/Boss` (category `"Boss"`)
      - Keep TrainingDummy (`5`), PenFence (`5`), CaptureCage (`5`), Landmark (`3`) unchanged (`27` total entries).

### Modify — Server Core & Adapters
- `src/ServerScriptService/Server/Core/PrefabRegistry.luau`
  - **Mirror & Audit Structured Subfolders in `PrefabRegistry.init()`**:
    - Scan direct `Folder` children of `ServerStorage.Prefabs`:
      1. **`^Stage%d+$`** (`Stage1`, `Stage2`, ...): mirror into `ReplicatedStorage.Prefabs.<StageFolder>`. For each `Model` child:
         - Infer category via `PrefabContractRules.inferCategory(folder.Name .. "/" .. child.Name)` (`"Boss"` or `"FieldMob"`).
         - Run `auditModelWithCategory(child, category, folder.Name .. "/" .. child.Name)` (calls `restorePrimaryPartIfDropped` + `validatePrefabSnapshot`).
         - Mirror into `ReplicatedStorage.Prefabs.<StageFolder>.<child.Name>` with `stripScripts` (strips `Stage1.Normal1.Script`!).
      2. **`UserWeapon`**: mirror into `ReplicatedStorage.Prefabs.UserWeapon`. For each `Model` or `BasePart` child: audit `Model` as `"Weapon"` and mirror with `stripScripts`.
      3. **`MonsterWeapon`**: mirror into `ReplicatedStorage.Prefabs.MonsterWeapon`. For each `Model` or `BasePart` child: mirror with `stripScripts` (all monsters on all stages read from here!).
      4. **`Temp`**: keep existing optional mirror ONLY if `ServerStorage.Prefabs.Temp` exists; destroy stale `ReplicatedStorage.Prefabs.Temp` if absent (already handled!).
    - Clean up stale mirrored subfolders (`MIRROR_ATTRIBUTE == true`) that no longer exist in `ServerStorage.Prefabs`.
  - Update `inferCloneCategory(prefabPath, category)`: check `PrefabContractRules.inferCategory(prefabPath)` BEFORE falling back to leaf name so `"Stage1/Boss"`, `"Stage1/Normal1"`, `"UserWeapon/Weapon_Greatsword_01"`, `"MonsterWeapon/Sword1"` all resolve exact categories!
- `src/ServerScriptService/Server/Adapters/CombatRuntimeAdapter.luau`
  - Update `resolveActivePrefabName(userId, weaponType)` to check **`PrefabContractRules.resolveWeaponPrefabPath(weaponType, explicitModelAssetId)`** (`"UserWeapon/Weapon_Greatsword_01"`) FIRST via `PrefabRegistry.has(userWeaponPath)`, falling back to root `PrefabContractRules.resolveWeaponPrefabName(...)` (`"Weapon_Greatsword_01"`) if `UserWeapon/` entry is missing!
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`
  - **CRITICAL — Safe Instance Name & Boss Animation Prefix Fallback (`Stage1/Boss`)**:
    - In `adoptPrefab` and `buildWhiteboxBoss`: sanitize `model.Name = string.gsub(monster.prefabName, "/", "_")` (e.g., `"Stage1_Boss"` — never put `"/"` inside an Instance `Name`!).
    - In `playBossClip(model, clipName, targetDurationSec)`:
      1. Try `play(clipName)` (e.g., `"Stage1_Boss_Idle"` or pattern `"Boss_AshWyvern_ClawSwipe_01"`).
      2. If that fails and `clipName` starts with `model.Name .. "_"` (e.g., `"Stage1_Boss_Idle"`, `"Stage1_Boss_Stun_Loop"`, `"Stage1_Boss_Death"`, `"Stage1_Boss_PartBreak"`, `"Stage1_Boss_Knockdown_Loop"`, `"Stage1_Boss_HitFlinch"`): extract the suffix (`"_Idle"`, `"_Stun_Loop"`, etc.) and try `"Boss_AshWyvern" .. suffix` so `Stage1/Boss` immediately plays all 11 existing `Boss_AshWyvern_*` clips in `LocalMonsterKFS` / `Animations/Boss`, while allowing future `Stage2_Boss_*` custom clips to override automatically!
      3. Finally fall back to `Boss_AshWyvern_Idle` before stopping.

### Modify — Client Controllers
- `src/StarterPlayer/StarterPlayerScripts/Client/FieldMobController.client.luau`
  - In `adoptPrefab(prefabName)`:
    - Resolve `path = PrefabContractRules.resolveCombatPrefabPath("FieldMob", prefabName, useTempCombatPrefabs)`.
    - Try `template = findPath(prefabs, path)`.
    - If `template == nil`, check `fallbackPath = PrefabContractRules.resolveStageFallbackPath(path)`; if non-nil, try `findPath(prefabs, fallbackPath)` (so `Stage1/Normal2` and `Stage1/Normal3` render as `Stage1/Normal1` until those models are added to `Stage1`!).
    - Sanitize `model.Name = string.gsub(prefabName, "/", "_")` (never put `"/"` in Instance `Name`).
  - In `mountMobWeapon`: already calls `PrefabContractRules.resolveCombatPrefabPath("MobWeapon", profile.weaponPrefabName, useTempCombatPrefabs)` -> now resolves `"MonsterWeapon/Sword1"` and finds `ReplicatedStorage.Prefabs.MonsterWeapon.Sword1` automatically! (Verify it handles both `MeshPart` and `Model` cleanly.)
- `src/StarterPlayer/StarterPlayerScripts/Client/PenWorldController.client.luau`
  - Add the same `PrefabContractRules.resolveStageFallbackPath(path)` fallback inside `findPrefabTemplate(prefabName)` so tamed companions for `Stage1/Normal2` / `Stage1/Normal3` also render as `Stage1/Normal1` instead of whitebox blocks!

### Modify — Tests
- `tests/unit/DungeonTableLoader.spec.luau`:
  - Update expected `moss.prefabName` to `"Stage1/Normal1"` and `ash.prefabName` to `"Stage1/Boss"`.
- `tests/unit/MobWeaponTableLoader.spec.luau`:
  - Update real-sheet `assert.falsy(data.useTempCombatPrefabs)` (now `false` in `ConstDataSheet.txt`), and verify `PrefabContractRules.resolveCombatPrefabPath("MobWeapon", sword.prefabName, data.useTempCombatPrefabs)` resolves to `"MonsterWeapon/Sword1"`.
- `tests/unit/PrefabContractRules.spec.luau`:
  - Update manifest count (`26 -> 27`, adding `MobWeapon = 1`), update `data sheets only reference manifest prefabs` test to also check `MobWeaponDataSheet.txt` (resolving via `resolveCombatPrefabPath` / `resolveWeaponPrefabPath`), and add unit tests for:
    - `inferCategory` on `"Stage1/Boss"`, `"Stage1/Normal1"`, `"Stage15/Normal3"`, `"UserWeapon/Weapon_Greatsword_01"`, `"MonsterWeapon/Sword1"`.
    - `resolveWeaponPrefabPath` (`"Weapon_Greatsword_01"` -> `"UserWeapon/Weapon_Greatsword_01"`, already-prefixed kept as-is).
    - `resolveCombatPrefabPath` with `useTempPrefabs = false` (`MobWeapon` `"Sword1"` -> `"MonsterWeapon/Sword1"`, `"MonsterWeapon/Sword1"` -> unchanged; `Boss` `"Stage1/Boss"` -> `"Stage1/Boss"`).
    - `resolveStageFallbackPath` (`"Stage1/Normal2"` -> `"Stage1/Normal1"`, `"Stage1/Normal1"` -> `nil`, `"Stage1/Boss"` -> `nil`, `""` -> `nil`).

### Out of Scope (Do NOT touch)
- `src/ServerStorage/Prefabs/*.rbxmx` legacy files on disk (leave untouched so developer can delete them manually when ready).
- `BossCombatFSM.luau`, `FieldMobDomain.luau`, `MobMotionCodec.luau`, `FieldMobLodRules.luau`, `MobR15AnimFallback.luau`, `SoundManager.luau`, `VfxManager.luau`, `WildHunter.csv`.

## 4. Specification & Data Contracts

### 4.1 `PrefabContractRules.luau` New/Updated Signatures
```luau
-- Category inference order:
--   1. Folder paths:
--      * "^UserWeapon/"       -> "Weapon"
--      * "^MonsterWeapon/"    -> "MobWeapon"
--      * "^Stage%d+/Boss"     -> "Boss"
--      * "^Stage%d+/Normal"   -> "FieldMob"
--      * "^Stage%d+/Mob_"     -> "FieldMob"
--   2. Legacy root prefixes (Weapon_, MobWeapon_, TrainingDummy_, PenFence_, CaptureCage_, Mob_, Boss_, Prop_, PlayerPlotTemplate)
function PrefabContractRules.inferCategory(prefabName: string): PrefabCategory?

-- Resolves player weapon path under UserWeapon/:
--   "Weapon_Greatsword_01"            -> "UserWeapon/Weapon_Greatsword_01"
--   "UserWeapon/Weapon_Greatsword_01" -> "UserWeapon/Weapon_Greatsword_01"
function PrefabContractRules.resolveWeaponPrefabPath(weaponType: string, explicitModelAssetId: string?): string

-- Resolves combat prefab path under ServerStorage.Prefabs / ReplicatedStorage.Prefabs:
--   * useTempPrefabs == true  -> Temp/Boss1, Temp/Normal1, Temp/Sword1
--   * useTempPrefabs ~= true:
--       - Weapon    (no "/") -> "UserWeapon/" .. name
--       - MobWeapon (no "/") -> "MonsterWeapon/" .. name
--       - Boss / FieldMob / already contains "/" -> name
function PrefabContractRules.resolveCombatPrefabPath(
	category: PrefabCategory,
	prefabName: string,
	useTempPrefabs: boolean?
): (string, boolean)

-- For "Stage<N>/Normal<K>" where K ~= "1", returns "Stage<N>/Normal1"; otherwise returns nil.
function PrefabContractRules.resolveStageFallbackPath(prefabPath: string?): string?
```

### 4.2 Edge Cases to Handle
1. **No `"/"` in Roblox Instance Names**: `model.Name` MUST replace `"/"` with `"_"` (e.g. `"Stage1_Boss"`, `"Stage1_Normal1"`) so Studio Explorer, `AnimationContractRules`, and `FindFirstChild` never choke on slash characters.
2. **Boss Animation Continuity**: Because `Stage1/Boss` becomes `model.Name = "Stage1_Boss"` while existing Studio clips are named `Boss_AshWyvern_*`, `playBossClip` MUST fall back from `Stage1_Boss_<Suffix>` to `Boss_AshWyvern_<Suffix>` when `Stage1_Boss_<Suffix>` is absent.
3. **Future `Stage2..Stage15` Zero-Code Scaling**: `PrefabRegistry.init()` matches `^Stage%d+$` dynamically (not hardcoded to `"Stage1"`), so adding `Stage2/Boss`, `Stage2/Normal1..4`, or any new weapon in `MonsterWeapon/` or `UserWeapon/` works automatically after editing Excel!
4. **Embedded Scripts Stripped Everywhere**: `Stage1.Normal1` still contains its test `Script` in Studio — `PrefabRegistry` MUST call `stripScripts` on every mirrored child in `Stage<N>`, `UserWeapon`, and `MonsterWeapon` as well as in `cloneInstance`.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `ConstDataSheet.xlsx/.txt` sets `UseTempCombatPrefabs = false`; `MonsterDataSheet.xlsx/.txt` sets `Stage1/Normal1`, `Stage1/Normal2`, `Stage1/Normal3`, `Stage1/Boss`.
- [ ] `PrefabRegistry.luau` audits and mirrors `Stage<N>/`, `UserWeapon/`, and `MonsterWeapon/` (both `Model` and `BasePart`, stripping all scripts).
- [ ] `CombatRuntimeAdapter.luau` loads player weapons from `UserWeapon/` first with root fallback.
- [ ] `DungeonRuntimeAdapter.luau` loads `Stage1/Boss`, sanitizes `model.Name` (`Stage1_Boss`), and falls back to `Boss_AshWyvern_*` animation clips cleanly.
- [ ] `FieldMobController.client.luau` and `PenWorldController.client.luau` load `Stage<N>/Normal*` (with `Normal1` fallback) and `MonsterWeapon/<PrefabName>` cleanly.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0`.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-046.md and implement strictly within its Scope & Files and Data Contracts.
Edit ConstDataSheet.xlsx (UseTempCombatPrefabs=false) and MonsterDataSheet.xlsx (PrefabName -> Stage1/Normal1, Stage1/Normal2, Stage1/Normal3, Stage1/Boss) via Python openpyxl, then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` (never hand-edit .txt files).
Do NOT modify anything listed under Out of Scope (src/ServerStorage/Prefabs/*.rbxmx, BossCombatFSM, FieldMobDomain, MobMotionCodec, FieldMobLodRules, MobR15AnimFallback, SoundManager, VfxManager, or WildHunter.csv).
Pay special attention to:
1. PrefabRegistry.init() dynamically mirroring `^Stage%d+$`, `UserWeapon`, and `MonsterWeapon` folders (both Model and BasePart, stripping scripts like Stage1.Normal1.Script).
2. DungeonRuntimeAdapter sanitizing model.Name (`Stage1/Boss` -> `Stage1_Boss`) and falling back to `Boss_AshWyvern_<Suffix>` clips when `Stage1_Boss_<Suffix>` doesn't exist so all 11 existing boss animations keep playing.
3. FieldMobController and PenWorldController falling back from `StageN/Normal2..K` to `StageN/Normal1` when not yet placed, and loading mob weapons from `MonsterWeapon/<PrefabName>`.
4. CombatRuntimeAdapter resolving player weapons from `UserWeapon/<ModelAssetId>` first (with root fallback).
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files and test summary concisely.
```
