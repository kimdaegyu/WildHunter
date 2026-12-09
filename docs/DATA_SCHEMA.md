# WildHunter — Excel Data Sheet Schema (`DATA_SCHEMA.md`)

All gameplay balance and content tables live in `src/ReplicatedStorage/Shared/Table/*.xlsx`.
After editing any `.xlsx` file, run:

```powershell
powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1
```

## Global Sheet Conventions
1. **Worksheet**: Always use the **first worksheet**; Row 1 = unique non-empty column headers.
2. **Primary Key**: Positive integer `Id` column (unique, ascending) whenever referenced by atlases or foreign keys.
3. **Localization Columns**: Name any localization key column with the `Key` suffix (`NameKey`, `DescKey`, `TitleKey`) so `scripts/sync_localization.py` auto-discovers missing keys into `src/localization/WildHunter.csv`. *(Exception: `SoundKey` in `SoundDataSheet.xlsx` is an internal audio cue ID, explicitly excluded via `NON_LOCALIZATION_KEY_COLUMNS` in `scripts/sync_localization.py`.)*
4. **Big Numbers**: Store numeric values as standard Excel numbers (or scientific notation like `1e18`); `sync_tables.py` serializes them cleanly into UTF-8 `.txt` StringValues.
5. **List Fields**: Use semicolon-delimited strings for compact lists (e.g. `101:5;102:2` for `ItemId:Count` recipes) and parse them in pure Luau loaders under `src/ReplicatedStorage/Shared/Config/`.

---

## Sheet Catalog (17 Core Tables)

### 0. `GradeDataSheet.xlsx` (Unified 5-Grade Master)
Shared by **Tamed Pen Beasts**, **Capture Cages**, **Weapons**, **Armor (8 Parts)**, and **Accessories (5 Slots)**.

| Column | Type | Example | Notes |
|---|---|---|---|
| `Id` | int (PK) | `1` .. `5` | `1=Common`, `2=Rare`, `3=Epic`, `4=Legendary`, `5=Mythic` |
| `Code` | string | `Mythic` | Stable internal code |
| `NameKey` | locKey | `Grade.Mythic.Name` | Localization key (`en-us` + `ko`) |
| `ColorHex` | string | `#FF3B5C` | UI frame / aura tint |
| `PenGoldMult` | number | `12.0` | Multiplier on tamed beast `PenGoldPerSec` in Pen |
| `EquipStatMult` | number | `2.5` | Multiplier on Weapon / Armor / Accessory stats |
| `DefaultRollWeight` | number | `1` | Fallback probability weight when a sheet omits custom grade weights |

---

### 1. `ConstDataSheet.xlsx` (Global Tuning Constants)
| Column | Type | Example | Notes |
|---|---|---|---|
| `Key` | string | `LobbyMaxPlayers` | Unique constant key |
| `Value` | string/number | `12` | Parsed by typed getter |
| `Type` | enum | `number` / `string` / `boolean` | Validation type |
| `Desc` | string | `Max players in 1F Lobby` | Designer note |

*Initial required keys*: `LobbyMaxPlayers=12`, `LobbyPlotCenterDist=130`, `LobbyPlotSideLength=44`, `LobbyPlotDummyOffset=28`, `DungeonMaxPlayers=4`, `DungeonSizeStuds=500`, `DungeonFloorCount=15`, `HpScaleDownDelaySec=10`, `OfflineGoldCapHours=12`, `BigNumberMaxCap=1e250`, `InputBufferWindowSec=0.2`, `SoftAimMaxAngleDeg=30`, `SoftAimMaxDist=18`, `BaseCritMultiplier=1.5`, `BaseDodgeCooldownSec=1.2`, `DodgeIFrameStartSec=0.05`, `DodgeIFrameEndSec=0.32`, `DodgeDurationSec=0.45`, `DodgeMoveDist=11`.

---

