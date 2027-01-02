# WildHunter Asset Pipeline Contract (Tripo 3D + NoCapMoCap)

This contract bridges external 3D/animation tools (**Tripo**, **NoCapMoCap**) and Luau code so Cursor never has to guess rig structure or animation timings.

## 1. Tripo 3D Models (`assets/tripo/` -> Roblox Studio Prefabs)

### Polycount & LOD Budgets
| Asset Type | Target Triangles | Texture Resolution | Collision |
|---|---|---|---|
| Field Normal Mob | 1,500 – 4,000 | 512×512 | Single simplified hitbox capsule/box (`CanCollide = false` on mesh parts) |
| Boss Monster | 8,000 – 18,000 | 1024×1024 | Root collider + per-part `CanQuery = true` hitboxes |
| Weapon / Capture Cage / Companion | 800 – 3,000 | 512×512 | Non-colliding visual mesh |

### Art Direction & Active Asset Pipeline (`Codex/Antigravity 2D` -> `Tripo3D` / `RigWrap` / `Blender MCP` -> `Roblox Studio`)
- **Visual Style & Master Production Workbook**:
  - Environment & Lighting Target: `docs/references/env_style_reference.jpg` (`배경시안.png`) + `docs/DUNGEON_ART_BIBLE.md`.
  - Complete prompts & tracking for Lobby, Tutorial (`Buff Chick`), and `Stage1`..`Stage15` (ending at `B15F Cute Pomeranian`): `docs/Dungeon_Art_Production_Master.xlsx`.
  - Core Icon & Prop Motifs: **Dumbbell (`덤벨`)** & **Protein Powder (`단백질 파우더`)**.
  - **Prefab Storage Format**: Strictly maintain `ServerStorage.Prefabs.Stage1` (`Normal1`, `Normal2`, `Normal3`, `Boss`) across `Tutorial` and `Stage1`..`Stage15`.
- **Dungeon Bosses (`Codex 2D Turnaround` -> `Tripo3D Tailless` -> `Studio Tail Attach`)**:
  1. Generate **3 clean orthographic views (`front`, `right`, `back`)** on a plain neutral gray background using the locked watertight A-pose formula (ref: `docs/references/stage1_boss_front/right/back.jpg`): gorilla/gymnimal muscular proportions, painted tribal markings instead of overlapping straps/armor, tight warrior shorts, **NO weapon, NO tail**.
  2. Model **WITHOUT tail** in **Tripo3D** Multi-View → import into Roblox Studio as skinned `MeshPart` + `HumanoidRigDescription` + `AnimationController(Animator)` (`ServerStorage.Prefabs.StageX/Boss`).
  3. Attach the breakable **`Tail`** separately inside **Roblox Studio** (`Anchored = false`, `CanCollide = false`, `CanQuery = true`, `Massless = true`, `RigidConstraint` to `Hips` bone). *(Zero manual Blender tail-splitting needed!)*
- **Field Normal Mobs (`RigWrap R15` + `Head.Helmet` + `585×559 Classic Clothing` + `Studio MCP Weapons`)**:
  1. Build Humanoid-less R15 mob characters via Roblox Studio plugin **`RigWrap`** (`ServerStorage.Prefabs.StageX/Normal1..3`, matching `ServerStorage.Prefabs.Stage1/Normal1`).
  2. **Animal Head (`Head.Helmet` Contract)**: Set `Model.Head.Transparency = 1.0` (hidden R15 base head), generate a stylized 3D animal head `Helmet` `MeshPart` (`2D → Tripo3D → Blender MCP` normalized to `~1.8–2.2` studs, `Anchored = false`, `CanCollide = false`, `CanQuery = false`, `Massless = true`), parent it under `Head` as **`Head.Helmet`**, and weld via `WeldConstraint` (`Part0 = Head`, `Part1 = Helmet`) using **Roblox Studio MCP**. *(Stages may share 1 species `Helmet` across `Normal1..3` or add headband/helm tier variants.)*
  3. Author official Roblox **Classic Clothing `585×559` px** templates (`Shirts.png` + `Pants.png`; ref: `docs/references/stage1_mob1_shirts_585x559.png`, `stage1_mob1_pants_585x559.png`) via **Codex (GPT-6.3 Astra)** / Antigravity.
  4. Build mob weapons via **Roblox Studio MCP** (attached to `RightHand` via `WeaponGrip` or `MobWeaponDataSheet.xlsx` offsets).
