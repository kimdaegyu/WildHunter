# WildHunter Asset Pipeline Contract (Tripo 3D + NoCapMoCap)

This contract bridges external 3D/animation tools (**Tripo**, **NoCapMoCap**) and Luau code so Cursor never has to guess rig structure or animation timings.

## 1. Tripo 3D Models (`assets/tripo/` -> Roblox Studio Prefabs)

### Polycount & LOD Budgets
| Asset Type | Target Triangles | Texture Resolution | Collision |
|---|---|---|---|
| Field Normal Mob | 1,500 – 4,000 | 512×512 | Single simplified hitbox capsule/box (`CanCollide = false` on mesh parts) |
| Boss Monster | 8,000 – 18,000 | 1024×1024 | Root collider + per-part `CanQuery = true` hitboxes |
| Weapon / Capture Cage / Companion | 800 – 3,000 | 512×512 | Non-colliding visual mesh |

### Standard Model Hierarchy & Attachments
Every combat-capable Model MUST follow:
- `Model.PrimaryPart = HumanoidRootPart` (anchored=false, transparent=1, sized to logical footprint).
- Required `Attachment` names (placed under root or relevant bone/part):
  - `WeaponGrip` — weapon attachment point in hand (active combat / Lobby PVP On).
  - `WeaponSheath` — weapon attachment point on character back (Lobby PVP Off).
  - `HitboxStart` / `HitboxEnd` — raycast/swept-hitbox endpoints on weapons or claws/tails.
  - `VFX_Origin` — default impact/breath/aura origin.
  - `UI_Overhead` — health bar / boss title anchor.
- **Boss Silhouette, Rig & Ground-Strike Height Standard (R15 Head-Sniping)**:
  - Bosses use a **hunched-forward bipedal monstrous beast** silhouette (gorilla / werewolf / fanged-beast posture) built on **R15 + attached Hitbox parts** (`CanCollide = false`, `CanQuery = true`) welded to R15 limbs/attachments.
  - **R15 Ground Head-Reach Rule**: In neutral `Idle`, `Walk`, and post-attack recovery poses, the upper spine leans forward so the **`Head` / `Horn` weak-point hitbox stays forward at `3.5–6.5` studs above ground** — allowing grounded Roblox R15 hunters to strike the head reliably with a Greatsword without jumping.
  - **Distinct Grounded Poses (`Stun` vs `Knockdown`)**:
    - **`Stun` Pose (`_Stun_Enter` -> `_Stun_Loop` -> `_Stun_Exit`)**: Crouched/reeling groggy stance on feet/knuckles with the head hanging low (`2.5–4.0` studs) swaying dizzily (prime head-snipe window).
    - **`Knockdown` Pose (`_Knockdown_Enter` -> `_Knockdown_Loop` -> `_Knockdown_Exit`)**: Toppled **flat onto its side on the floor** thrashing/struggling (`1.5–3.5` studs), exposing Head, Horns, Torso, and Tail at ground level (clearly distinct from `Stun`).
    - Welded part hitboxes (`Head`, `Horn`, `Tail`, `Arm`) follow their parent R15 bones automatically so hitboxes match the live pose during charges, stuns, and floor knockdowns.
- **Monster Hunter Weak Points & Breakable Parts**:
  - Tag part with Attribute `HitZone = "Weak" | "Normal" | "Armored"` and `HitZoneMult = number` (e.g., `1.5`, `1.0`, `0.6`).
  - For breakable parts (horn, tail, shell), add Attributes:
    - `BreakPartId = "Horn" | "Tail" | "Wing"`
    - `BreakThresholdRatio = 0.25` (fraction of boss max HP)