### 2. `ItemDataSheet.xlsx` *(Seeded — Atlas: `ItemIcons`)*
| Column | Type | Example | Notes |
|---|---|---|---|
| `Id` | int (PK) | `1` | Maps 1:1 to `assets/atlases/ItemIcons/source/{Id}.png` |
| `Code` | string | `GOLD` | Stable internal code |
| `NameKey` | locKey | `Item.Gold.Name` | Auto-synced to `WildHunter.csv` |
| `DescKey` | locKey | `Item.Gold.Desc` | Optional description key |
| `Category` | enum | `Currency` / `Material` / `Egg` / `Consumable` | Inventory tab (`Egg` = Capture Cage internal category) |
| `GradeId` | int (FK) | `1` .. `5` | Links to `GradeDataSheet.Id` |

---

### 3. `WeaponDataSheet.xlsx`
| Column | Type | Example | Notes |
|---|---|---|---|
| `Id` | int (PK) | `1001` | Weapon ID |
| `WeaponType` | enum | `Greatsword` / `Hammer` / `DualBlades` / `Staff` | Determines mastery pool & move set |
| `NameKey` | locKey | `Weapon.IronGreatsword.Name` | Localization key |
| `Tier` | int | `1` | Progression tier |
| `CraftGradeWeights` | list | `1:50;2:30;3:14;4:5;5:1` | `GradeId:Weight` rolled on craft (blank -> fallback to `GradeDataSheet.DefaultRollWeight`) |
| `BaseDamage` | number | `45` | Base weapon attack (multiplied by rolled `Grade.EquipStatMult`) |
| `BaseCriRate` | number | `0.08` | Base crit rate (`0.0`–`1.0`) |
| `GaugeMax` | number | `100` | Combat Gauge cap |
| `CraftHunterLv` | int | `1` | Required Hunter Level |
| `CraftGold` | number | `500` | Gold cost |
| `CraftMats` | list | `101:5;102:2` | `ItemId:Count` semicolon list |
| `ModelAssetId` | string | `Weapon_Greatsword_01` | Prefab name in `ServerStorage.Prefabs` |

---

### 4. `WeaponMoveDataSheet.xlsx` (Combos, Charges, Special & Skills)
| Column | Type | Example | Notes |
|---|---|---|---|
| `Id` | int (PK) | `10101` | Move ID |
| `WeaponType` | enum | `Greatsword` | Weapon class |
| `MoveSlot` | enum | `Normal1` / `Normal2` / `Normal3` / `Charge1` / `Charge2` / `Special` / `Skill1` / `Skill2` | Action binding |
| `MotionValue` | number | `1.35` | Damage multiplier |
| `StunDamage` | number | `15` | Flat/scaled Stun accumulation |
| `KnockdownDamage` | number | `20` | Knockdown accumulation |
| `PartBreakMult` | number | `1.2` | Multiplier to PartBreakDamage |
| `GaugeDelta` | number | `12` / `-100` | `+` builds Combat Gauge, `-` consumes |
| `ChargeSec` | number | `0.8` | `0` for non-charge moves |
| `CooldownSec` | number | `6.0` | Cooldown for Skill1/Skill2 |
| `AttackMoveDist` | number | `6.5` | Studs moved forward during swing (Attack Movement) |
| `HitStartSec` | number | `0.25` | Pure-data mirror of `HitStart` Keyframe Marker |
| `HitEndSec` | number | `0.42` | Mirror of `HitEnd` |
| `ComboWindowSec` | number | `0.48` | Mirror of `ComboWindow` |
| `DodgeCancelSec` | number | `0.55` | Mirror of `DodgeCancel` |
| `RecoveryEndSec` | number | `0.78` | Full recovery duration |
| `AnimClipName` | string | `Player_Greatsword_Attack_01` | Matches `docs/ASSET_SPEC.md` |

---

