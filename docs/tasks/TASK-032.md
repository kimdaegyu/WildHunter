# TASK-032: Zone 1 Prefab Swap Hooks & Central Asset Registry

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High` *(well-scoped pure contract rules, single central PrefabRegistry with client mirroring, and uniform whitebox-safe swap hooks across existing adapters)*
- **Status**: DONE
- **Pillar**: Infra / Idle / HackAndSlash / BossAction (Phase 4-A of `docs/ROADMAP_V1.md`)

## 1. Goal (1-2 sentences)
Introduce a pure-Luau `PrefabContractRules` contract + central `PrefabRegistry` (`ServerStorage/Prefabs` single drop point with startup validation warnings and automatic `ReplicatedStorage/Prefabs` client mirroring), and complete all remaining Zone 1 whitebox-safe prefab swap hooks (**Player Weapons**, **Training Dummy Lv1–Lv5**, **Pen Roaming Companions**, and **Boss Arena Barrier** alongside existing Pen Fences, Capture Cages, Field Mobs, Boss, and Map Gates) so dropping Tripo 3D `.rbxm` models into `ServerStorage/Prefabs/` works with zero gameplay code changes.

## 2. Scope & Files
### Create
- `src/ReplicatedStorage/Shared/Rules/PrefabContractRules.luau`
  - 100% pure Luau (`--!strict`, ZERO Roblox globals): defines `PrefabCategory`, Zone 1 manifest (`defaultZone1Manifest()`), deterministic prefab-name resolvers (`resolveWeaponPrefabName`, `resolveDummyPrefabName`, `resolvePenFencePrefabName`, `resolveCagePrefabName`), client-mirror category policy (`shouldMirrorToClient`), and a pure `validatePrefabSnapshot(category, snapshot)` checker enforcing `docs/ASSET_SPEC.md` rules (`PrimaryPart`, required `Attachment`s, `BreakPart` attributes, non-colliding visual meshes).
- `src/ServerScriptService/Server/Core/PrefabRegistry.luau`
  - Thin Roblox server service initialized first in `ServerBootstrap.server.luau`:
    1. Ensures `ServerStorage.Prefabs` and `ReplicatedStorage.Prefabs` folders exist.
    2. Scans all `Model`s in `ServerStorage.Prefabs`, builds a pure `PrefabSnapshot`, validates via `PrefabContractRules.validatePrefabSnapshot`, and emits clear `warn(...)` diagnostics for any missing `PrimaryPart`, `Attachment`, or Boss `BreakPart` attributes (never crashing — always whitebox-safe).
    3. Mirrors models belonging to client-visible categories (`FieldMob`, `CaptureCage`, `Weapon`, `Boss`, or matched by `PrefabContractRules.inferCategory`) from `ServerStorage.Prefabs` into `ReplicatedStorage.Prefabs` (replacing stale clones, stripping `Script`/`LocalScript` descendants defensively) so `FieldMobController` and `PenWorldController` automatically render dropped prefabs.
    4. Exposes `PrefabRegistry.clone(prefabName, category, options)` for normalized cloning (`CanCollide = false`, `CanTouch = false`, optional `Anchored` / `Massless`, preserving `CanQuery = true` on Boss parts tagged with `HitZone` or `BreakPartId`) and `PrefabRegistry.getAuditReport()`.
- `tests/unit/PrefabContractRules.spec.luau`
  - Pure Lune unit tests covering every Zone 1 manifest entry against actual `WeaponDataSheet.txt`, `MonsterDataSheet.txt`, and `FacilityUpgradeDataSheet.txt`, tier/grade/weapon name resolution (including `NaN`/`±Inf`/out-of-range inputs), client-mirroring classification, and `validatePrefabSnapshot` pass/fail diagnostics for Weapons, Dummies, Fences, Cages, Field Mobs, Bosses (with/without `HitZone`/`BreakPartId`), and Landmarks.

### Modify — Server Core & Adapters
- `src/ServerScriptService/Server/ServerBootstrap.server.luau`
  - Require and call `PrefabRegistry.init()` **before** `LobbyWhiteboxAdapter.init()` so prefabs are validated and mirrored before any adapter builds worlds or spawns visuals.
- `src/ServerScriptService/Server/Adapters/EquipmentRuntimeAdapter.luau`
  - Add exported helper `EquipmentRuntimeAdapter.getEquippedWeaponModelAssetId(userId: number, weaponType: CraftingRules.WeaponType): string?` that resolves the player's equipped weapon for `weaponType` (falling back to the matching `WeaponDataSheet` catalog entry's `modelAssetId`) so `CombatRuntimeAdapter` knows the exact weapon prefab name.
- `src/ServerScriptService/Server/Adapters/CombatRuntimeAdapter.luau`
  - Upgrade `ensureVisual` / `refreshWeaponVisual`:
    - Resolve prefab name via `PrefabContractRules.resolveWeaponPrefabName(weaponType, EquipmentRuntimeAdapter.getEquippedWeaponModelAssetId(player.UserId, weaponType))`.
    - When `PrefabRegistry.clone(prefabName, "Weapon", { anchored = false, massless = true })` returns a model, weld all parts internally to its `PrimaryPart`, align its `WeaponGrip` Attachment (falling back to `PrimaryPart.CFrame`) onto the character's `WeaponGrip`/`WeaponSheath` Attachment, preserve `HitboxStart`/`HitboxEnd`/`VFX_Origin`, and rebuild when the equipped `prefabName` changes.
    - Fall back seamlessly to the existing whitebox `MeshHost` block when no weapon prefab exists.
- `src/ServerScriptService/Server/Adapters/LobbyWhiteboxAdapter.luau`
  - Add `LobbyWhiteboxAdapter.setPlotDummyTier(slotIndex: number, dummyLevel: number)` (mirroring `setPlotPenTier`):
    - Resolves `TrainingDummy_Lv1..Lv5` via `PrefabContractRules.resolveDummyPrefabName(dummyLevel)`.
    - If `PrefabRegistry.clone(prefabName, "TrainingDummy", { anchored = true })` exists, mounts it at `DummyAnchor` under the existing `TrainingDummy` model (preserving `TrainingDummy` name, `HumanoidRootPart`, `DummyAnchor`, and `DummyName` stud-scaled `BillboardGui` so 5-stud auto-train and `LobbySignboardController` continue working untouched).
    - Also delegate `PenFence_Lv1..5` lookup to `PrefabRegistry.clone(visual.prefabName, "PenFence", { anchored = true })` with existing whitebox fallback.
- `src/ServerScriptService/Server/Adapters/IdleLoopAdapter.luau`
  - In `refreshVisuals`:
    - Call `LobbyWhiteboxAdapter.setPlotDummyTier(session.slotIndex, session.profile.dummyLevel)` alongside `setPlotPenTier` (and include `dummyLevel` in `visualSignature` so upgrading the dummy swaps tiers immediately).
    - Set `token:SetAttribute("PrefabName", monsterPrefabs[monster.monsterId] or "")` on each Pen `Companion` token part (loading `PrefabName` from `MonsterDataSheet` in `loadMetadata`) so `PenWorldController` can render real roaming monster prefabs client-side.
    - Delegate `CaptureCage_G1..5` lookup in `buildCaptureCageVisual` to `PrefabRegistry.clone(PrefabContractRules.resolveCagePrefabName(grade), "CaptureCage", ...)` while keeping `CarryGrip` alignment for overhead carried cages and existing whitebox fallback.
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`
  - Route `findPrefab` / landmark / boss prefab lookup through `PrefabRegistry.clone` (preserving `CanQuery = true` on Boss hitboxes and existing whitebox fallback).
  - Support optional `Prop_BossArenaBarrier` prefab override on the Boss Arena perimeter when present in `ServerStorage/Prefabs`, falling back cleanly to the existing 24-segment crimson barrier ring.