- **3D Environment Props (`Tripo3D` + `Blender MCP` Only — Zero Manual Blender Sculpting)**:
  - Hero landmarks (gates, buff shrines, elite totems, biome trees/crystals, lobby fountain/pavilion): 2D reference → `Tripo3D` → automated **`Blender MCP`** normalization (bottom-center pivot, 1:1 stud scale, decimate ≤ 4–6k tris, clean material tint prep).
  - Modular bridges, arena wall segments, and mountain rings: generated procedurally via **`Blender MCP`**.
  - Flat walk floors & canals: `Roblox Part` + baked `MaterialService` **`MaterialVariant`** tiles (strict `WALK_SURFACE_Y = originY`).

### Standard Model Hierarchy & Attachments
Every combat-capable Model MUST follow:
- `Model.PrimaryPart = HumanoidRootPart` (anchored=false in prefab; runtime adapter anchors root for bosses, keeping all R15 limbs & attachments unanchored).
- Required `Attachment` names (placed under root or relevant bone/part):
  - `WeaponGrip` — weapon attachment point in hand (active combat / Lobby PVP On).
  - `WeaponSheath` — weapon attachment point on character back (Lobby PVP Off).
  - `HitboxStart` / `HitboxEnd` — raycast/swept-hitbox endpoints on weapons or claws/tails.
  - `VFX_Origin` — default impact/breath/aura origin.
  - `UI_Overhead` — health bar / boss title anchor.
- **Boss Rig Standard (`HumanoidRigDescription` Skinned Mesh — Phase 4.7)**:
  - Bosses use a **single skinned `MeshPart` + `Bone` hierarchy + `HumanoidRigDescription` + `AnimationController(Animator)`** (NO `Humanoid`, NO Avatar Auto-Setup split limbs; reference: `ServerStorage/Prefabs/Temp/Boss1`).
  - `Model.PrimaryPart` is the skinned body `MeshPart` (e.g., `tripo_node_d4306e76`), oriented with `-Z` forward and `+Y` up. At runtime, `DungeonRuntimeAdapter` normalizes `PrimaryPart.PivotOffset = CFrame.identity`, keeps `PrimaryPart.Anchored = true` & `CanQuery = true`, and drives R15 boss animations via `AnimationController.Animator` (retargeted automatically by `HumanoidRigDescription`).
  - **Tail-Only Part Break (Head & Back Part Breaks & Seal VFX Removed)**:
    - The ONLY breakable part is **`Tail`** (e.g., `Boss1.tripo_node_d4306e76.Tail`, `BasePart` with `Anchored = false`, `CanCollide = false`, `CanQuery = true`, `Massless = true`), attached to the pelvis bone (`mixamorig:Hips`) via `RigidConstraint` (`Attachment0 = Hips Bone`, `Attachment1 = Tail.TailAttachment`).
    - **`Head` and `Back` part breaks and their restraint-seal VFX (`VFX_Seal_HeadCrown`, `VFX_Seal_BackChains`) are REMOVED.**
    - On Tail break: trigger `VFX_Boss_PartBreak` once, hide the boss's `Tail` mesh (`Transparency = 1`, `CanQuery = false`) and its optional `TailShackle` VFX, clone the `Tail` with all `Constraint`/`JointInstance` stripped as a physical `SeveredTail` debris part (`Anchored = false`, `CanCollide = true`, launched via `BossPoseRules.computeSeveredTailImpulse`), fade & destroy it after `12s`, and award bonus break drops to all active encounter participants.
    - Hitting the skinned boss body (`partId = nil`) deals `1.0x` damage and accumulates Stun/Knockdown normally; `CombatController` uses `HumanoidRigDescription` bone positions (`Chest`, `HeadBase`) for multi-circle penetration barriers and 100% camera core fade.