### 5. `SkillTreeDataSheet.xlsx`
| Column | Type | Example | Notes |
|---|---|---|---|
| `Id` | int (PK) | `1` | Node ID |
| `WeaponType` | enum | `All` / `Greatsword` / `Hammer` / `DualBlades` / `Staff` | Scope |
| `NameKey` | locKey | `SkillTree.QuickCharge.Name` | Localization key |
| `StatType` | enum | `AttackSpeedPct` / `ChargeTimeReducePct` / `DamagePct` / `DodgeCooldownReducePct` / `CriRateAdd` / `GaugeGainPct` | Modifier target |
| `ValuePerRank` | number | `0.05` | Effect per rank |
| `MaxRank` | int | `5` | Max node rank |
| `PrereqNodeId` | int | `0` | `0` = root node |
| `CostType` | enum | `Gold` / `SkillPoint` | Upgrade currency |
| `BaseCost` | number | `1000` | Rank 1 cost |
| `CostGrowth` | number | `2.5` | Cost multiplier per rank |

---

### 6. `ArmorPartDataSheet.xlsx` (8 Parts)
| Column | Type | Example | Notes |
|---|---|---|---|
| `Id` | int (PK) | `2001` | Part ID |
| `Slot` | enum | `Head` / `Torso` / `Shoulder` / `Hands` / `UpperArm` / `LowerArm` / `Legs` / `Feet` | Exact 8 armor parts |
| `SetId` | int (FK) | `1` | Links to `ArmorSetDataSheet.Id` |
| `NameKey` | locKey | `Armor.BoneHead.Name` | Localization key |
| `UnlockHunterLv` | int | `3` | Hunter Level required to craft |
| `CraftGradeWeights` | list | `1:50;2:30;3:14;4:5;5:1` | `GradeId:Weight` rolled on craft (blank -> fallback to `GradeDataSheet.DefaultRollWeight`) |
| `BonusHP` | number | `120` | Base HP (multiplied by rolled `Grade.EquipStatMult`) |
| `BonusDamage` | number | `15` | Flat Damage |
| `BonusCriRate` | number | `0.01` | Bonus Crit Rate |
| `CraftGold` | number | `800` | Gold cost |
| `CraftMats` | list | `101:4;105:1` | `ItemId:Count` |

---

### 7. `ArmorSetDataSheet.xlsx` (2-Set & 4-Set Bonuses)
| Column | Type | Example | Notes |
|---|---|---|---|
| `Id` | int (PK) | `1` | Set ID |
| `NameKey` | locKey | `ArmorSet.BoneHunter.Name` | Localization key |
| `Set2Stat` | enum | `DamagePct` / `HPPct` / `CriRateAdd` / `PartBreakPct` / `StunPct` | 2-piece bonus stat |
| `Set2Value` | number | `0.15` | 2-piece bonus magnitude |
| `Set4Stat` | enum | `DamagePct` / `DodgeCooldownReducePct` / `CritDamageAdd` | 4-piece bonus stat |
| `Set4Value` | number | `0.35` | 4-piece bonus magnitude |

---

### 8. `AccessoryDataSheet.xlsx` (5 Boss-Drop Slots)
| Column | Type | Example | Notes |
|---|---|---|---|
| `Id` | int (PK) | `3001` | Accessory template ID |
| `Slot` | enum | `Ring` / `Earring` / `Necklace` | `Ring` fits `RingL`/`RingR`; `Earring` fits `EarringL`/`EarringR` |
| `NameKey` | locKey | `Acc.WyvernRing.Name` | Localization key |
| `GradeWeights` | list | `1:45;2:30;3:15;4:8;5:2` | `GradeId:Weight` rolled on Boss kill (`GradeDataSheet.Id`) |
| `SourceBossId` | int (FK) | `101` | Links to `MonsterDataSheet.Id` |
| `DropWeight` | number | `25` | Relative drop weight among boss's accessory pool |
| `DamageMin` | number | `20` | Base rolled Damage min (scaled by rolled `Grade.EquipStatMult`) |
| `DamageMax` | number | `35` | Rolled Damage max |
| `HPMin` | number | `80` | Rolled HP min |
| `HPMax` | number | `150` | Rolled HP max |
| `CriRateMin` | number | `0.02` | Rolled CriRate min |
| `CriRateMax` | number | `0.05` | Rolled CriRate max |