### Modify — Client Adapter
- `src/StarterPlayer/StarterPlayerScripts/Client/PenWorldController.client.luau`
  - When tracking a Pen `Companion` token with a non-empty `PrefabName` attribute, check `ReplicatedStorage:FindFirstChild("Prefabs"):FindFirstChild(prefabName)`:
    - If a `Model` exists, clone it locally as a non-colliding, anchored visual child under `PenWorldFx` (or tracked visual table), hide the whitebox cube (`part.LocalTransparencyModifier = 1` without touching server-replicated `BillboardGui` children), and sync its `PivotTo` to the roaming companion's `CFrame` each frame (with height offset normalized to ground). Clean up the visual clone in `untrackCompanion` and `Destroying`.
    - If no prefab exists, keep the existing whitebox companion cube untouched (100% backward-compatible).

### Out of Scope (Do NOT touch)
- Excel sheets (`*.xlsx` / `*.txt`) and Localization CSVs (`WildHunter.csv`) — no new strings or schema columns needed.
- Animation loading & `KeyframeMarkerReached` bindings (`TASK-033`).
- Production VFX Prefabs & 2D Sprite Atlas packing (`TASK-034`).
- Production UI Modal overhauls (`TASK-035`–`TASK-037`).
- Checking binary `.rbxm` 3D files into git (artist drops those in Roblox Studio `ServerStorage/Prefabs/`).

