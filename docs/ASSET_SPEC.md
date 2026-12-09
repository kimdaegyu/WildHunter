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
- **Boss Silhouette & Rig Standard**:
  - Bosses use a **hunched-forward bipedal monstrous beast** silhouette built on **R15 + attached Hitbox parts** (`CanCollide = false`, `CanQuery = true`) welded to R15 limbs/attachments.
- **Monster Hunter Weak Points & Breakable Parts**:
  - Tag part with Attribute `HitZone = "Weak" | "Normal" | "Armored"` and `HitZoneMult = number` (e.g., `1.5`, `1.0`, `0.6`).
  - For breakable parts (horn, tail, shell), add Attributes:
    - `BreakPartId = "Horn" | "Tail" | "Wing"`
    - `BreakThresholdRatio = 0.25` (fraction of boss max HP)

### 1.1 Lobby Player Plot Prefab (`PlayerPlotTemplate`)
- Author **one single master prefab** (`ServerStorage/Prefabs/PlayerPlotTemplate`) and clone it to all 12 radial slots using `ConstDataSheet` (`LobbyPlotCenterDist`, `LobbyPlotSideLength`, `LobbyPlotDummyOffset`).
- Prefab local front (`-Z` LookVector) faces the Pen gate; when placed at radial angle `θ`, both the Plot and its Training Dummy face `(0, 0)`.
- Compose the template from modular Tripo 3D props (fence section, arch gate, banner lantern, capture cage pad, straw Training Dummy) with Attachments (`EggSlot_1..4` — retained internal slot names for Capture Cages, `DummyAnchor`, `OwnerSign`, `PenBoundsMin`, `PenBoundsMax`).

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