---

### 9. `MonsterDataSheet.xlsx` *(Atlas: `MonsterIcons`)*
| Column | Type | Example | Notes |
|---|---|---|---|
| `Id` | int (PK) | `1` | Maps 1:1 to `assets/atlases/MonsterIcons/source/{Id}.png` |
| `NameKey` | locKey | `Monster.AshFang.Name` | Localization key |
| `IsBoss` | bool | `FALSE` / `TRUE` | Field mob vs Boss |
| `BaseHP` | number | `500` | 1-player base HP |
| `BaseDamage` | number | `18` | Base attack damage |
| `HunterExp` | number | `25` | EXP awarded on kill |
| `StunThreshold` | number | `120` | `0` if immune (bosses > 0) |
| `KnockdownThreshold` | number | `180` | Knockdown accumulation threshold |
| `PenGoldPerSec` | number | `15` | Passive Gold/sec when tamed & placed in Pen |
| `EggDropId` | int (FK) | `501` | Optional Capture Cage `EggDataSheet.Id` |
| `EggDropChance` | number | `0.08` | Capture Cage drop probability (`0.0`–`1.0`) |
| `MatDrops` | list | `101:1-2:0.8;102:1:0.25` | `ItemId:Min-Max:Chance` |
| `PrefabName` | string | `Boss_AshWyvern` | Prefab in `ServerStorage.Prefabs` |

---

### 10. `BossPartDataSheet.xlsx` (Breakable Boss Parts)
| Column | Type | Example | Notes |
|---|---|---|---|
| `Id` | int (PK) | `1` | Row ID |
| `MonsterId` | int (FK) | `101` | Boss `MonsterDataSheet.Id` |
| `BreakPartId` | string | `Horn` / `Tail` / `ClawL` | Matches Model Attribute `BreakPartId` (`docs/ASSET_SPEC.md`) |
| `HitZone` | enum | `Weak` / `Normal` / `Armored` | Hit feedback category |
| `HitZoneMult` | number | `1.5` | Damage multiplier |
| `BreakThresholdRatio` | number | `0.25` | Fraction of Boss BaseHP to break |
| `BreakRewardItemId` | int (FK) | `105` | Guaranteed bonus drop on break |
| `BreakRewardCount` | int | `1` | Drop count |

---

### 11. `BossPatternDataSheet.xlsx` (Boss Action FSM Timelines)
| Column | Type | Example | Notes |
|---|---|---|---|
| `Id` | int (PK) | `1` | Pattern ID |
| `MonsterId` | int (FK) | `101` | Boss ID |
| `PatternCode` | string | `TailSweep` | Pattern identifier |
| `Weight` | number | `30` | Selection weight |
| `MinRange` | number | `0` | Activation min distance (studs) |
| `MaxRange` | number | `22` | Activation max distance |
| `TelegraphSec` | number | `0.65` | Warning window (>= 0.45s for heavy attacks) |
| `HitStartSec` | number | `0.65` | Active hitbox start |
| `HitEndSec` | number | `0.90` | Active hitbox end |
| `RecoveryEndSec` | number | `1.55` | Total clip duration |
| `DamageMult` | number | `1.8` | Multiplies Boss `BaseDamage` |
| `TargetThreatWeight` | number | `1.5` | Weight for recent-damage threat in Weighted Random Target Selection |
| `TargetDistWeight` | number | `1.0` | Weight for proximity in Weighted Random Target Selection |
| `AnimClipName` | string | `Boss_AshWyvern_TailSweep_01` | Matches `docs/ASSET_SPEC.md` |