- **Lightweight Humanoid-less R15 Field Mob Standard (100+ Mobs — Phase 4.7)**:
  - Field mobs use a **Humanoid-less R15 rig** (`Model.PrimaryPart = HumanoidRootPart`, 15 R15 `MeshPart` limbs joined by `Motor6D`, `AnimationController -> Animator`, NO `Humanoid`, NO embedded `Script`s; reference: `ServerStorage/Prefabs/Temp/Normal1`).
  - At runtime on the client (`FieldMobController`), ONLY `HumanoidRootPart` is `Anchored = true` (moved in a single `Workspace:BulkMoveTo` batch per frame); all 15 limbs and the equipped weapon are `Anchored = false`, `CanCollide = false`, `CanQuery = false`, `CanTouch = false`, `Massless = true`.
  - **Mob Weapon Prefabs (`MobWeapon_*` / `Temp.Sword1`)**: Either a raw `MeshPart`/`BasePart` (like `ServerStorage/Prefabs/Temp/Sword1`) or a `Model` with `PrimaryPart`. If a `WeaponGrip` Attachment exists on the weapon, it aligns to `RightHand.RightGripAttachment`; otherwise it welds to `RightHand` using `MobWeaponDataSheet.xlsx` (`GripOffsetPos`, `GripOffsetRotDeg`).
  - **Field armory (TASK-330)**. Studio `ServerStorage.Prefabs.MonsterWeapon` contains `DumbbellHammer`, `ProteinWand`, `Kettlebell`, `BarbellSpear`, and `WristCrossbow`. Each model has a PrimaryPart with WeaponGrip, HitboxStart, HitboxEnd and VFX_Origin. The existing client mount creates welds. Mesh selection stays in MobWeaponDataSheet.
  - **Shot art**. Set ProjectilePrefabName to the full relative path `MonsterWeapon/ShotProtein`, `MonsterWeapon/ShotBolt` or `MonsterWeapon/ShotKettlebell`. Local forward is -Z. Reset both Trail history and all tint overrides on pool reuse. Keep high contrast cores visible at every quality level. Restore missing templates using `scripts/studio/build_field_armory.luau` in Edit. Never map Prefabs through Rojo.
  - **R15 Shared Animations (`Idle`, `Move`, `Attack`)**: Play through `AnimationController.Animator` using shared R15 clips (`Mob_R15_Idle`, `Mob_R15_Move`, `Mob_R15_Attack_Melee`, `Mob_R15_Attack_Ranged`) or per-monster/per-weapon overrides from `.xlsx`.

### 1.0 Legacy Avatar Setup Note (Deprecated for Bosses)
*(Replaced by `HumanoidRigDescription` above; `Boss_AshWyvern_sample` / legacy R15 multi-part bosses remain backward-compatible during `Temp` -> Official migration until `TASK-046`.)*

### 1.1 Lobby Player Plot Prefab (`PlayerPlotTemplate`)
- Author **one single master prefab** (`ServerStorage/Prefabs/PlayerPlotTemplate`) and clone it to all 12 radial slots using `ConstDataSheet` (`LobbyPlotCenterDist`, `LobbyPlotSideLength`, `LobbyPlotDummyOffset`).
- Prefab local front (`-Z` LookVector) faces the Pen gate; when placed at radial angle `θ`, both the Plot and its Training Dummy face `(0, 0)`.
- Compose the template from modular Tripo 3D props (fence section, arch gate, banner lantern, capture cage pad, straw Training Dummy) with Attachments (`EggSlot_1..4` — retained internal slot names for Capture Cages, `DummyAnchor`, `OwnerSign`, `PenBoundsMin`, `PenBoundsMax`).
- **Floating Owner Avatar Portrait (`OwnerAvatarAnchor` / `OwnerAvatarBillboard`)**: Mount a stud-scaled `BillboardGui` (`UDim2.fromScale(8.5, 10.5)`) high above the Pen center (`Y = 16` studs) showing the owner's circular Roblox avatar headshot (`rbxthumb://type=AvatarHeadShot&id=<userId>&w=180&h=180` inside a circular bordered frame) and `DisplayName` beneath, visible across the 1F Lobby (hidden when plot is unowned).
- **Interactive 3D Upgrade Signboards (`PenUpgradeSign`, `DummyUpgradeSign`)**:
  - `PenUpgradeSign`: Mounted on `FenceFrontLeft` facing `-Z` (outward toward plaza), adorned client-side in `PlayerGui` with a clickable Style-1 `SurfaceGui` button (`UpgradePen`).
  - `DummyUpgradeSign`: Freestanding post & board beside `TrainingDummy` at local `-X` (`6.8` studs away, outside the 6-stud auto-train ring and opposite the `+X` Space-exit lane), facing `-Z`, adorned client-side in `PlayerGui` with a clickable Style-1 `SurfaceGui` button (`UpgradeDummy`).