### 1.1 Lobby Player Plot Prefab (`PlayerPlotTemplate`)
- Author **one single master prefab** (`ServerStorage/Prefabs/PlayerPlotTemplate`) and clone it to all 12 radial slots using `ConstDataSheet` (`LobbyPlotCenterDist`, `LobbyPlotSideLength`, `LobbyPlotDummyOffset`).
- Prefab local front (`-Z` LookVector) faces the Pen gate; when placed at radial angle `θ`, both the Plot and its Training Dummy face `(0, 0)`.
- Compose the template from modular Tripo 3D props (fence section, arch gate, banner lantern, capture cage pad, straw Training Dummy) with Attachments (`EggSlot_1..4` — retained internal slot names for Capture Cages, `DummyAnchor`, `OwnerSign`, `PenBoundsMin`, `PenBoundsMax`).
- **Floating Owner Avatar Portrait (`OwnerAvatarAnchor` / `OwnerAvatarBillboard`)**: Mount a stud-scaled `BillboardGui` (`UDim2.fromScale(8.5, 10.5)`) high above the Pen center (`Y = 16` studs) showing the owner's circular Roblox avatar headshot (`rbxthumb://type=AvatarHeadShot&id=<userId>&w=180&h=180` inside a circular bordered frame) and `DisplayName` beneath, visible across the 1F Lobby (hidden when plot is unowned).
- **Interactive 3D Upgrade Signboards (`PenUpgradeSign`, `DummyUpgradeSign`)**:
  - `PenUpgradeSign`: Mounted on `FenceFrontLeft` facing `-Z` (outward toward plaza), adorned client-side in `PlayerGui` with a clickable Style-1 `SurfaceGui` button (`UpgradePen`).
  - `DummyUpgradeSign`: Freestanding post & board beside `TrainingDummy` at local `-X` (`6.8` studs away, outside the 5-stud auto-train ring and opposite the `+X` Space-exit lane), facing `-Z`, adorned client-side in `PlayerGui` with a clickable Style-1 `SurfaceGui` button (`UpgradeDummy`).
- **Pen Level Architectural Tiers (`ServerStorage/Prefabs/PenFence_Lv<1..5>`)**: Swapped cleanly onto the Plot's `FenceMount` anchor as `penLevel` crosses tier thresholds defined in `FacilityUpgradeDataSheet.PenPrefabName` (e.g., `Lv1` Timber Stakes -> `Lv2` Reinforced Wood -> `Lv3` Forged Iron -> `Lv4` Beast Bone Palisade -> `Lv5` Sovereign Rune Citadel).
- **Training Dummy (`ServerStorage/Prefabs/TrainingDummy_Lv<1..5>`)**: Mounted at `DummyAnchor`, facing `(0, 0)`, with a visible ground ring (`radius = DummyAutoRadiusStuds = 5` studs) indicating the auto-training trigger zone and a clear right-side exit clearance (`+X * 5` studs relative to Dummy CFrame).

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
| `SuperArmorStart` / `SuperArmorEnd` | — | Open/close super-armor window (e.g., Greatsword Shoulder Tackle) |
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

### 6.1 3D Models (`ServerStorage/Prefabs/`)
> **Single Drop Point**: Drop ALL Tripo 3D `.rbxm` models into `ServerStorage/Prefabs/`. On server boot, `Server.Core.PrefabRegistry` validates each model against `Shared.Rules.PrefabContractRules` (logging missing Attachments/Attributes in Output) and automatically mirrors client-rendered categories (`FieldMob`, `CaptureCage`, `Weapon`, `Boss`) into `ReplicatedStorage/Prefabs/` for `FieldMobController` and `PenWorldController`.

| Category | Prefab Name Convention | Required Attachments / Attributes | Production Priority |
|---|---|---|---|
| **Player Weapons (4)** | `Weapon_Greatsword_01`, `Weapon_Hammer_01`, `Weapon_DualBlades_01`, `Weapon_Staff_01` *(matches `WeaponDataSheet.ModelAssetId`)* | `WeaponGrip`, `HitboxStart`, `HitboxEnd`, `VFX_Origin`, `TrailStart`/`TrailEnd` | High (Phase 4-A) |
| **Training Dummy** | `TrainingDummy_Lv1` .. `TrainingDummy_Lv5` | `HumanoidRootPart`, `VFX_Origin`, `UI_Overhead` | High (Phase 4-A) |
| **Pen Fence Tiers** | `PenFence_Lv1` .. `PenFence_Lv5` *(matches `FacilityUpgradeDataSheet.PenPrefabName`)* | `PrimaryPart` aligned to Plot `FenceMount` (44×44 stud perimeter) | High (Phase 4-A) |
| **Capture Cages (5 Grades)** | `CaptureCage_G1` .. `CaptureCage_G5` | `PrimaryPart`, `CarryGrip` (for overhead two-hand weld), `VFX_Origin`, `UI_Overhead` | High (Phase 4-A) |
| **Zone 1 Field Mobs (3)** | `Mob_MossSlime`, `Mob_FangBoar`, `Mob_CaveStalker` *(matches `MonsterDataSheet.PrefabName`)* | `HumanoidRootPart`, `VFX_Origin`, `UI_Overhead` | High (Phase 4-B) |
| **Zone 1 Boss + Parts** | `Boss_AshWyvern` *(matches `MonsterDataSheet.PrefabName`; R15 + attached breakable parts)* | `HumanoidRootPart`, `VFX_Origin`, `UI_Overhead`, BreakPart Attributes (`HitZone`, `HitZoneMult`, `BreakPartId`, `BreakThresholdRatio`) | High (Phase 4-B) |
| **Zone 1 Map Landmarks** | `Prop_DungeonWarpGate`, `Prop_BossEntranceGate`, `Prop_BossArenaBarrier` | `SpawnAnchor` / `InteractAnchor` / `VFX_Origin` | Medium (Phase 4-B) |