---

### 12. `DungeonDataSheet.xlsx` (Vertical B1F–B15F)
| Column | Type | Example | Notes |
|---|---|---|---|
| `Floor` | int (PK) | `1` .. `15` | `1` = B1F, ..., `15` = B15F |
| `NameKey` | locKey | `Dungeon.Floor1.Name` | Localization key |
| `UnlockHunterLv` | int | `1` | Required Hunter Level |
| `OriginY` | number | `-500` | Vertical Y origin (`-500 * Floor`, 500-stud spacing) |
| `MaxPlayers` | int | `4` | Max concurrent players |
| `MobPool` | list | `1:10;2:6` | `MonsterId:Count` active field mobs |
| `MobRespawnSec` | number | `5` | Field mob respawn delay |
| `BossMonsterId` | int (FK) | `101` | Floor Boss `MonsterDataSheet.Id` |
| `BossRespawnSec` | number | `30` | Boss respawn delay after kill |
| `HpMult2P` | number | `1.7` | HP multiplier at 2 players |
| `HpMult3P` | number | `2.4` | HP multiplier at 3 players |
| `HpMult4P` | number | `3.2` | HP multiplier at 4 players |

---

### 13. `EggDataSheet.xlsx` *(Capture Cages — Internal Table Name Retained for v2 Save Compatibility)*
| Column | Type | Example | Notes |
|---|---|---|---|
| `Id` | int (PK) | `501` | Capture Cage ID (matches `ItemDataSheet.Id` if shown as item) |
| `NameKey` | locKey | `Egg.ForestEgg.Name` | Localization key (player-facing copy: tiered Capture Cage names) |
| `GradeId` | int (FK) | `1` .. `5` | Capture Cage material & aura tier (`1=Wood`, `2=Iron`, `3=Heavy Iron`, `4=Beast Bone & Rune`, `5=Sovereign Bone & Rune`) |
| `HatchSeconds` | number | `30` | Base taming timer in Pen before cage can be opened |
| `MonsterWeights` | list | `1:70;2:25;3:5` | `MonsterId:Weight` weighted capture/tame table |
| `MonsterGradeWeights` | list | `1:60;2:25;3:10;4:4;5:1` | `GradeId:Weight` rolled for the tamed beast's 5-Grade rating |

---

### 14. `FacilityUpgradeDataSheet.xlsx` (Pen & Training Dummy)
| Column | Type | Example | Notes |
|---|---|---|---|
| `FacilityType` | enum | `Pen` / `Dummy` | Composite PK with `Level` |
| `Level` | int | `1` .. `100` | Upgrade level |
| `UpgradeGoldCost` | number | `100` | Gold cost (scales up to `1e200` curve) |
| `PenSlots` | int | `4` | Max deployed monsters (`Pen` only) |
| `PenGoldMult` | number | `1.25` | Gold production multiplier (`Pen` only) |
| `PenHatchSpeedMult` | number | `1.10` | Capture Cage tame speed multiplier (`Pen` only) |
| `DummyMasteryPerHit` | number | `1.5` | Weapon Mastery gained per dummy hit (`Dummy` only) |

---

### 15. `HunterLevelDataSheet.xlsx`
| Column | Type | Example | Notes |
|---|---|---|---|
| `Level` | int (PK) | `1` .. `100` | Hunter Level |
| `RequiredExp` | number | `100` | EXP needed for next level |
| `BaseHP` | number | `200` | Hunter base HP |
| `BaseDamage` | number | `10` | Hunter base Damage |
| `SkillPointsReward` | int | `1` | Skill Tree points granted on level up |

---