- **Pen Level Architectural Tiers (`ServerStorage/Prefabs/PenFence_Lv<1..10>`)**: Swapped cleanly 1:1 onto the Plot's `FenceMount` anchor per `penLevel` (`FacilityUpgradeDataSheet.PenPrefabName`), matching the 10-tier enclosure progression:
  - `Lv1` Basic Timber, `Lv2` Reinforced Wood, `Lv3` Stone & Iron Bar (torches), `Lv4` Fortified Stone, `Lv5` Dark Obsidian & Red Neon, `Lv6` Reinforced Alloy & Electric Fence, `Lv7` Beast Containment Armored Fortress (lasers + searchlights), `Lv8` Runic Obsidian (glowing runes + floating corner crystals + portal arch), `Lv9` Apex Cyber-Fortress (hologram energy barriers + security towers), `Lv10` Legendary Beast Citadel (gold & obsidian + beast statues + crystals + hologram barriers + searchlights).
  - **20-Stud Gate Clearance Contract**: Open-top gate tiers (`Lv1..4, Lv6..7, Lv9`) omit overhead lintels completely; tall-arch gate tiers (`Lv5, Lv8, Lv10`) and any whitebox fallback lintel MUST provide **`>= 20` studs clear vertical passage height** (arch underside `Y >= 20`, arch parts `CanCollide = false`) so overhead carried cages and full-scale Bosses clear cleanly.
  - **Unoccupied Plot Hiding**: Plots with `OwnerUserId == 0` are parked out of `Workspace.WildHunterLobby` (no fence, no Training Dummy, no rings/pads/signs rendered for empty slots) and mounted dynamically on player claim.
- **Training Dummy (`ServerStorage/Prefabs/TrainingDummy_Lv<1..10>`)**: Mounted at `DummyAnchor`, facing `(0, 0)`, with a visible ground ring (`radius = DummyAutoRadiusStuds = 6` studs) indicating the auto-training trigger zone and a clear right-side exit clearance (`+X * 8` studs relative to Dummy CFrame).

### 1.2 Tiered Capture Cage Spec (`CaptureCage_G1`..`CaptureCage_G5`)
Replaces legacy "patterned eggs" across both Stage-1 whitebox and Stage-2 Tripo 3D prefabs (`ServerStorage/Prefabs/CaptureCage_G<1..5>`):
- **Progression by `GradeId` (Wood → Iron → Beast Bone & Rune)**:
  - `G1 (Common)`: Timber/Wood bars & rope bindings (`Enum.Material.Wood`), minimal dust/breath puffs.
  - `G2 (Rare)`: Riveted Iron bars & padlock (`Enum.Material.Metal`), subtle cool-blue (`#3B82F6`) mist/smoke seeping between bars.
  - `G3 (Epic)`: Heavy Forged Iron bars + sealing chains (`Enum.Material.DiamondPlate` / `Metal`), violet (`#A855F7`) aura motes + smoke.
  - `G4 (Legendary)`: Giant Beast Bone rib-bars + carved rune corner posts (`Enum.Material.Slate` + `Neon` rune inlays), golden (`#F59E0B`) glowing aura, sparks, and rising smoke through the bars.
  - `G5 (Mythic)`: Ancient Sovereign Bone & Abyssal Rune cage (`Enum.Material.Slate` + `Neon` floating rune core), intense crimson (`#EF4444`) swirling aura and dense smoke venting outward between the bars.
- **Required Attachments / VFX**:
  - `VFX_Origin` centered inside the cage interior hosting grade-colored `ParticleEmitter`s (aura glow + wispy smoke drifting outward past the bars) and a `PointLight` (intensity/range scaled by `GradeId`, boosted when ready to open/tame).
  - `UI_Overhead` above the top frame for stud-scaled `BillboardGui` nameplate and ready indicator.

## 2. NoCapMoCap Animations (`assets/nocapmocap/` -> Roblox Animation Assets)

### Entity Rig & Retarget Compatibility Matrix (CRITICAL)
| Entity Type | Runtime Rig Architecture | Animation Format & Retarget Requirement |
|---|---|---|
| **Player Character** | Standard **R15** (`Humanoid` + `Animator`) | Standard R15 `KeyframeSequence` / `AnimationId` plays directly. |
| **Field Normal Mobs (`Normal1..3`)** | Humanoid-less **R15** (`15 Motor6D MeshParts` + `AnimationController(Animator)`) | Standard R15 `KeyframeSequence` / `AnimationId` plays directly. |
| **Dungeon Bosses (`Tutorial`, `Stage1..15/Boss`)** | **Skinned `MeshPart` + `Bone` (`mixamorig:*`) + `HumanoidRigDescription` + `AnimationController(Animator)`** (NO `Motor6D` R15 limbs) | **MUST publish with `AnimationRigData` (`HasARD = true`, e.g. `Boss_Gym_Intro_Flex`)** for native Roblox retargeting on **Live servers & Studio**. Publishing plain R15 `KeyframeSequence` without `AnimationRigData` (`HasARD = false`) causes **0 bone matches (frozen boss)** unless the `KeyframeSequence` is also placed in `ReplicatedStorage.LocalMonsterKFS` (Studio-only fallback via `AnimationDriver.resolveRetargetedAnimation`). Always test boss clips on an actual `HumanoidRigDescription` skinned boss rig, not an R15 dummy. |