## 3. Reference (KDS Reuse)
- From `docs/kds-index.md`: `src\ReplicatedStorage\Shared\Util\R15RigUtil.luau` (optional reference only for safe non-colliding visual part normalization on R15/Model clones; keep WildHunter's implementation clean and standalone).

## 4. Specification & Data Contracts

### 4.1 `src/ReplicatedStorage/Shared/Rules/PrefabContractRules.luau`
```luau
--!strict
local PrefabContractRules = {}

export type PrefabCategory =
	"Weapon"
	| "TrainingDummy"
	| "PenFence"
	| "CaptureCage"
	| "FieldMob"
	| "Boss"
	| "Landmark"
	| "PlayerPlot"

export type ManifestEntry = {
	prefabName: string,
	category: PrefabCategory,
	clientVisible: boolean,
}

export type PartSnapshot = {
	name: string,
	canCollide: boolean,
	canQuery: boolean,
	hitZone: string?,
	hitZoneMult: number?,
	breakPartId: string?,
	breakThresholdRatio: number?,
}

export type PrefabSnapshot = {
	prefabName: string,
	hasPrimaryPart: boolean,
	primaryPartName: string?,
	attachmentNames: { [string]: boolean },
	parts: { PartSnapshot },
}

export type ValidationResult = {
	valid: boolean,
	warnings: { string },
	errors: { string },
}

function PrefabContractRules.defaultZone1Manifest(): { ManifestEntry }
function PrefabContractRules.inferCategory(prefabName: string): PrefabCategory?
function PrefabContractRules.shouldMirrorToClient(category: PrefabCategory): boolean
function PrefabContractRules.resolveWeaponPrefabName(weaponType: string, explicitModelAssetId: string?): string
function PrefabContractRules.resolveDummyPrefabName(dummyLevel: number): string
function PrefabContractRules.resolvePenFencePrefabName(penLevel: number, explicitPrefabName: string?): string
function PrefabContractRules.resolveCagePrefabName(gradeId: number): string
function PrefabContractRules.validatePrefabSnapshot(
	category: PrefabCategory,
	snapshot: PrefabSnapshot
): ValidationResult

return PrefabContractRules
```

### 4.2 Canonical Name Resolution & Tier Rules
1. **`resolveWeaponPrefabName(weaponType, explicitModelAssetId)`**:
   - If `explicitModelAssetId` is a non-empty trimmed string, return it.
   - Otherwise map `"Greatsword" -> "Weapon_Greatsword_01"`, `"Hammer" -> "Weapon_Hammer_01"`, `"DualBlades" -> "Weapon_DualBlades_01"`, `"Staff" -> "Weapon_Staff_01"` (unknown fallback -> `"Weapon_Greatsword_01"`).
2. **`resolveDummyPrefabName(dummyLevel)`**:
   - Sanitize non-finite / `< 1` to `1`; tier = `math.clamp(math.floor((lvl - 1) / 2) + 1, 1, 5)` (`Lv1–2 -> TrainingDummy_Lv1`, `Lv3–4 -> Lv2`, `Lv5–6 -> Lv3`, `Lv7–8 -> Lv4`, `Lv9+ -> Lv5`).
3. **`resolvePenFencePrefabName(penLevel, explicitPrefabName)`**:
   - If `explicitPrefabName` is non-empty trimmed string, return it; else same 1..5 tier formula -> `"PenFence_Lv" .. tier`.
4. **`resolveCagePrefabName(gradeId)`**:
   - Sanitize non-finite / `< 1` to `1`, clamp integer to `[1, 5]` -> `"CaptureCage_G" .. grade`.
5. **`shouldMirrorToClient(category)`**:
   - `true` for `"FieldMob"`, `"CaptureCage"`, `"Weapon"`, `"Boss"`; `false` for `"TrainingDummy"`, `"PenFence"`, `"Landmark"`, `"PlayerPlot"`.
6. **`inferCategory(prefabName)`**:
   - Prefix match: `"Weapon_"` -> `"Weapon"`, `"TrainingDummy_"` -> `"TrainingDummy"`, `"PenFence_"` -> `"PenFence"`, `"CaptureCage_"` -> `"CaptureCage"`, `"Mob_"` -> `"FieldMob"`, `"Boss_"` -> `"Boss"`, `"Prop_"` -> `"Landmark"`, `"PlayerPlotTemplate"` -> `"PlayerPlot"`, else `nil`.
7. **`defaultZone1Manifest()`**:
   - Returns all 26 Zone 1 prefabs matching `docs/ASSET_SPEC.md` §6.1 and real data tables:
     - Weapons (4): `Weapon_Greatsword_01`, `Weapon_Hammer_01`, `Weapon_DualBlades_01`, `Weapon_Staff_01`
     - Dummies (5): `TrainingDummy_Lv1`..`TrainingDummy_Lv5`
     - Pen Fences (5): `PenFence_Lv1`..`PenFence_Lv5`
     - Capture Cages (5): `CaptureCage_G1`..`CaptureCage_G5`
     - Field Mobs (3): `Mob_MossSlime`, `Mob_FangBoar`, `Mob_CaveStalker`
     - Boss (1): `Boss_AshWyvern`
     - Landmarks (3): `Prop_DungeonWarpGate`, `Prop_BossEntranceGate`, `Prop_BossArenaBarrier`
8. **`validatePrefabSnapshot(category, snapshot)`**:
   - Never mutates `snapshot`.
   - `errors` (fatal contract issues -> `valid = false`):
     - `not snapshot.hasPrimaryPart` -> `"Missing PrimaryPart"`.
     - For `"FieldMob"` and `"Boss"`: `snapshot.primaryPartName ~= "HumanoidRootPart"` -> `"PrimaryPart must be HumanoidRootPart"`.
     - For `"Boss"`: any part with `breakPartId` having missing/non-finite/non-positive `breakThresholdRatio` (or `> 1`) or non-finite/non-positive `hitZoneMult`, or `hitZone` not in `{"Weak", "Normal", "Armored"}` -> error naming the part.
   - `warnings` (non-fatal diagnostics logged in Output so artist fixes before launch):
     - Missing recommended Attachments per category (`docs/ASSET_SPEC.md`):
       - `"Weapon"`: `WeaponGrip`, `HitboxStart`, `HitboxEnd`, `VFX_Origin`
       - `"TrainingDummy"`: `VFX_Origin`, `UI_Overhead`
       - `"CaptureCage"`: `CarryGrip`, `VFX_Origin`, `UI_Overhead`
       - `"FieldMob"`: `VFX_Origin`, `UI_Overhead`
       - `"Boss"`: `VFX_Origin`, `UI_Overhead`, and warn if zero parts have `breakPartId` or zero parts have `hitZone == "Weak"`
       - `"Landmark"`: `VFX_Origin`
     - Any visual mesh part (`name ~= "HumanoidRootPart"` and not a fence/landmark collider) with `canCollide == true` in `"Weapon"`, `"CaptureCage"`, `"FieldMob"`, `"Boss"` -> warning naming the part.
   - `valid` is `true` iff `#errors == 0`.

### 4.3 `src/ServerScriptService/Server/Core/PrefabRegistry.luau`
```luau
--!strict
export type CloneOptions = {
	anchored: boolean?,
	massless: boolean?,
	preserveBossHitboxQuery: boolean?,
}

export type AuditEntry = {
	prefabName: string,
	category: PrefabContractRules.PrefabCategory?,
	valid: boolean,
	mirrored: boolean,
	errors: { string },
	warnings: { string },
}

function PrefabRegistry.init(): { AuditEntry }
function PrefabRegistry.has(prefabName: string): boolean
function PrefabRegistry.clone(
	prefabName: string,
	category: PrefabContractRules.PrefabCategory?,
	options: CloneOptions?
): Model?
function PrefabRegistry.getAuditReport(): { AuditEntry }
```
- **Safety Rules**:
  - `init()` is idempotent (safe if called twice) and handles an empty `ServerStorage/Prefabs` cleanly with zero warnings (whitebox mode stays completely silent!).
  - When mirroring to `ReplicatedStorage/Prefabs`, strip any `Script`, `LocalScript`, or `ModuleScript` inside the cloned template to prevent unintended execution on clients.
  - `clone()` returns `nil` when the prefab is absent or not a `Model` (never throws), leaving callers free to use their whitebox builder.
  - All cloned non-root visual parts get `CanCollide = false` and `CanTouch = false` for `Weapon`, `CaptureCage`, `FieldMob`, and `Boss`; Boss parts with `HitZone` or `BreakPartId` attributes keep `CanQuery = true` when `preserveBossHitboxQuery ~= false`.

## 5. Edge Cases to Verify (in `tests/unit/PrefabContractRules.spec.luau`)
1. **Data-Sheet Alignment**: Every `ModelAssetId` in `WeaponDataSheet.txt`, every `PrefabName` in `MonsterDataSheet.txt`, and every `PenPrefabName` in `FacilityUpgradeDataSheet.txt` exists in `PrefabContractRules.defaultZone1Manifest()` and resolves to the expected `PrefabCategory`.
2. **Tier & Grade Bounds**: `resolveDummyPrefabName` / `resolvePenFencePrefabName` / `resolveCagePrefabName` handle `0`, `-5`, `NaN`, `math.huge`, `999`, and whitespace-only explicit strings deterministically without crashing.
3. **Validation Diagnostics**:
   - Valid `Weapon`, `CaptureCage`, `FieldMob`, and `Boss` snapshots return `valid = true`, `#errors == 0`, `#warnings == 0`.
   - Missing `PrimaryPart`, wrong `Boss` root name (`Torso` instead of `HumanoidRootPart`), invalid `HitZone = "SuperWeak"`, `breakThresholdRatio = 0` or `NaN` produce `valid = false` with descriptive `errors`.
   - Missing `CarryGrip` on `CaptureCage` or `canCollide = true` on a `Weapon` visual part produce `valid = true` with descriptive `warnings`.
4. **Client Mirror Policy**: `shouldMirrorToClient` returns `true` for `FieldMob`, `CaptureCage`, `Weapon`, `Boss` and `false` for `PenFence`, `TrainingDummy`, `Landmark`, `PlayerPlot`.
5. **Immutability**: Calling `validatePrefabSnapshot` never mutates caller snapshot tables.

## 6. Acceptance Criteria (Automated Tests Only)
- [ ] `PrefabContractRules.luau` (`--!strict`, zero Roblox globals) and `tests/unit/PrefabContractRules.spec.luau` implemented and passing.
- [ ] `PrefabRegistry.luau` created, initialized first in `ServerBootstrap.server.luau`, validates dropped `ServerStorage/Prefabs` models, and mirrors client-visible categories to `ReplicatedStorage/Prefabs`.
- [ ] All Zone 1 prefab swap hooks wired with zero-regression whitebox fallbacks:
  - Weapons (`CombatRuntimeAdapter` + `EquipmentRuntimeAdapter.getEquippedWeaponModelAssetId`)
  - Training Dummy Lv1–Lv5 (`LobbyWhiteboxAdapter.setPlotDummyTier` + `IdleLoopAdapter`)
  - Pen Roaming Companions (`IdleLoopAdapter` `PrefabName` attribute + `PenWorldController` local visual clone)
  - Pen Fences, Capture Cages, Field Mobs, Boss, Map Gates, and optional `Prop_BossArenaBarrier` unified on `PrefabRegistry`.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + Excel/Loc checks + all Lune tests passing).