### 16. `SoundDataSheet.xlsx` (BGM, Combat, UI & System Audio SSOT)
Single Source of Truth for all client audio cues (ported & streamlined from `D:\KDefenceSimulator\src\ReplicatedStorage\Shared\Table\SoundDataSheet.xlsx`). Edit `AssetId`, volume, pitch range, cooldown, voice caps, 3D roll-off, fades, or `Enabled` directly in Excel and run `scripts/sync-content.ps1 -TablesOnly` — never hardcode audio AssetIds in Luau code.

| Column | Type | Example | Notes |
|---|---|---|---|
| `Id` | int (PK) | `10` | Positive unique integer; passed to `SoundVoiceBudget` as `RowId` |
| `SoundKey` | string (Unique) | `HitLight` | Cue identifier used by `SoundManager.playCue` / `playBgm` (excluded from localization key scan) |
| `Category` | enum | `BGM` / `UI` / `Combat` / `System` | Routes volume to `bgmVolume` (`BGM`) or `sfxVolume` (`UI`/`Combat`/`System`) and matching `SoundGroup` |
| `SpatialMode` | enum | `Global2D` / `World3D` | `Global2D` plays flat in `SoundService`; `World3D` plays at world `position` (falls back to 2D if `position` omitted) |
| `AssetId` | string (Text `@`) | `87929763070236` | Plain digits or `rbxassetid://...` (auto-normalized by `SoundTableLoader`). Blank / `0` = silent whitebox (no warnings). Keep Excel cell formatted as Text (`@`) to avoid scientific notation |
| `Volume` | number | `0.65` | Base volume (`0.0`–`1.0`), multiplied by Settings `sfxVolume`/`bgmVolume` and optional caller `volumeMult` |
| `PlaybackSpeedMin` | number | `0.94` | Min playback speed/pitch (`> 0`, `<= PlaybackSpeedMax`) |
| `PlaybackSpeedMax` | number | `1.06` | Max playback speed/pitch (randomized per play when `Min < Max`) |
| `Looped` | flag (`0`/`1`) | `0` / `1` | `1` for looping tracks (`BGM`), `0` for one-shot SFX |
| `Cooldown` | number | `0.05` | Minimum interval in seconds between triggers of this row (`>= 0`) |
| `MaxConcurrent` | int | `3` | Per-row concurrent voice cap (`>= 1`) enforced by `SoundVoiceBudget` |
| `Priority` | int | `0` .. `100` | Voice-stealing priority (`100` = highest; steals lower-priority or older voices when full) |
| `RollOffMinDistance` | number | `10` | 3D min roll-off studs (`0` required for `Global2D`; `> 0` for `World3D`) |
| `RollOffMaxDistance` | number | `90` | 3D max roll-off studs (`0` required for `Global2D`; `> RollOffMinDistance` for `World3D`) |
| `FadeIn` | number | `1.2` | Fade-in duration in seconds (`>= 0`; used for BGM crossfade & smooth starts) |
| `FadeOut` | number | `0.08` | Fade-out duration in seconds (`>= 0`; used at `MaxDuration` cutoff & `stopBgm`) |
| `MaxDuration` | number | `1.5` | Hard cutoff in seconds (`0` = full clip/looped `BGM`; `> 0` required for non-BGM SFX) |
| `Enabled` | flag (`0`/`1`) | `1` | Set to `0` in Excel to mute/disable a cue without deleting the row |
| `Notes` | string | `일반 공격 명중음` | Designer memo only (ignored at runtime) |

*Initial seeded keys*:
- **BGM**: `BgmLobby`, `BgmDungeon`, `BgmBoss`
- **Combat**: `HitLight`, `HitHeavy`, `HitCrit`, `Dodge`, `Evade`, `BossTelegraph`, `BossPartBreak`, `BossStun`, `BossKnockdown`, `PlayerDamaged`
- **System / UI**: `CageOpen`, `UiClick`, `UiOpen`, `UiClose`, `UiError`, `Reward`, `Upgrade`, `Common` (optional failed-asset fallback)