### Naming Convention
`<EntityType>_<EntityId>_<Action>_<Variant>`
Examples:
- `Player_Greatsword_Attack_01`, `Player_Greatsword_Dodge_Forward`
- `Boss_MagmaWyvern_TailSweep_01`, `Boss_MagmaWyvern_Roar_Enrage`
- `Mob_Slime_Attack_01`

### Standard Keyframe Markers (CRITICAL)
Code NEVER hardcodes frame seconds for hitboxes or cancels. Every combat animation clip MUST author these Keyframe Markers in Roblox Animation Editor:

| Marker Name | Parameter (Optional) | Runtime Meaning |
|---|---|---|
| `Telegraph` | `"Red"` / `"Unblockable"` | Spawn danger indicator / audio warning before boss attack |
| `HitStart` | Hitbox group (e.g., `"Claw"`, `"Tail"`) | Open active hit detection window |
| `HitEnd` | Hitbox group | Close active hit detection window |
| `IFrameStart` | — | Player dodge invulnerability begins |
| `IFrameEnd` | — | Player dodge invulnerability ends |
| `ComboWindow` | — | Player may chain next attack in combo |
| `DodgeCancel` | — | Player may cancel recovery animation into dodge |
| `SuperArmorStart` / `SuperArmorEnd` | — | Open/close super-armor window (retained for future hyper-armor moves; Greatsword Tackle removed in `TASK-064`) |
| `ChargeFlash` | `"1"` / `"2"` / `"3"` | Sweet-spot charge stage flash VFX/SFX cue (before overcharge) |
| `MoveStart` / `MoveEnd` | — | Sync forward lunge / boss charge displacement with footwork |
| `Footstep` / `SFX` | Sound key | Trigger budgeted audio cue |

## 3. Pure-Data Mirror for Automated Testing
For every weapon move or boss attack, mirror its marker timestamps in `src/ReplicatedStorage/Shared/Config/` (e.g. `telegraphAt = 0.0, hitStart = 0.45, hitEnd = 0.65, recoveryEnd = 1.10`) so Lune simulation tests can verify dodge windows and DPS without Roblox Studio.

## 4. High-Volume 2D Images -> Sprite Atlases (`assets/atlases/`)
Any 2D image category that grows to dozens or hundreds of entries (item icons, monster icons, boss portraits, capture cage/companion icons, weapon icons) MUST NEVER be loaded as individual `rbxassetid://` images.

| Category | Cell Size | Grid (1024×1024) | Padding | Capacity / Page | Runtime Helper |
|---|---|---|---|---|---|
| `ItemIcons` | 64×64 | 16×16 | 2px | 256 | `ReplicatedStorage.Core.ItemIconUtil` |
| `MonsterIcons` | 128×128 | 8×8 | 4px | 64 | `ReplicatedStorage.Core.MonsterIconUtil` |
| Future categories (CaptureCages, Weapons, etc.) | Configured in `assets/atlases/atlas-config.json` | 1024×1024 | 2–4px | 16–256 | `AtlasUtil.createRegistry(Slots, Pages)` |