### 6.2 Animation Clips (`NoCapMoCap` / Roblox Animation Editor)
| Entity | Action Group | Exact Clip Names | Mandatory Keyframe Markers |
|---|---|---|---|
| **Player (Common)** | Locomotion & Dodge | `Player_Common_Idle`, `Player_Common_Run`, `Player_Common_Dodge` | `IFrameStart`, `IFrameEnd`, `Footstep` |
| **Player (CC / Hit)** | Hit Reaction & Down | `Player_Common_Hit`, `Player_Common_Launch`, `Player_Common_Knockdown`, `Player_Common_Getup` | `IFrameStart`/`IFrameEnd` on `Getup` |
| **Player (Carry Cage)** | Overhead Two-Hand Carry | `Player_CarryCage_Idle`, `Player_CarryCage_Walk` | `Footstep` (arms raised holding `CaptureCage.CarryGrip` above head) |
| **Player (Per Weapon)** | Combat & Dummy Auto | `Player_<Weapon>_Normal1..3`, `_Charge1..3` *(GS: Charged/Strong/True Charged)*, `_Tackle` *(GS Shoulder Bash)*, `_Special`, `_Skill1`, `_Skill2`, `_DummyAuto` | `HitStart`, `HitEnd`, `ComboWindow`, `DodgeCancel`, `ChargeFlash`, `SuperArmorStart`/`End`, `MoveStart`/`End`, `SFX` |
| **Field Mobs** | Field & Pen Roam | `Mob_<Id>_Idle`, `_Walk` *(also used for Pen roaming)*, `_Attack_01`, `_Hit`, `_Launch`, `_Knockdown`, `_Death` | `Telegraph`, `HitStart`, `HitEnd`, `SFX` |
| **Zone 1 Boss** | MH Action & Poses | `Boss_<Id>_Idle` *(hunched forward, head 3.5–6.5 studs)*, `_Walk`, `_Charge_01`, `_LeapSlam_01`, `_ClawSwipe_01`, `_TailSweep_01`, `_Roar_01`, `_HitFlinch`, `_PartBreak`, `_Stun_Enter`/`_Loop`/`_Exit` *(crouched groggy)*, `_Knockdown_Enter`/`_Loop`/`_Exit` *(flat on floor)*, `_Death` | `Telegraph`, `MoveStart`/`End`, `HitStart`, `HitEnd`, `SFX` |

### 6.3 VFX Prefabs (`ReplicatedStorage/Assets/VFX/`)
All VFX MUST respect `SettingsRules.reducedVfx` (reduce emitter rate/lifetime on Mobile / Reduced VFX mode) and clean up automatically via pooling or Debris.
- **Combat Hit / Impact**: `VFX_Hit_Normal`, `VFX_Hit_Crit`, `VFX_Hit_WeakPoint`, `VFX_Boss_PartBreak`, `VFX_Weapon_Trail_<WeaponType>`, `VFX_Player_Hit`, `VFX_Player_LaunchDust`
- **Boss Telegraphs**: `VFX_Telegraph_Circle`, `VFX_Telegraph_Cone`, `VFX_Telegraph_Line`
- **Object & World**: `VFX_Cage_Aura_G1..G5` (grade-colored smoke/aura venting through bars), `VFX_Cage_Open`, `VFX_Facility_Upgrade`, `VFX_Dummy_HitSpark`, `VFX_Warp_Portal`, `VFX_CarryCage_AutoReturn`

### 6.4 2D Icon Atlases (`assets/atlases/`)
Before Phase 5 Production UI Pass, populate source PNGs and run `scripts/sync-content.ps1 -AtlasesOnly`:
- `ItemIcons` (`64×64`): Materials, Currency, Consumables, Capture Cage icons.
- `MonsterIcons` (`128×128`): Zone 1 Field Mobs & Boss portraits (used in Pen roster, Boss entrance, Lobby broadcast).
- `EquipIcons` (`64×64`, add to `atlas-config.json` when art begins): Weapons, 8 Armor Parts, 5 Accessory types.