### Atlas Update Flow
1. Put `{Id}.png` in `assets/atlases/<Category>/source/` matching the `Id` column of its Excel sheet.
2. Run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -AtlasesOnly`.
3. Upload generated `assets/atlases/<Category>/pages/<Category>Atlas_<n>.png` to Roblox Studio.
4. Set the uploaded AssetId in `src/ReplicatedStorage/Core/Atlases/<Category>Pages.luau`.

## 5. Audio Assets -> Excel-Driven `SoundDataSheet.xlsx`
Audio AssetIds, volumes, pitch variance, cooldowns, voice caps, 3D roll-off, and fades are NEVER hardcoded in Luau scripts. All audio cues are authored in `src/ReplicatedStorage/Shared/Table/SoundDataSheet.xlsx` (schema in `docs/DATA_SCHEMA.md` Section 16).

### Sound Update Flow
1. Open `src/ReplicatedStorage/Shared/Table/SoundDataSheet.xlsx` in Excel.
2. Paste numeric Roblox audio IDs (e.g., `87929763070236`) or `rbxassetid://...` into the Text-formatted (`@`) `AssetId` column, and tune `Volume`, `PlaybackSpeedMin`/`Max`, `Cooldown`, `MaxConcurrent`, `Priority`, `FadeIn`/`FadeOut`, `MaxDuration`, or `Enabled`.
3. Run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` to regenerate `SoundDataSheet.txt`.
4. Blank `AssetId` cells remain silent whitebox-safe cues with zero console warnings.

---

## 6. Zone 1 (B1F) Production Asset Master Checklist (Parallel Art Track)

Because code runs whitebox-safe until real assets are dropped into `ServerStorage/Prefabs/` or registered in animation/VFX tables, art assets can be produced incrementally in parallel with Phase 1–3 coding. **Keep exact Prefab / Clip / VFX names below so swapping in real assets requires zero gameplay code rewrites.**

### 6.1 3D Models (`ServerStorage/Prefabs/` Folder Architecture)
> **Structured Drop Points (Developer-Managed in Studio)**:
> - `ServerStorage/Prefabs/Stage<N>/` — Per-stage monsters: `Boss`, `Normal1`, `Normal2`, `Normal3`, ... (e.g. `Stage1/Boss`, `Stage1/Normal1`).
> - `ServerStorage/Prefabs/UserWeapon/` — Player weapons (e.g. `UserWeapon/Weapon_Greatsword_01`, `Weapon_Hammer_01`, ...).
> - `ServerStorage/Prefabs/MonsterWeapon/` — Shared monster weapons usable by **any monster on any stage** (e.g. `MonsterWeapon/Sword1`).
> - Root `ServerStorage/Prefabs/` — Shared lobby/world prefabs (`PlayerPlotTemplate`, `TrainingDummy_Lv*`, `PenFence_Lv*`, `CaptureCage_G*`, `Prop_*`).
>
> On server boot, `Server.Core.PrefabRegistry` validates models against `Shared.Rules.PrefabContractRules`, strips any embedded `LuaSourceContainer` scripts, and mirrors `Stage<N>/`, `UserWeapon/`, `MonsterWeapon/`, and client-rendered root categories (`CaptureCage`) into `ReplicatedStorage/Prefabs/`.

| Category | Prefab Path Convention | Required Attachments / Attributes | Production Priority |
|---|---|---|---|
| **Player Weapons (`UserWeapon/`)** | `UserWeapon/Weapon_Greatsword_01`, `UserWeapon/Weapon_Hammer_01`, `UserWeapon/Weapon_DualBlades_01`, `UserWeapon/Weapon_Staff_01` *(matches `WeaponDataSheet.ModelAssetId`; auto-prefixed with `UserWeapon/`)* | `WeaponGrip`, `HitboxStart`, `HitboxEnd`, `VFX_Origin`, `TrailStart`/`TrailEnd` | High (Phase 4-A) |
| **Field Mob Weapons (`MonsterWeapon/`)** | `MonsterWeapon/Sword1`, `MonsterWeapon/Bow1`, `MonsterWeapon/Wand1`, ... *(shared across all stages; matches `MobWeaponDataSheet.PrefabName`, auto-prefixed with `MonsterWeapon/`)* | `MeshPart` or `Model` (`WeaponGrip` optional; else uses `.xlsx` `GripOffsetPos`/`GripOffsetRotDeg`) | High (Phase 4.7) |
| **Training Dummy** | `TrainingDummy_Lv1` .. `TrainingDummy_Lv10` | `HumanoidRootPart`, `VFX_Origin`, `UI_Overhead` | High (Phase 4-A) |
| **Pen Fence Tiers** | `PenFence_Lv1` .. `PenFence_Lv10` *(matches `FacilityUpgradeDataSheet.PenPrefabName` 1:1)* | `PrimaryPart` aligned to Plot `FenceMount` (`50×100` stud perimeter; open-top gate or `>= 20` stud clear arch) | High (Phase 4-A) |
| **Capture Cages (5 Grades)** | `CaptureCage_G1` .. `CaptureCage_G5` | `PrimaryPart`, `CarryGrip` (for overhead two-hand weld), `VFX_Origin`, `UI_Overhead` | High (Phase 4-A) |
| **Stage Field Mobs (`Stage<N>/`)** | `Stage1/Normal1`, `Stage1/Normal2`, `Stage1/Normal3`, ... *(if `Normal2`/`Normal3` is not yet placed in `StageN`, auto-falls back to `StageN/Normal1`)* | `HumanoidRootPart` (`PrimaryPart`), 15 R15 `Motor6D` limbs, `RightHand.RightGripAttachment`, `AnimationController(Animator)`, **NO `Humanoid`**, **NO `Script`** | High (Phase 4.7) |
| **Stage Boss (`Stage<N>/`)** | `Stage1/Boss`, `Stage2/Boss`, ... *(matches `MonsterDataSheet.PrefabName`)* | Skinned `MeshPart` (`PrimaryPart`, `-Z` forward), `HumanoidRigDescription`, `AnimationController(Animator)` (**NO `Humanoid`**), `Tail` part (`RigidConstraint` -> Hips Bone; only breakable part) | High (Phase 4.7) |
| **Zone 1 Map Landmarks** | `Prop_DungeonWarpGate`, `Prop_BossEntranceGate`, `Prop_BossArenaBarrier` | `SpawnAnchor` / `InteractAnchor` / `VFX_Origin` | Medium (Phase 4-B) |
| **Gymnimal Boss Workout Props** | `Prop_GymDumbbell` *(common props reusable across all floors; see `docs/BOSS_CUTSCENE_CONTI.md`)* | `PrimaryPart` + `GymPropGrip` Attachment (for hand mount); `CanCollide = false`, `Massless = true` | High (TASK-119 / Studio MCP) |

### 6.2.1 Common Gymnimal Boss Cutscene & Workout Animations (`ReplicatedStorage/Animations/Boss/`)
Shared R15 animation clips reusable across all `HumanoidRigDescription` / R15 bosses:
- `Boss_Gym_Idle_DumbbellCurl` — Smooth `2.4s` looped bicep curl idle (start/end pose matched to avoid hitching).
- `Boss_Gym_Idle_Squat` — Optional clip override. When empty, PenWorkoutDriver uses an articulated squat with hips, knees, feet and spine driven by the shared rep phase.
- `Boss_Gym_Intro_Flex` — `1.6s` arrogant double-bicep flex & roar for the Boss First Encounter Cutscene.
- `Boss_Gym_Defeat_FallBack` — `1.6s` comedic backward flip into a spread-eagle/starfish KO pose on the floor for the Boss Defeat Cutscene.

### 6.2 Animation Clips (`NoCapMoCap` / Roblox Animation Editor)
| Entity | Action Group | Exact Clip Names | Mandatory Keyframe Markers |
|---|---|---|---|
| **Player (Common)** | Locomotion & Dodge | `Player_Common_Idle`, `Player_Common_Run`, `Player_Common_Dodge` | `IFrameStart`, `IFrameEnd`, `Footstep` |
| **Player (CC / Hit)** | Hit Reaction & Down | `Player_Common_Hit`, `Player_Common_Launch`, `Player_Common_Knockdown`, `Player_Common_Getup` | `IFrameStart`/`IFrameEnd` on `Getup` |
| **Player (Carry Cage)** | Rigid Overhead Two-Hand Carry | `Player_CarryCage_Idle`, `Player_CarryCage_Walk` | `Footstep` (both arms extended straight overhead, torso/head locked upright with zero wobble; legs walk normally while upper body stays rigid; `CarriedCaptureCage` welded to `UpperTorso`) |
| **Player (Per Weapon)** | Combat & Dummy Auto | `Player_<Weapon>_Normal1..3`, `_Charge1..3` *(GS: hold-timed Charged/Strong/True Charged)*, `_Special`, `_Skill1`, `_Skill2`, `_DummyAuto` *(legacy `Player_Greatsword_Tackle_01` retained in `AnimationContractRules` catalog only; gameplay Tackle removed in `TASK-064`)* | `HitStart`, `HitEnd`, `ComboWindow`, `DodgeCancel`, `ChargeFlash`, `SuperArmorStart`/`End`, `MoveStart`/`End`, `SFX` |
| **Field Mobs (Shared R15)** | Field & Pen Roam | `Mob_R15_Idle`, `Mob_R15_Move`, `Mob_R15_Attack_Melee`, `Mob_R15_Attack_Ranged` *(plus optional per-mob `Mob_<Id>_*` overrides)* | Optional `HitStart`, `SFX` (timing driven by `MobWeaponDataSheet.HitTimingSec`) |
| **Field ranged weapons (TASK-349)** | ProteinWand and WristCrossbow use the PrimaryPart VFX_Origin attachment, with HitboxEnd fallback. | World3D FieldWandCast / FieldCrossbowFire / FieldKettleThrow on Spawn. | Local FieldWandHit / FieldCrossbowHit / FieldKettleHit on damage. Kettlebell landing remains spatial. |
| **ProteinWand (TASK-347)** | `Mob_R15_Attack_Ranged` | Studio fallback raises the wand then drives it down. | Align HitStart on the downstroke with Wand_Bolt HitTimingSec 0.60 / AttackDurationSec 0.80. Existing published or local clips take precedence over the fallback. |
| **Field weapon attacks (TASK-332)** | Standard Motor6D R15 only | `Mob_R15_Attack_` + Slam, Throw, Shoot, Thrust or Charge. Edit-mode sources in `ReplicatedStorage.LocalMonsterKFS` from `scripts/studio/build_field_attacks.luau`. Pending live publication. | Telegraph, HitStart + SFX, HitEnd. Source HitStart/duration (s) for sheet sync: Slam 0.46/0.90, Throw 0.60/1.10, Shoot 0.40/0.95, Thrust 0.43/0.84, Charge 0.60/1.24. |
| **Zone 1 Boss** | MH Action & Poses | `Boss_<Id>_Idle` *(hunched forward, head 3.5–6.5 studs)*, `_Walk`, `_Charge_01`, `_LeapSlam_01`, `_ClawSwipe_01`, `_TailSweep_01`, `_Roar_01`, `_HitFlinch`, `_PartBreak`, `_Stun_Enter`/`_Loop`/`_Exit` *(crouched groggy)*, `_Knockdown_Enter`/`_Loop`/`_Exit` *(flat on floor)*, `_Death` | `Telegraph`, `MoveStart`/`End`, `HitStart`, `HitEnd`, `SFX` |

### 6.3 VFX Prefabs (`ReplicatedStorage/Assets/VFX/`)
All VFX MUST respect `SettingsRules.reducedVfx` (reduce emitter rate/lifetime on Mobile / Reduced VFX mode) and clean up automatically via pooling or Debris.
- **Combat Hit / Impact & Tail Part Break**: `VFX_Hit_Normal`, `VFX_Hit_Crit`, `VFX_Hit_WeakPoint`, `VFX_Seal_TailShackle` (tail shackle ring + mist; `HeadCrown` and `BackChains` removed), `VFX_Boss_PartBreak` (shatter explosion on tail sever), `VFX_Weapon_Trail_<WeaponType>`, `VFX_Player_Hit`, `VFX_Player_LaunchDust`
- **Full-Charge Overdrive Body Aura (Character Torso/Root, driven by `WeaponDataSheet.FullChargeBuffVfx`)**: `VFX_Buff_Overdrive_Greatsword` (crimson/amber burning edge aura), `VFX_Buff_Overdrive_Hammer` (molten gold shockwave pulse aura), `VFX_Buff_Overdrive_DualBlades` (electric cyan/violet speed sparks aura), `VFX_Buff_Overdrive_Staff` (arcane amethyst/cyan rune ring aura) — auto-fallback to procedural body aura + `Highlight` rim when prefab is absent in whitebox mode
- **Boss Telegraphs**: `VFX_Telegraph_Circle`, `VFX_Telegraph_Cone`, `VFX_Telegraph_Line`
- **Object & World**: `VFX_Cage_Aura_G1..G5` (grade-colored smoke/aura venting through bars), `VFX_Cage_Open`, `VFX_Facility_Upgrade`, `VFX_Dummy_HitSpark`, `VFX_Warp_Portal`, `VFX_CarryCage_AutoReturn`

### 6.4 2D Icon Atlases (`assets/atlases/`)
Before Phase 5 Production UI Pass, populate source PNGs and run `scripts/sync-content.ps1 -AtlasesOnly`:
- `ItemIcons` (`64×64`): Materials, Currency, Consumables, Capture Cage icons.
- `MonsterIcons` (`128×128`): Zone 1 Field Mobs & Boss portraits (used in Pen roster, Boss entrance, Lobby broadcast).
- `EquipIcons` (`64×64`, add to `atlas-config.json` when art begins): Weapons, 8 Armor Parts, 5 Accessory types.


## Pen and tail sockets (TASK-155–160)

Keep the authored Tail socket at the rear of each rig and its Hips bone. ServerStorage.Prefabs.GymTails holds four reusable Model profiles. GymTailAssets supplies missing profiles at startup. The root sets the reference diameter and each segment shares the same Tail break. The severed pieces stay welded as one assembly. Run scripts/studio/build_gym_tails.luau in Edit mode to materialize missing templates after Rojo sync.

Use PlotGround.PenWorkout_Dumbbell1..4 on viewer-left and PenWorkout_Squat1..3 toward the cage side, in plot-local coordinates. Preserve the entrance, slots and these attachments when replacing the fence art. Paired props follow the same wrist and finger rig as the dungeon intro.
