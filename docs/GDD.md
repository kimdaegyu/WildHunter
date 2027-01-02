# WildHunter — Game Design Document (GDD)

> **Design Pillar**: *"Easy to Learn, Hard to Master"* — Instant idle-collection dopamine + fast Diablo-style hack-and-slash farming + skill-based Monster Hunter boss battles.
> **Target Market**: Global Roblox (Default English `en-us`, authored in EN + KO during dev, extensible to additional locales).

---

## 1. Roblox Brand Identity: Title & Thumbnail Concept

### 1.1 Confirmed Global Title
- **Primary Title (Global / `en-us`)**: **`HUNT & TAME: Wild Beasts`**
- **Korean Subtitle / Concept (`ko`)**: **거대 괴수 사냥 & 테이밍**
- **Internal Project / Codebase Name**: `WildHunter` (stable across live subtitle updates like `[FLOOR 15]`, `[MYTHIC BOSS]`).
- **Title Strategy & Positioning Rationale** *(Keep in mind for all future marketing/UX/feature planning)*:
  1. **Algorithm Retention Alignment (No Clickbait Expectation Mismatch)**: Avoid clickbait `"Steal"` framing. Players who enter expecting brainrot-style stealing leave within 1–2 minutes or dislike upon encountering PvE hunting combat, which severely hurts Roblox recommendation signals (playtime, D1 retention, like ratio).
  2. **Core Action-RPG Audience Fit**: Players who enjoy hunting and action RPGs (especially PC players) often skip games containing `"Steal"` as generic brainrot clones. `HUNT & TAME: Wild Beasts` accurately signals our core PvE hunt + beast-taming loop to the right long-term audience.

### 1.2 Thumbnail Concepts (A/B Testing)
1. **Concept A — Capture Cage Hook + Giant Beast Contrast (Primary CTR)**:
   - Foreground: Hunter holding a massive Greatsword over the shoulder beside a **Mythic Beast Bone & Rune Capture Cage** with crimson aura and smoke seeping through the bars.
   - Background: Towering hunched bipedal beast emerging from an underground dungeon gate with glowing weak-point horns.
   - Visual hook badge: `MYTHIC BEAST!` / `x1000 GOLD`.
2. **Concept B — Idle Taming Dopamine + Big Numbers**:
   - Player's Lobby Pen overflowing with tamed 5-Grade beasts and glowing tiered Capture Cages pouring coins (`+12.5ab/s`) while the player strikes the Training Dummy in front of the gate with huge glowing mastery crit numbers.
3. **Concept C — Hack-and-Slash Swarm vs Boss Gate**:
   - Hunter unleashing a wide AoE cleave through 15+ dungeon mobs with glowing loot and Capture Cages flying out, while the Boss Arena barrier glows ominously ahead.

### 1.3 Worldview ("Gymnimals"), Art Direction & Animal Dungeon Escalation
- **Core Worldview — Gymnimals (`Gym + Animals`)**:
  - **Concept**: Buff, gym-obsessed anthropomorphic animals (**Gymnimals**) discovered dumbbells, worked out obsessively, began worshipping raw muscle, and grew insanely arrogant — **the bigger their arrogance grew, the bigger their tail grew!**
  - **Purification & Partner Message**: Knock them down and **break their oversized tail** — once the tail disappears, their arrogance vanishes too, turning them into friendly, talkative **1F Gym Partners** who pursue **balanced, harmonious fitness suited to each life**.
  - **Instant Readability & Core Design Motifs**: Even an 8-year-old instantly understands `Gym + Animal` through **Dumbbells (`덤벨`)** and **Protein Powder (`단백질 파우더`)** — our core recurring motifs for icons, 2D art, banners, buff shrines, and boss gym props.
  - **Visual Style Anchor**: `docs/references/env_style_reference.jpg` (`배경시안.png`) — bright sunlit stylized Roblox fantasy kingdom, flat walkable surfaces (`originY`), crisp stone colosseums with red dumbbell banners, sparkling canals, timber bridges, and alpine backdrops.
- **Visual Silhouette & Character Production Contract**:
  - **Tutorial Boss — `Buff Chick` (`근육 병아리`, ref: `docs/references/buff_chick_tutorial_boss.jpg`)**: Tiny serious chick head on a gigantic 500kg yellow muscular upper body, cracked eggshell shorts, tiny stick legs (*"Skipped Leg Day"*). Tuned with **high HP & low ATK** to safely teach basic attacks, dodging, charge attacks, and post-charge overdrive buff.
  - **Field Mobs (`Normal1..3`)**: Cute bipedal R15 animal mobs built via Roblox Studio plugin **`RigWrap`**, dressed with official **585×559 px Classic Clothing (`Shirts.png` + `Pants.png`)** templates (ref: `docs/references/stage1_mob1_shirts_585x559.png`, `stage1_mob1_pants_585x559.png`), wielding weapons built via **Roblox Studio MCP**, strictly matching `ServerStorage.Prefabs.Stage1` format.
  - **Dungeon Bosses (Gymnimal Boss Form)**: Bulky gorilla-proportioned muscle beasts working out with **two dumbbells** before combat (`~3.2s` Intro Cutscene, `~2.6s` comedic starfish KO + dizzy stars, see `docs/BOSS_CUTSCENE_CONTI.md`). Modeled **without a tail in Tripo3D** from watertight 3-view A-pose renders (ref: `docs/references/stage1_boss_front/right/back.jpg`), then fitted with a **breakable `Tail` attached inside Roblox Studio** (`RigidConstraint` to `Hips` bone).
- **Per-Floor Animal Theme Escalation (Tutorial + B1F–B15F, Master Sheet: `docs/Dungeon_Art_Production_Master.xlsx`)**:
  - **Tutorial**: **근육 병아리 (`Buff Chick`)** — Sunny Starter Outdoor Gym Ring
  - **Zone 1 (`ForestCavern`, B1F–B3F)**: **B1F 토끼 (`Rabbit`)** → **B2F 여우 (`Fox`)** → **B3F 늑대 (`Wolf`)** *(B1F retains legacy internal sheet IDs `Mob_MossSlime`/`FangBoar`/`CaveStalker`/`Boss_AshWyvern` for DataStore compatibility)*
  - **Zone 2 (`MossyMire`, B4F–B6F)**: **B4F 멧돼지 (`Boar`)** → **B5F 악어 (`Crocodile`)** → **B6F 고릴라 (`Gorilla`)**
  - **Zone 3 (`SunlitCanyon`, B7F–B9F)**: **B7F 황소 (`Bull`)** → **B8F 호랑이 (`Tiger`)** → **B9F 사자 (`Lion King`)**
  - **Zone 4 (`VolcanicDepths`, B10F–B12F)**: **B10F 용암 코뿔소 (`Magma Rhino`)** → **B11F 불꽃 곰 (`Inferno Bear`)** → **B12F 화염 드래곤 (`Magma Dragon`)**
  - **Zone 5 (`FrostAbyss`, B13F–B15F)**: **B13F 북극곰 (`Frost Polar Bear`)** → **B14F 빙하 매머드 (`Glacier Mammoth`)** → **B15F 귀여운 포메라니안 강아지 (`Supreme Cute Pomeranian` — gap-moe ultra-strong final boss!)**

---

## 2. Three-Pillar Core Loop

```text
[1F LOBBY: 12-Player Idle & Social Hub (Optional PVP)]
  • Place Capture Cages in Pen -> tame & release beasts to auto-generate Gold (up to 10^200)
  • Spend Gold -> Upgrade Pen (Lv.1..15 Gymnasia, slots/income/tame speed) & Training Dummy (Lv.1..30, DummyExpPerHit)
  • Strike Training Dummy at Pen entrance -> BigNum Hunter EXP (K/M/B/T/aa..; Weapon Mastery removed)
        │  Hunter Level Up (Lv.1..99, expandable) + Higher Drop ItemStatLevel
        ▼
[B1F–B15F DUNGEON FIELD: 4-Player Hack-and-Slash]
  • Vertical 500x500x500 stud floors (B1F..B15F); unlocked strictly by clearing previous floor Boss (Create & Join: floor <= highestClearedFloor + 1)
  • Fast mob clearing -> 3x..5x Hunter EXP vs Dummy, Gold, Materials, & Hunter-Level-scaled Equipment (capped at FloorMaxItemLv)
  • Floor Progression Slot Unlocks -> B1..B8 open 8 Armor slots sequentially, B9..B12 open 4 Drop Accessory slots sequentially (Charm always open)
        │  Stronger Gear + Skill Tree (7 Hubs: Lv.1/5/10/15/35/50/75) + Boss Access
        ▼
[DUNGEON BOSS ARENA: Skill-Based Monster Hunter Action]
  • Hunched bipedal giant beast (R15 + attached Tail breakable hitbox)
  • 4 Damage Axes: Damage / Stun / Knockdown / PartBreak
  • Boss Clear -> Guaranteed Capture Cage, 2x/4x Gear Drops (with Monthly Boost), Next Floor + Next Equipment Slot Unlock
        └─────────────── Meet Harder Floor -> Level Up / Farm / Boost ──────────────▲
```

---

## 3. Idle Growth & Progression System

### 3.1 Big-Number Currency Architecture (Luau 8-Byte `number`)
- **Storage Type**: Native Luau IEEE-754 64-bit `number` (8 bytes, max `~1.79e308`).
- **Design Target**: Supports progression cleanly up to **$100^{100} = 10^{200}$** (`1e200`, safety clamp `1e250` to prevent `math.huge` overflow).
- **Applies To**: `Gold` and `Hunter EXP` (`RequiredExp`, `HunterExp`, `DummyExpPerHit`). *(Legacy per-weapon `Mastery` is removed in the Hunter Level Revamp so weapon swapping has zero penalty.)*
- **Display Formatting Suffixes**:
  - `1e3 = K`, `1e6 = M`, `1e9 = B`, `1e12 = T`
  - `1e15 = aa`, `1e18 = ab`, `1e21 = ac`, ... continuing two-letter base-26 (`aa`–`zz`, covering well past `1e200`).
- **DataStore Validation**: Reject `NaN`, `math.huge`, negative values, and values above `1e250`.

### 3.2 Unified 5-Grade System (`GradeDataSheet`)
A single **5-Grade** hierarchy applies consistently across **Tamed Pen Beasts**, **Capture Cages**, **Weapons**, **Armor (8 Parts)**, and **Accessories (5 Slots)**:

| GradeId | English (`Source`) | Korean (`ko`) | Role / Scaling Axis |
|---|---|---|---|
| `1` | **Common** | 일반 | Baseline (`1.0x`) |
| `2` | **Rare** | 희귀 | Early farming & crafting upgrade |
| `3` | **Epic** | 영웅 | Mid-dungeon progression & stronger builds |
| `4` | **Legendary** | 전설 | Deep-floor & boss chase tier |
| `5` | **Mythic** | 신화 | Endgame chase tier (highest Pen gold & combat stats) |

- **Tamed Pen Beasts**: When the player opens a ready Capture Cage to claim/tame it, both the beast species and its **Grade (1–5)** are rolled. Grade multiplies passive Gold/sec (`PenGoldPerSec × Grade.PenGoldMult`) and drives visual aura/UI framing.
- **Weapons & Armor (Field/Boss Drops + Target Crafting Reroll)**: Dungeon field mobs and bosses directly drop 5-Grade Weapons, Armor parts, and Accessories with Diablo-style rolled affixes (Slot Identity). Crafting remains available as a **target-slot reroll / pity sink** consuming Gold and dismantled materials to roll a specific slot/set piece with fresh Grade (1–5) and affixes.
- **Accessories (4 Drop Slots + 1 BM Exclusive Charm)**: `Necklace`, `Earring`, `RingL`, `RingR` drop from Dungeon Bosses / rare field elites with rolled **Grade (1–5)** (`AttackPower` fixed + up to 3 random affixes). **`Charm` does NOT drop or craft** — it is a **Shop/BM-exclusive Legendary (`GradeId = 4`) fixed item** carrying `EnclosureGoldRate`, `DummyMasteryRate`, `MythicDropDouble` (plus future cosmetic body aura VFX).
- **Instance Storage**: Tamed beasts, weapons, armor parts, and accessories are stored as individual instances carrying `{ uid, templateId, gradeId, fixedStats, affixes, locked }` (Schema v5).

### 3.3 Pen (울타리), Tiered Capture Cages & Beast Dismantling
*(Internal schema/table names such as `EggDataSheet.xlsx`, `penEggs`, and `HatchSeconds` are retained for save compatibility; all player-facing presentation uses Capture Cages and Beast Taming.)*

1. **Boss-Only Guaranteed Capture Cage Drop, Carry & Auto-Return Loop**:
   - **ONLY Dungeon Bosses (`IsBoss = TRUE`) drop Capture Cages, at a guaranteed `100%` rate (`EggDropChance = 1.0`)**. Normal field mobs and Elites (`IsBoss = FALSE`) never drop Capture Cages (`EggDropChance = 0`); new players start with **zero cages** (`penEggs = {}`, `carryingCage = nil`, `cageInventory = {}`).
   - Upon receiving a Capture Cage from a boss, the player enters the **`CarryingCage`** state (visually holding the cage rigidly overhead with both arms fully extended straight upward, zero torso sway, legs walking cleanly while upper body remains locked upright via `Player_CarryCage_Idle` / `Player_CarryCage_Walk`, welded to `UpperTorso`).
   - While in `CarryingCage` inside a dungeon, **all dungeon mobs & bosses cease targeting/damaging the player** (aggro clear + damage immunity), and the player **automatically returns to the 1F Lobby** after a short celebration delay (`CageCarryAutoReturnDelaySec`).
   - Back in the 1F Lobby, `CarryingCage` persists until the player **places the cage into an open Pen Capture Cage slot** (`penEggs`, up to 8 concurrent slots) **or stores it into the Cage Inventory** (`cageInventory`).
   - **Safety Persistence**: If the player disconnects while `CarryingCage`, the carried cage is saved in `PlayerProfile.carryingCage` (Schema v4) and restored in the 1F Lobby on rejoin so no boss reward is ever lost.
   - **Entry & PVP Lock**: While a player is in **`CarryingCage`** OR their **Cage Inventory is full** (`#cageInventory >= CageInventoryMaxSlots`), the player **cannot enter any Dungeon** and **cannot toggle Lobby PVP On**.
2. **Pen Visuals, Unoccupied Slot Hiding, Floating Owner Portrait, Signboard Upgrade, Roaming & Hatching**:
   - **Unoccupied Slots Hidden**: Lobby slots with no connected player (`OwnerUserId == 0`) do NOT render their Pen enclosure, Training Dummy, auto-train ring, cage pads, or upgrade signboards in `Workspace.WildHunterLobby`; plots mount dynamically when a player claims the slot and unmount on leave.
   - High above each occupied Pen center floats a **circular Roblox avatar headshot portrait + username (`OwnerAvatarBillboard`, stud-scaled `BillboardGui`)** visible across the 1F Lobby so players can spot their Pen from a distance.
   - Mounted beside the Pen entrance (`FenceFrontLeft`) is a **3D Pen Upgrade Signboard (`PenUpgradeSign`)** with an interactive clickable **`SurfaceGui` button** (showing `Lv.X > Lv.Y` and Gold cost; Emerald when affordable, Crimson when unaffordable, Neutral when MAX) — clicking directly upgrades the Pen.
   - **15-Tier Gym Pen Progression (`PenFence_Lv1..15`) & 20-Stud Gate Clearance**: Pen upgrades expand from `Lv.1..10` to **`Lv.1..15`** (15 Gym-themed architectural enclosures matching B1F–B15F; `PenFence_Lv11..15` auto-fallback to `PenFence_Lv10` until 3D prefabs are authored). Pen entrances provide **`>= 20` studs clear passage height** so characters carrying overhead cages and full-scale Bosses never clip the lintel.
   - Place a Capture Cage into a Pen slot (up to 8 locked slots) -> **live overhead countdown timer + progress bar** displays remaining taming time (`HatchSeconds / PenHatchSpeedMult`) directly above every incubating cage -> cage opens with VFX/animation and grants a **5-Grade (1–5) Tamed Beast**.
   - Deployed beasts (including **full `1.0x`-scale Dungeon Bosses** standing upright with dedicated walk/idle animations) **roam autonomously inside per-agent body-radius clamped Pen bounds** (`PenBoundsMin`..`PenBoundsMax` inset by each creature's bounding radius + wall clearance so large Bosses never clip outside the walls) and **generate Gold every 1 second** (`PenGoldPerSec × Grade.PenGoldMult × PenGoldMult`) with clear per-second income feedback (`+Gold/s`).
   - **Offline Gold Cap**: Gold continues accruing while offline up to **`OfflineGoldCapHours` (default 12h, tunable in `ConstDataSheet`)** and is presented in a claim popup on rejoin.
3. **Pen Management, Auto-Best Deploy & Dismantle (분해)**:
   - **Deploy Best (`Best Deploy`)**: One-click button that automatically fills all unlocked Pen slots with the player's highest Gold/sec beasts across `penMonsters` + `monsterInventory`.
   - **Dismantle (분해 — Unified Cleanup System)**: Unused beasts (and unused gear) are cleaned up exclusively via **Dismantle** (no fusion/synthesis in V1):
     - Supports **single dismantle**, **batch dismantle by grade** (e.g., all unlocked Common/Rare), and **Lock (`🔒`) protection**.
     - Deployed Pen beasts, equipped gear, and locked entries are strictly protected from dismantling.
     - Dismantling a beast refunds Gold proportional to its income (`PenGoldPerSec × Grade.PenGoldMult × MonsterDismantleGoldSec`).
4. **Gold Upgrades**: Spend Gold to upgrade **Pen Level** (more beast slots, higher gold/sec multiplier, faster tame speed, upgraded Pen architecture).

#### Capture Cage Visual Progression (Wood → Iron → Beast Bone & Rune)
Higher-grade Capture Cages use visibly sturdier construction materials and emit intensifying grade-colored aura & smoke seeping out from between the cage bars:

| GradeId | Tier | Cage Material & Silhouette | Aura / Smoke Through Bars |
|---|---|---|---|
| `1` | **Common** | **Wooden Cage** (나무 케이지 — rough timber bars & rope bindings) | Subtle dust/breath puffs; occasional rattle |
| `2` | **Rare** | **Iron Cage** (철제 케이지 — riveted iron bars & padlock) | Cool blue (`#3B82F6`) mist/smoke seeping between bars |
| `3` | **Epic** | **Heavy Forged Iron & Chain Cage** (강화 철제·사슬 케이지 — thick forged bars & binding chains) | Violet (`#A855F7`) aura particles & dense smoke drifting out |
| `4` | **Legendary** | **Beast Bone & Rune Cage** (괴수 뼈·룬 케이지 — giant rib-bone bars & carved rune pillars) | Golden (`#F59E0B`) glowing runes + heat smoke & embers venting through bars |
| `5` | **Mythic** | **Sovereign Bone & Abyssal Rune Cage** (고대 괴수 뼈·신화 룬 케이지 — horned bone frame + floating rune seals) | Intense crimson (`#EF4444`) rune core + swirling aura & dark smoke pouring out of the bars |

### 3.4 Training Dummy (목각인형) Auto-Training & BigNum Hunter EXP
- Positioned directly **in front of each player's Pen entrance** in the 1F Lobby.
- **Auto-Training Zone (`DummyAutoRadiusStuds = 6` studs)**:
  - Walking into the **6-stud circular zone** around the base of the owner's Training Dummy automatically faces/orbits the dummy and begins **continuous auto-attacking** (playing weapon swing animations + hit VFX/SFX).
  - Each auto-hit grants **BigNum Hunter EXP (`DummyExpPerHit`)** — **per-weapon Mastery is removed** so players freely swap between all 4 weapon classes without losing growth.
  - **Online-Only Training**: No offline Training Dummy EXP accrual (offline accrual applies only to 1F Pen Gold).
  - The Bottom-Left HUD displays live **Hunter EXP** (`K/M/B/T/aa...`) in place of the removed Weapon Mastery row.
- **Jump-to-Exit (`Space`)**:
  - Pressing **Space (Jump)** during auto-training immediately stops auto-attacking and **repositions the player out of the Training Dummy zone** (`DummyExitOffsetRightStuds`) so the player exits cleanly without re-triggering.
- **30-Level Signboard Gold Upgrade (`DummyUpgradeSign`, 15 Visual Tiers)**:
  - Training Dummy upgrades span **`Lv.1..30`** (`FacilityUpgradeDataSheet.DummyExpPerHit`, scaling smoothly across B1F–B15F Gold economy) with **15 visual tiers** evolving every 2 levels (`Dummy_Lv1..15`, where `tier = math.ceil(dummyLevel / 2)`; unauthored tiers `11..15` auto-fallback to `Dummy_Lv10`).

### 3.5 Hunter Level Revamp (Lv.1..99), Retention Pacing, Slot Unlocks & EXP/Drop Monetization
- **Launch Cap & Extensibility**: Launch max Hunter Level is **`99`** (`HunterLevelDataSheet.xlsx`), designed with 8-byte Luau `number` (`BigNumberRules`) on `RequiredExp` so future updates can append `Lv.100+` rows without schema changes.
- **3-Phase Online Retention Curve (1x F2P Training Dummy baseline with progression-matched Dummy upgrades)**:
  - **Phase 1 — Early Dopamine (`Lv.1..30`)**: `5m = Lv.5` (`Skill 1` unlock), `10m = Lv.10` (`Skill 2` unlock), `30m = Lv.18`, `1h = Lv.24`, `2h = Lv.30`.
  - **Phase 2 — Mid Deceleration (`Lv.31..50`)**: Growth slows after `Lv.30`; `6h = Lv.37`, `1d (24h) = Lv.50` (`Tier 6` Skill Hub unlock).
  - **Phase 3 — Late Deep Deceleration (`Lv.51..99`)**: Growth slows further after `Lv.50`; `1w (7d) = Lv.75` (`Tier 7` Skill Hub unlock), `1mo (30d) = Lv.99`.
- **Active Hunting Advantage (`3x..5x` vs Dummy)**: Hunting monsters on the player's appropriate frontier floor awards **`3x` (field mobs) to `5x` (elites + boss full clear)** the EXP/sec of progression-matched Training Dummy auto-training, making active dungeon runs decisively superior to AFK dummy training.
- **Hunter-Level Equipment Stat Scaling & Floor Item-Level Cap**:
  - Dropped gear continuous stats (`AttackPower`, `MaxHP`, `Defense`) scale with **`ItemStatLevel = math.min(HunterLevel, FloorMaxItemLv[floor])`** (recorded as `itemLevel` on each gear instance and shown on tooltips).
  - The floor cap prevents low-floor (B1F) farming cheese while Grade multipliers (`1.0x..4.5x`) outlast `12–15+` Hunter Levels so high-grade early drops stay rewarding.
- **Dungeon Progression & Floor-Access Equipment Slot Unlocks**:
  - **No Hunter Level Hard-Lock on Dungeon Entry**: Both `Create` and `Join` enforce **`floor <= highestClearedFloor + 1`** (clearing a floor's Boss immediately unlocks the next floor; Hunter Level is shown only as a recommended advisory so hunters can enter, hit a tough wall, and return to level/farm).
  - **Sequential Slot Unlocks on Floor Access**:
    - `B1F..B8F` unlock the **8 Armor slots** one per floor (`B1=Head`, `B2=Torso`, `B3=Shoulder`, `B4=Hands`, `B5=Belt`, `B6=Bracers`, `B7=Legs`, `B8=Feet`) — both equipping and drop pools gate on unlocked slots.
    - `B9F..B12F` unlock the **4 Drop Accessory slots** one per floor (`B9=Necklace`, `B10=Earring`, `B11=RingL`, `B12=RingR`).
    - `B13F..B15F` add no new slots (endgame high `FloorMaxItemLv` up to `99` & final boss `Cute Pomeranian`).
    - Starter `Weapon` and BM-exclusive `Charm` slots are always unlocked.
  - **Legacy `Craft` Temporarily Hidden**: The old Forge crafting button on the Left HUD rail is temporarily hidden until replaced by the dedicated Equipment Enhancement system.
- **Two-Tier Level-Up Feedback**:
  - **Standard Level-Up**: Non-blocking fullscreen gold vignette flash, 3D vertical light-pillar VFX on the hunter, celebratory fanfare SFX, and top-center `LEVEL UP! Lv.X -> Lv.Y` banner (`1.8s` auto-fade) so fast early level-ups never interrupt combat.
  - **Milestone Level-Up (`Lv.5 / 10 / 15 / 30 / 50 / 75 / 99` & New Slot Unlock)**: High-impact celebration popup summarizing unlocked skills, SP, stats, or equipment slots (queued safely after combat if triggered mid-boss).
- **Monetization (BM) — Dual EXP & Boss Drop Boosts**:
  1. **Permanent Step-Up EXP Pass (HUD Left Rail — Single Next-Tier Button)**:
     - Progressive multiplicative Gamepasses displayed one step at a time on the Left HUD rail (`Y < 0.66`): **`2x (3 R$)` → `4x (19 R$)` → `8x (79 R$)` → `16x (249 R$)` → `32x (599 R$)`**. Each tier multiplies total EXP by an additional `2x` so earlier purchases are never wasted.
  2. **30-Day Personal Monthly Boost (`DevProduct`, `299 R$`)**:
     - Calendar wall-clock **30 days** (`expiresAt = max(now, currentExpiresAt) + 30 * 86400`; repurchasing stacks `+30 days`).
     - Grants **`2x` Hunter EXP** (multiplicative with Step-Up EXP Pass, up to `64x` combined), **`2x` Equipment & Material Drop Rolls on Elites and Bosses** (`EliteEquipDropCount: 1 -> 2`, `BossEquipDropCount: 2 -> 4`, doubling chances for high-grade gear), **AND Unlimited In-Dungeon Boss Revives (`∞`)** during active B1F–B15F Boss encounters (subject to the 3-minute boss encounter time limit).
     - **Edge-Case Guarantees**: Capture Cage drops remain fixed at **`1`** per boss kill; Boss/Elite rewards are permitted to **temporarily overflow** `EquipInventoryMaxTotal (200)` so paid drops are never lost (overflow prompts cleanup before entering the next dungeon). Purchasing Monthly Boost directly from the Boss Death/Downed overlay immediately unlocks unlimited in-dungeon revive on the spot.

---

## 4. Combat, Weapons, Skills & Action Feel

### 4.1 Hybrid 12-Stat Equipment Architecture (Diablo Vertical + MHW Breakpoints)
Equipment across all **14 slots** rolls stats from two complementary systems so vertical farming dopamine never breaks Monster Hunter action pacing or idle economy balance *(SSOT matrix: `docs/Equipment_Slot_Stat_Matrix.xlsx`)*:

1. **Continuous Stats (4 — Diablo Vertical Scaling)**:
   | StatKey | UI Label | Formula / Cap | Role |
   |---|---|---|---|
   | `AttackPower` | 공격력 | `FinalAtk = (BaseAtk + Sum(EquipAtk)) * Set/BuffMult` (no cap; `MasteryMult` removed) | Fixed stat on `Weapon` and 4 drop Accessories (`Necklace`/`Earring`/`RingL`/`RingR`), scaled by `ItemStatLevel` |
   | `CritRate` | 치명타 확률 | `math.min(0.05 + Sum(CritRate), 0.80)` (base 5%, **80% cap**, fixed `1.5x` crit multiplier) | Random pool on `Weapon` & 4 drop Accessories |
   | `MaxHP` | 최대 체력 | `BaseHP + Sum(EquipHP)` (no cap; preserves HP ratio on equip) | Fixed stat on all **8 Armor parts** |
   | `Defense` | 방어력 | `DmgMult = K / (K + Defense)` (`K = 250`; diminishing returns, no invincibility) | Random pool on all **8 Armor parts** |

2. **Staged Level Stats (8 — MHW Point-Sum Breakpoints with Clamping)**:
   Equipped gear points sum per `StatKey` and clamp at `MaxLv` (`effectiveLv = math.min(sumPts, maxLv)`). Excess points (`sumPts > maxLv`) display `"+N 초과"` in red in the HUD to encourage slot optimization. Combat staged stats were expanded from `Max Lv.3 -> Max Lv.5` with per-level scaling reduced by `3/5` (preserving identical Lv.5 max totals):
   | StatKey | Max Lv | Per-Level Effect | MAX Level Perk (특전) | Point Range (by Grade) |
   |---|---|---|---|---|
   | `Focus` | `5` | GS/Hammer/Staff charge time `-6% / -12% / -18% / -24% / -30%`; DualBlades gauge gain `+9% / +18% / +27% / +36% / +45%` | Full-charge / empowered attack damage `+10%` | Epic–Mythic `+1` (always `+1`) |
   | `MoveSpeed` | `5` | Move speed `+3.6% / +7.2% / +10.8% / +14.4% / +18%` (`WalkSpeed = 16 * (1 + bonus)`) | Non-combat (1F Lobby) extra move speed `+10%` | Epic–Mythic `+1` (always `+1`) |
   | `EvadeDistance` | `5` | Dodge roll distance `+9% / +18% / +27% / +36% / +45%` (fixed anim duration + wall raycast) | `+15%` move speed for `1.5s` after dodge | Epic–Mythic `+1` (always `+1`) |
   | `EnergyGain` | `5` | Normal/charge hit gauge gain `+9% / +18% / +27% / +36% / +45%` | Passive `+2` Combat Gauge/sec while in combat | Epic–Mythic `+1` (always `+1`) |
   | `SkillHealBonus` | `5` | `Special (Q)` lifesteal heal `+12% / +24% / +36% / +48% / +60%` | Super-Armor during `Special` cast + `50%` of overheal converts to temporary Shield (up to `25% MaxHP`, `8s`) | Epic–Mythic `+1` (always `+1`) |
   | `EnclosureGoldRate` | `5` | 1F Pen Gold/sec `+10% / +20% / +30% / +40% / +50%` | Offline Gold accumulation cap `+25%` (`12h -> 15h`) | Epic–Mythic `+1` (Charm fixed `+1`) |
   | `DummyExpRate` *(legacy key: `DummyMasteryRate`)* | `5` | Training Dummy Hunter EXP gain `+10% / +20% / +30% / +40% / +50%` | `Special (Q)` costs `0` gauge when practicing on owned Training Dummy in 1F Lobby (PVP Off) | Epic–Mythic `+1` (Charm fixed `+1`) |
   | `MythicDropDouble` | `1` | **Charm Exclusive (BM Legendary fixed)**: Doubles `Mythic (Grade 5)` roll probability; exact Mythic probability increase is deducted from `Common (Grade 1)` (`delta = min(w5, w1); w5' = w5 + delta; w1' = w1 - delta`) | Always active at Lv.1 while Charm is equipped | Charm fixed `+1` |

### 4.2 Four Weapon Archetypes (Monster Hunter: World Action Benchmark)
Combat targets **Monster Hunter: World** tactile action feel — deliberate positioning, head-sniping weak points from the ground, mutually charging clashes, heavy hitstop, and risk-reward charge/burst windows.

| Weapon | Range / Style | Combat Identity | Specialty |
|---|---|---|---|
| **Greatsword (대검)** | Melee *(Primary Benchmark)* | MHW-style **3-stage Charged Slash chain** (hold-timed `Charge1 -> Charge2 -> Charge3` True Charged Slash), heavy **Hitstop**, Overdrive burst, & forward commitment | Highest single-hit Damage, PartBreak, & counter-punish burst |
| **Hammer (해머)** | Melee | Charging swings & crushing finishers | Highest **StunDamage** & Knockdown |
| **DualBlades (쌍검)** | Melee | Rapid multi-hit combos & agile dashes | Fastest **Combat Gauge** build & high CriRate synergy |
| **Staff (마법봉)** | Ranged / Casting | Spell casting, charged AoE & elemental bursts | Safe positioning & fast Hack-and-Slash mob clear |

### 4.3 Control Scheme, Jump Separation & Combat Gauge
*PC default bindings preserve Right Click (`RMB`) for Roblox camera rotation and `Space` for native Roblox Jumping; Mobile automatically maps identical actions onto an ergonomic two-hand Touch layout (Left Thumbstick + Right-Thumb Radial Arc with dedicated Jump button).*

| Input (PC Default) | Action | Core Rule |
|---|---|---|
| **Left Click (Tap)** | Normal Attack | Chains 3-hit weapon combo (`Normal1 -> Normal2 -> Normal3`); builds **Combat Gauge**; `Normal3` unlocks immediate post-hit skill cancel (`E / R / Q`) |
| **Left Click (Hold)** | Heavy / Charge Attack | Charges power tiers by hold duration (`Charge1..3` for Greatsword, `Charge1..2` for Hammer/DualBlades/Staff); **can be cancelled** via Dodge; full-charge hit activates **Overdrive Buff** (`WeaponDataSheet`) & unlocks immediate post-hit skill cancel (`E / R / Q`) |
| **LeftShift** | Dodge (Roll) | Grants i-frames (`IFrameStart`..`IFrameEnd`); cooldown reduced via Skill Tree; cancels charge/recovery (`DodgeCancelSec`) |
| **Space** | Jump | Native Roblox jump for terrain traversal, Dummy auto-train exit, and **future Boss jump-dodgeable shockwave/low-sweep patterns**. **Bidirectional Air-Lock**: no attacks, skills, or dodge while airborne; no jumping during active attack/charge/dodge/CC frames (prevents jump-cancel exploits) |
| **Q** | Special Attack | Consumes **Combat Gauge** *(gauge is gained only on confirmed hits; it is spent the moment Q is used, hit or whiff — server-authoritative, `TASK-063`)* for signature burst/finisher; triggers enhanced **OVERDRIVE FINISH!** presentation when landed while Full-Charge Buff is active; **Lifesteal (`LifestealPct = 0.1`)** restores HP based on **actual HP lost** by targets (`sum(min(remainingHp, incomingDamage)) * LifestealPct`, ignoring overkill, capped per tick by `MaxHealth * LifestealMaxHealPctOfMaxHp / HitCount`; Training Dummy uses resolved swing damage, `TASK-064..065`) |
| **E** | Active Skill 1 | Cooldown-based **long-range gap-closer / dash strike** (`18–22` studs melee; stops cleanly in front of Boss via Target Soft-Stop) |
| **R** | Active Skill 2 | Cooldown-based **advancing multi-hit AoE cleave** (`15–18` studs, `HitCount = 2–3`, up to `16` field targets) |

### 4.4 Skill Tree (Non-Overlapping Active Skill Unlock & Specialization)
The Skill Tree (`WeaponType = All`, shared across all 4 weapons for frictionless Diablo loot swapping) uses **zero stats overlapping with the 11 equipment stats**. Hunter Level unlocks new active skills and awards Skill Points to specialize them:
- **Branch 1 — `Skill1 (E)` Gap-Closer**:
  - `Skill1Unlock` (`Hunter Lv.2`, Rank 1) — unlocks `E` active skill.
  - `Skill1MoveDistPct` (`+6%/rank`, max `+30%`, paired with Target Soft-Stop).
  - `Skill1CooldownReducePct` (`-6%/rank`, max `-30%`).
  - `Skill1DamagePct` (`+10%/rank`, max `+50%` to `Skill1` motion value).
- **Branch 2 — `Skill2 (R)` AoE Cleave**:
  - `Skill2Unlock` (`Hunter Lv.4`, Rank 1) — unlocks `R` active skill.
  - `Skill2RangePct` (`+5%/rank`, max `+25%` to `Skill2` hitbox range/width — differentiated from `E` dash distance so multi-hit AoEs never overshoot).
  - `Skill2CooldownReducePct` (`-6%/rank`, max `-30%`).
  - `Skill2DamagePct` (`+10%/rank`, max `+50%` to `Skill2` motion value).
- **Branch 3 — Hunter Technique (Tier 4: Lv.15)**:
  - `DodgeCooldownReducePct` (`-3.5%/rank`, max `-35%`; distinct from equipment `EvadeDistance`).
  - `PartBreakPct` (`+5%/rank`, max `+50%` boss part-break buildup).
  - `StunPct` (`+5%/rank`, max `+50%` boss stun buildup).
- **Branch 4 & 5 — Endgame Hubs (`Tier 6: Lv.50` & `Tier 7: Lv.75`, 7-Hub 18-Node Constellation)**:
  - **Tier 6 (`Lv.50`)**: `SpecialDamagePct` (`+5%/rank`, max `+50%` to `Special (Q)` motion value), `KnockdownPct` (`+5%/rank`, max `+50%` boss knockdown buildup), `OverdriveDurationPct` (`+5%/rank`, max `+50%` Full-Charge Overdrive duration).
  - **Tier 7 (`Lv.75`)**: `BossDamagePct` (`+3%/rank`, max `+30%` final damage vs `IsBoss` & `IsElite` targets), `CritDamageAdd` (`+0.03x/rank`, max `+0.30x` on top of base `1.5x -> 1.8x` crit multiplier).
  - Total ranks across all 18 nodes = `180` vs `99` SP at Lv.99, creating genuine endgame build choices (AoE Farming vs Boss Burst vs Survivability).

### 4.5 Action Feel Contract (9 Non-Negotiable Mechanics)
Every player attack and skill implements these deterministic rules (modeled in Pure Luau + bound to NoCapMoCap Keyframe Markers in `docs/ASSET_SPEC.md`):
1. **Attack Movement**: Attacks and skills move the character forward/along the attack direction according to per-motion distance/curve data.
2. **Per-Combo Direction Change**: Character may re-orient toward input/camera direction **only at the transition into the next combo step**.
3. **Direction Lock During Attack**: Facing direction locks once the active swing starts.
4. **Free Movement Restriction During Attack**: Standard WASD walking is disabled during active attack frames; movement comes solely from Attack Movement (or Dodge Cancel).
5. **Input Buffering**: Attack/Dodge/Skill inputs pressed near the end of an attack window (e.g. last `0.20s`) are buffered and fire immediately on window open.
6. **Charge Attack Cancel**: Holding a charge can be cleanly cancelled (via Dodge/Cancel input) without suffering full recovery.
7. **Recovery (후딜레이) & Hybrid Hit-Confirm Post-Hit Skill Cancel (`HitEndSec`, `TASK-067`)**: Every attack ends with a defined recovery window (`DodgeCancel` marker always opens unconditionally at `DodgeCancelSec` so players can evade after a whiff). To balance MHW whiff risk with Diablo-style Hack-and-Slash chaining, immediate skill cancel at **`HitEndSec`** (right after `HitStartSec..HitEndSec` ends) follows a **hybrid Hit-Confirm rule** driven by 0ms client predicted hits (never waiting for server RTT):
   - **Hit-Confirm Required (opens at `HitEndSec` ONLY if at least 1 hit connected during the move; whiffing plays full `RecoveryEndSec`)**:
     - **`Normal3` (3rd finisher ONLY — NOT `Normal1`/`Normal2`)** -> `Skill1 (E)` / `Skill2 (R)` / `Special (Q)`
     - **Max-Charge (`Greatsword: Charge3`, `Hammer/DualBlades/Staff: Charge2`)** -> `Skill1 (E)` / `Skill2 (R)` / `Special (Q)`
     - **`Skill2 (R)`** -> `Skill1 (E)` / `Special (Q)`
     - **`Special (Q)`** -> `Skill1 (E)` / `Skill2 (R)`
   - **Unconditional Gap-Closer Exception (opens at `HitEndSec` even on open-space dash)**:
     - **`Skill1 (E)`** -> `Skill2 (R)` / `Special (Q)` *(lets hunters dash up to a mob pack and immediately sweep with `R`/`Q` without stalling if `E`'s tip didn't graze a mob)*
   - *(Existing `Dodge` cancel windows remain unconditional; Greatsword `Tackle` was removed in `TASK-064`.)*
8. **Full-Charge Overdrive Buff & Full-Combo Synergy (`WeaponDataSheet.xlsx`)**:
   - Landing an authoritative hit with a weapon's **Max-Charge** attack (`Charge3` for Greatsword; `Charge2` for Hammer/DualBlades/Staff) activates a data-driven **Full-Charge Empower Buff** defined per weapon in `WeaponDataSheet.xlsx`:
     - `FullChargeBuffMult` (e.g., `1.5` = `1.5×` damage multiplier applied to **subsequent hits**, not the triggering hit itself)
     - `FullChargeBuffSec` (e.g., `4.5s` — tuned so the Full-Combo burst `Charge3 -> R -> Q` fits inside a Boss `3.0–3.5s` Stun/Knockdown window)
     - `FullChargeBuffVfx` (character body aura VFX name, e.g., `VFX_Buff_Overdrive_Greatsword`, attached to torso/root and replicated to nearby players while active)
   - Reward-based Full Combo loop (no forced command locks): `[Gap-Close] E -> [Empower] Max-Charge (1.5× buff) -> [Cancel Burst] R -> [Cancel Finisher] Q (OVERDRIVE FINISH!)`.
9. **Hack-and-Slash Field Tempo vs. Boss Combat Split**:
   - **Field Mob Kill-Reset (`FieldKillSkillCooldownReduceSec = 0.5s`)**: Defeating each field normal mob immediately reduces `Skill1 (E)` and `Skill2 (R)` remaining cooldowns by `0.5s`, creating relentless Diablo-style mob-clearing cadence in the Field while keeping Boss Arena cooldowns strictly MHW-paced (no adds).
   - **Target Soft-Stop on Gap-Closers**: High-distance melee dashes (`Skill1`: `18–22` studs) travel full distance across open fields, but automatically decelerate/stop cleanly in front of a Boss target so hunters never overshoot behind the Boss's head.
   - **Field vs. Boss Hitstop Split**: Boss hits keep full heavy MHW `HitstopSec` (`0.06–0.11s`), while Field Normal Mob hits clamp to crisp `FieldMobHitstopSec = 0.025s` so sweeping through 10+ clumped mobs never stalls momentum.
   - **Field Pack Spawning & Wide Cleave**: Field mobs spawn in tight 5–7 mob **packs** with pack-aggro chaining (`PackAggroRadius`), and wide skills (`Skill2`, `Special`) strike up to `FieldCleaveMaxTargetsWide = 16` targets simultaneously.
10. **Soft Aim Assist**: Gentle cone/range aim correction toward nearby enemies on attack start so casual Roblox players land hits comfortably.
11. **Weighted Random Target Selection (AI)**: Enemies and bosses select targets using weighted probability (e.g., base weight + recent damage/threat + proximity weight) rather than pure deterministic closest-target kiting.

### 4.6 Hit Reaction, Super-Armor & Crowd Control States (MHW Clash Feel)
To achieve authentic Monster Hunter: World impact when hunters and giant beasts charge into each other, every move in `WeaponMoveDataSheet` and `BossPatternDataSheet` carries explicit impact & physics parameters (`ImpactType`, `KnockbackDist`, `LaunchHeight`, `HitstopSec`, `CameraShakePreset`, `SuperArmorStartSec..EndSec`):
1. **Hitstop (역경직)**: Brief attacker/target animation pause on heavy hits (amplified on Weak-Point/Head hits and True Charged Slash) for visceral weight.
2. **Super-Armor (슈퍼아머 프레임워크)**: Moves configured with an active `SuperArmorStartSec..EndSec` window resist `Hitstun`/`Launch`/`Knockdown` while reducing incoming damage (`SuperArmorDmgMult`). *(Greatsword Shoulder Tackle was removed in `TASK-064`; super-armor columns and `CombatCcRules` remain intact for future hyper-armor moves.)*
3. **Hitstun / Flinch (`Hit`)**: Brief recoil on light attacks (interrupts light startup; ignored during super-armor or boss hyper-armor).
4. **Launch / Knockback (`Launch`)**: Heavy boss charges, tail sweeps, or slams send the hunter flying backward/upward along the impact vector (`KnockbackDist`, `LaunchHeight`).
5. **Knockdown (`Knockdown`) -> Getup (`Getup`)**: Target lands downed on the ground for `DownDurationSec`, then rises with brief **Getup i-frames** so players cannot be stunlocked on wakeup.

---

## 5. Equipment, 14-Slot Diablo Drops, Target Crafting & Dismantling

All equipment categories (**Weapons**, **Armor**, **Accessories**) carry a **5-Grade rating (`GradeId 1..5`)** from `GradeDataSheet` and follow **Slot Identity** affix pools so drop tables stay clean and purposeful:

| Category | Slots (Total 14) | Acquisition | Grade, Affixes & Special Mechanics |
|---|---|---|---|
| **Weapons** | **1 Slot**: `Weapon` (4 weapon classes) | **Field/Boss Drop (Primary)** + **Target Crafting Reroll** | Fixed `AttackPower`; Random pool (`CritRate`, `Focus`, `EnergyGain`); separate Mastery per weapon class |
| **Armor** | **8 Parts**: `Head` (투구), `Shoulder` (어깨), `Torso` (갑옷), `Bracers` (손목), `Hands` (장갑), `Belt` (허리), `Legs` (하의), `Feet` (신발) | **Field/Boss Drop (Primary)** + **Target Crafting Reroll** | All 8 parts: Fixed `MaxHP` + Random pool (`Defense` + 2 combat staged stats per slot); *(2/4-Set bonuses & UI badges temporarily deferred in V1 to keep equipment UX simple; `ArmorSetDataSheet` retained for future activation)* |
| **Accessories** | **4 Drop Slots**: `Necklace`, `Earring`, `RingL`, `RingR` + **1 BM Slot**: `Charm` | **4 Drop Slots**: Boss Drop (Primary) + rare field drop + Target Crafting Reroll · **`Charm`**: **BM / Shop Exclusive** (never drops) | Drop slots: Fixed `AttackPower` + Random pool (`CritRate`, `EnclosureGoldRate`, `DummyMasteryRate`). `Charm`: Legendary (`GradeId = 4`) fixed, Fixed 3 stats (`EnclosureGoldRate +1`, `DummyMasteryRate +1`, `MythicDropDouble +1`), 0 random affixes, plus future cosmetic body VFX (`VfxEffectId`) |

### 5.0 Grade Affix Scaling & Slot Identity Rules (v2 Confirmed Matrix)
- **Every standard slot (13 drop/craft slots) has exactly `1 Fixed Stat` + `3 Eligible Random Stats`** *(exact pool match for Mythic's 3 random rolls with zero overflow)*:
  - `1 Common`: **`0` random affixes** (Fixed stat only), `1.0x` continuous stat mult.
  - `2 Rare`: **`0` random affixes** (Fixed stat only), `1.35x` continuous stat mult.
  - `3 Epic`: **`1` random affix** (`+1` staged pt), `1.85x` continuous stat mult.
  - `4 Legendary`: **`2` random affixes** (`+1` staged pt), `2.75x` continuous stat mult.
  - `5 Mythic`: **`3` random affixes** (`+1` staged pt — draws all 3 slot-pool stats without duplicates), **`4.5x` highest continuous stat mult**.
- **Charm (BM Exclusive — Never Drops)**: Always instantiated at `GradeId = 4 (Legendary)` with fixed affixes `{ EnclosureGoldRate +1, DummyMasteryRate +1, MythicDropDouble +1 }` and `0` random affixes. Excluded from field/boss drop tables (`IsShopOnly = TRUE`, `DropWeight = 0`).
- **Starter Weapon on Account Creation (`WeaponItemDataSheet.xlsx`, `Id = 1000`)**: Every newly created hunter account starts with **`Novice Greatsword` (`Id = 1000`, `GradeId = 1 Common`, fixed `AttackPower = 18`, 0 random affixes)** already stored in `profile.weapons` (`uid = "starter_weapon_1000"`) and equipped in `profile.equippedWeaponUid` so players immediately enter combat/training with a real inventory item (`IsStarter = TRUE`, `CanDrop = FALSE`, `CanCraft = FALSE`).
- **Role of Target Crafting (디아블로식 보정 장치)**: Field/Boss drops drive core farming loops; players dismantle unwanted gear into materials + Gold and spend them at the Forge to **target-craft a specific slot/set piece** with freshly rolled Grade (1–5) and affixes.

### 5.1 Production Inventory Structure
- **Equipment & Material Inventory**: Stores dropped/crafted Weapons, 8-Part Armors, 5-Slot Accessories (each with rolled affixes & optional `locked` flag), and stackable Crafting Materials. Enforces a safe **Equipment Inventory Cap (`EquipInventoryMaxSlots`, default `120` per category or `200` total)** plus batch/grade Dismantle to protect DataStore payload size during high-volume Diablo farming.
- **Capture Cage Inventory (`cageInventory`)**: Dedicated slot-limited storage (`CageInventoryMaxSlots`, default `20`) for unplaced Capture Cages carried back from dungeons. When full, Dungeon entry and Lobby PVP On are blocked until the player places or clears a cage.

### 5.2 Boss Drops & Lobby Rare Drop Broadcast
- **Instant Item Loot**: Crafting materials and Boss Accessories are added **immediately to the player's inventory** on Boss kill (plus bonus materials on Boss Part Breaks).
- **Lobby Broadcast**: Whenever any player obtains an item/accessory/capture cage at or above **`LobbyDropBroadcastMinGrade` (default `4 = Legendary` and `5 = Mythic`)**, a server-wide toast/announcement banner is shared with all players in the **1F Lobby** (player name, item/cage name, grade color).
- **Capture Cage Drop**: Transitions the player into **`CarryingCage`** (Section 3.3) rather than silently inserting into inventory.

### 5.3 Equipment Dismantling (분해)
- Unused Weapons, Armor Parts, and Accessories are cleaned up via **Dismantle** (single or batch by grade; equipped or `locked` items are protected).
- Dismantling crafted gear refunds a tuned portion of its crafting Gold (`EquipDismantleGoldRatio`) and materials (`EquipDismantleMatRatio`); dismantling dropped Accessories refunds Gold scaled by grade/tier.

---

## 6. World, Lobby PVP & Vertical Dungeon Rules

### 6.1 1F Lobby (Up to 12 Players)
- **Circular Hub Layout (Origin `(0, 0)`)**:
  - Center `(x, z) = (0, 0)` holds the main underground **Dungeon Portal** (B1F–B15F entry) and social/PVP plaza.
  - **12 individual player plots** are arranged radially around `(0, 0)` at 30° intervals, each **facing inward toward `(0, 0)`**.
  - Tunable spatial parameters live in `ConstDataSheet.xlsx`:
    - `LobbyPlotCenterDist` (default `130` studs): distance from `(0, 0)` to each square plot's center.
    - `LobbyPlotSideLength` (default `50` studs): side length of each square player Pen plot.
    - `LobbyPlotDummyOffset` (default `34` studs): distance from the plot center toward `(0, 0)` where the **Training Dummy** stands in front of the Pen entrance, also **facing `(0, 0)`**.
  - Built from a **single master prefab (`PlayerPlotTemplate`)** cloned into all 12 computed CFrame slots at runtime.
- **Opt-in PVP Zone**:
  - Each player has a **PVP On / Off** toggle.
  - **PVP Off**: Weapon is visually sheathed on the player's **back**; player cannot deal or take PVP damage.
  - **PVP On**: Weapon is held in **hand**; player can duel other `PVP On` players in the 1F Lobby.

### 6.2 Vertical Dungeons (B1F–B15F, Slot-Instanced Create / Join)
- **Slot-Based Vertical Instancing (`TASK-056..057`)**:
  - Content spans 15 floors (`B1F = Floor 1` .. `B15F = Floor 15`), each occupying a **`500 × 500` stud** deck bounded by four low-poly 30-stud perimeter border walls (`Grass` for forest/mire biomes, `Rock` for others).
  - Instead of fixed per-floor Y elevations, each created dungeon instance spawns at the creator's Lobby fence-slot height (`originY = -500 * slotIndex`, e.g., Slot 1 → `Y = -500`, Slot 3 → `Y = -1500`) and is keyed by creator `ownerUserId`.
  - **EntryMode (`Solo` vs. `Party`)**: Configured per floor in `DungeonDataSheet.xlsx` (currently `B1F = Solo`, `B2F–B15F = Party`). `Solo` rooms enforce a 1-player cap (private); `Party` rooms allow up to `MaxPlayers` (4) hunters.
  - **Selector Flow (`Create` / `Join`)**: Each dungeon selector row provides **Create (`생성`)** and **Join (`참가`)** buttons. `Join` enables only when another hunter has an open `Party` instance on that floor with a free slot. Creating a different floor dissolves the owner's previous instance and returns other hunters to the 1F Lobby; the last hunter leaving removes the instance.
- **Floor Zone Flow (Zone 1 / B1F Production Standard)**:
  1. **Warp Arrival Point (워프 지점)**: Edge-side safe spawn pad (`z = +210` on a 500-stud deck) where players enter from the 1F Lobby portal (and respawn if defeated in the mob field). The pad is arrival-only. Hunters leave via the top-left lobby button.
  2. **Field Mob Hunting Zone (잔몹 사냥터)**: Hack-and-Slash farming ground between the entrance safe circle and boss-entrance safe circle. Current sheets author 3-lane packs in `CenterPacks` / `LeftPacks` / `RightPacks` (`MobPool` remains the legacy fallback). Packs award Hunter EXP, Gold, and crafting materials. Engaged packs pursue living hunters around the spawn banners and over bridges. Protected areas suppress damage and pushout. The right-lane shrine grants the current party +25% Attack and +20% MoveSpeed until clear or departure.
  3. **Boss Entrance Zone (보스몬스터 입구 지역)**: Distinct staging threshold positioned `PortalToBossDist` (`180` studs, `z = +30`) north of the warp portal with Boss Gate visuals, boss info/drop preview, and respawn location for players defeated inside the Boss Arena.
  4. **Boss Arena (보스몬스터 지역)**: Circular enclosed combat arena sized by `BossArenaDiameter` (`150` studs in current sheets → center `z = -59`, radius `75`; code default `200` → center `z = -84`, radius `100`) with collision barrier lock during active boss encounters.
- **Spawning**:
  - Current sheets set `MobRespawnSec = 0` and `BossRespawnSec = 0`. Field packs spawn on demand when a hunter enters trigger range and stay cleared for that instance. The floor boss does not timer-respawn.
  - Authored field totals stay B1F `66`, B2F–B5F `65`, B6F–B15F `69`, with one Left-lane elite per floor. Packs hold 3–9 members. Center `pathT` is sorted from the entrance. B15F uses weapon variants `1521`/`1522`/`1523` as two-for-two replacements of `1501`/`1502`/`1503`.

| Floor | Weapons N1/N2/N3/Elite | Center / Left / Right packs | Total |
|---|---|---|---|
| B1 | 1/2/3/1 | 3 / 4 / 4 | 66 |
| B2 | 1/6/3/2 | 2 / 4 / 5 | 65 |
| B3 | 1/5/2/7 | 4 / 4 / 3 | 65 |
| B4 | 5/2/3/7 | 2 / 5 / 4 | 65 |
| B5 | 1/6/3/2 | 3 / 3 / 5 | 65 |
| B6 | 1/2/4/2 | 4 / 3 / 4 | 69 |
| B7 | 7/1/3/5 | 3 / 5 / 3 | 69 |
| B8 | 1/5/6/2 | 2 / 5 / 4 | 69 |
| B9 | 1/2/6/7 | 4 / 4 / 4 | 69 |
| B10 | 5/2/4/2 | 3 / 4 / 4 | 69 |
| B11 | 1/4/3/2 | 2 / 4 / 5 | 69 |
| B12 | 1/6/4/3 | 4 / 3 / 5 | 69 |
| B13 | 2/1/6/2 | 3 / 5 / 3 | 69 |
| B14 | 5/2/4/7 | 4 / 4 / 3 | 69 |
| B15 | 1/2/3/7 + 5/4/6 variants | 4 / 4 / 4 | 69 |

### 6.3 Dynamic Party HP Scaling (Pure Domain Rule)
- **Field Mobs**:
  - Player enters dungeon -> Mob max/current HP scales **up immediately** (preserving HP ratio).
  - Player leaves dungeon -> Mob HP scales **down after a 10-second grace delay** (prevents leave/rejoin cheese).
- **Boss Monster**:
  - Scales strictly by the **number of players currently inside the Boss Arena zone** (not the whole dungeon floor).
  - Player count increases -> scales **up immediately**.
  - Player count decreases -> scales **down after 10 seconds**.

### 6.4 Boss Arena Lock, Combat Participation, Revive System & 3-Minute Time Limit
1. **Encounter Start & Barrier Lock**:
   - **Only players currently inside the Boss Arena zone** participate in the encounter (`encounterParticipants`).
   - **Arena Collision Barrier activates** around the Boss Arena so participants cannot walk out mid-fight (and outsiders cannot interfere).
2. **Boss Encounter Time Limit (`BossTimeLimitSec = 180`s / 3 Minutes — B1F–B15F Only)**:
   - Applies to standard **B1F–B15F** dungeon bosses (excluded from `Tutorial` Buff Chick and Field Mob zones).
   - Starts ticking the moment the boss **acquires its first aggro target** (`bossEncounterActive` + first `bossMainTargetUserId` after intro freeze) and is displayed live on the Boss HUD (`MM:SS`).
   - When **`<= BossTimeWarnThresholdSec` (`10`s)** remain, the timer turns **red** and plays a warning SFX (`BossTimerWarn`) every second.
   - If the timer reaches `00:00` before the boss dies, the encounter fails: all participants (alive or downed) are moved out to `BossEntrance`, HP restored to 100%, barrier unlocks, and the boss resets cleanly.
3. **Boss Arena Downed & In-Dungeon Revive System (B1F–B15F Only)**:
   - **Scope**: Standard B1F–B15F Boss Arenas only. Field Mob deaths continue respawning immediately at `DungeonEntrance`, and Tutorial deaths continue respawning at `TutorialStart`.
   - **Revive Allowance (Per-Player, Reset Per Boss Encounter)**:
     - **Standard Players**: Up to **`BossFreeReviveMaxCount` (`2`)** in-dungeon revives per boss encounter (resets whenever the boss resets or a new dungeon instance starts).
     - **Active Monthly Boost Players**: **Unlimited (`∞`)** in-dungeon revives (bounded naturally by the 3-minute encounter timer).
     - Remaining revive count is displayed on the Boss HUD (`2/2`, `1/2`, `0/2`, or gold `∞` for Monthly Boost).
   - **Downed (KO) State Instead of Forced Respawn**:
     - Taking lethal damage inside a B1F–B15F Boss Arena puts the hunter into a **Downed** state (HP clamped to `0`, knocked-out pose, controls locked, removed from boss aggro/damage, still counted in `bossZonePlayers` / `encounterParticipants` so boss HP scaling does not fluctuate and solo/party encounters do not immediately reset).
     - While all remaining participants in the arena are Downed (including Solo), the boss cancels/finishes its current swing and returns to idle/center standby without resetting until everyone revives outside or the timer expires.
   - **Death Overlay Choices & Monetization Upsell**:
     - **`Revive in Dungeon` (`던전내 부활`)**: Enters a **`BossReviveCooldownSec` (`10`s)** countdown defined in `ConstDataSheet.xlsx`, showing live remaining seconds before enabling. If free revives are exhausted (`0/2`) and Monthly Boost is inactive, the button displays the **Monthly Boost purchase upsell (`299 R$ — Unlimited Revive`)**; completing purchase immediately unlocks `Revive in Dungeon` in the same downed session (respecting the remaining 10s cooldown if not yet elapsed).
     - **`Revive Outside` (`던전밖 부활`)**: **Immediately clickable** upon death (no 10s wait). Exits the boss encounter, restores HP to 100%, teleports to `BossEntrance`, and removes the player from `bossZonePlayers` & `encounterParticipants`.
     - **AFK Auto-Timeout (`BossReviveDecisionTimeoutSec = 30`s)**: If a downed player makes no choice within `30`s after the 10s cooldown finishes, they are automatically moved to `Revive Outside` to prevent party soft-locks.
   - **In-Dungeon Revive Execution & Post-Revive State**:
     - Spawns the hunter at a **safe arena position opposite the boss** (near the arena perimeter/entrance side, away from active boss hazards) with **`BossReviveInvulnSec` (`3`s) invulnerability**.
     - Restores **HP to `100%`**, **preserves Right-lane Buff Shrine buffs**, and **resets Combat Gauge (`Special Q`) and Full-Charge Overdrive buff**.
   - **Clear Reward Protection**: If surviving party members defeat the boss while a participant is Downed (awaiting in-dungeon revive), the downed participant automatically recovers and **receives full Boss Clear rewards** (Capture Cage, drops, EXP, Gold). Players who already chose `Revive Outside` are excluded from participants as before.
4. **Arena Reset / Unlock**:
   - When **0 participants remain in the Boss Arena** (all participants chose `Revive Outside`, timed out, or left the floor) OR the **3-minute encounter timer expires**, the **Collision Barrier deactivates** and the boss resets (including all players' encounter revive counts).

---

## 7. Monster Hunter: World Style Boss Combat Spec

- **Normal Field Mobs vs. Dungeon Bosses**:
  - **Field Normal Mobs**: All hits deal uniform damage regardless of hit location (`FieldMobDomain.applyPlayerCleave`; no part break, stun, or knockdown thresholds).
  - **Dungeon Bosses**: Full Monster Hunter: World part-based hitzones, conditional crowd-control accumulation, 3-part restraint-seal destruction, and multi-part volume hit detection.
- **R15 Ground-Level Head-Sniping Silhouette & Rig**:
  - Because hunters fight on the ground using standard **Roblox R15** characters (without jumping to reach heads), Boss monsters enter a **hunched-forward gorilla-walk beast posture** whose upper torso leans forward so the **`Head` weak-point hitbox sits naturally in front at ground weapon-swing height (`3.5–5.5` studs)**, while **`Back` stays elevated (`6+` studs)** out of standing melee reach until the boss is knocked down.
  - Built on **R15 + welded/Motor6D Hitbox parts** (`docs/ASSET_SPEC.md`) that follow animations accurately during lunges, stuns, and knockdowns.
- **Part-Based Damage, Conditional Stun/Knockdown & 3-Part Restraint-Seal Destruction**:
  - **No Dismemberment / No Part Shrinking**: Boss meshes remain intact (preserving R15 joint integrity). Instead, **3 breakable parts** carry visually distinct **Restraint / Seal VFX** that shatter and disappear upon break:
    1. **`Head` (Weak, `1.5x` | Breakable + Stun Channel)**: Features an **orbiting laurel/rune headband ring VFX in front of the forehead** (independent of ears). **Only `Head` hits (`StunMult = 1.0`) accumulate `StunDamage`** (blocked while already `Stunned`). Breaking `Head` shatters the headband VFX, triggers heavy stagger, weakens head/charge patterns, and grants party-wide break rewards.
    2. **`Back` (Armored `0.75x` -> Broken `1.25x` | Breakable)**: Features heavy **X-shaped dorsal chains / armor rune VFX** (visually distinct from the forehead ring even in hunched gorilla posture). Primarily reachable by melee when the boss is **Knocked Down** (or by ranged `Staff`), softening its hitzone after break and weakening/disabling slam/AoE patterns.
    3. **`Tail` (Normal, `1.1x` | Breakable)**: Features **tail shackle ring + mist VFX**. Breaking `Tail` shatters the shackle VFX and seals or weakens tail sweep patterns (`RequiredUnbrokenPart` / `WeakenedByBrokenPart`).
    4. **`Leg` (`Part_LegL` + `Part_LegR` | Normal, `1.0x` | Non-Breakable Knockdown Channel)**: `BreakThresholdRatio = 0` (no seal VFX or break reward). **Only `Leg` hits (`KnockdownMult = 1.0`) accumulate `KnockdownDamage`** (blocked while already `KnockedDown`), tripping the boss flat onto the floor to expose `Head` and `Back`.
- **Visceral Part-Break Stagger Package (호쾌한 대경직 연출)**:
  - Whenever `Head`, `Back`, or `Tail` breaks:
    1. Immediately **interrupts/cancels** the boss's active attack pattern into a **`PartBreak` stagger phase** (`1.5–2.0s`).
    2. Fires a heavy **hitstop freeze (`0.08–0.12s`)**, shatter explosion VFX (`VFX_Boss_PartBreak`), chain/seal shatter SFX (`BossPartBreak`), and heavy camera shake.
    3. Disables that part's restraint VFX (`BreakFx` off) without resizing the mesh, broadcasts a break banner/toast, and awards **bonus break materials to ALL active encounter participants** (not just the last hitter).
- **R15 Multi-Part Volume (Overlap) Hit Detection & Multi-Hit Tick Re-Evaluation**:
  - **1 Hit = 1 Part Max**: Even when a wide weapon swing (e.g., Greatsword) overlaps `Head`, `Torso`, `Back`, and `Tail` simultaneously, the hit resolves against **exactly one winning part** — never multi-hitting the same boss on a single strike.
  - **Balanced Priority Weighting**: Among parts intersecting the attack's 3D volume, **3D proximity to the attacker's facing ray / strike center** carries primary weight (`~75–80%`), while **unbroken break-parts and front weak-points** receive a moderate tie-breaker bonus (`~15–20%`) so players aiming intentionally at `Leg` are never pulled away onto `Head`.
  - **Multi-Hit Skills (e.g., Whirlwind / DualBlades / TCS)**: Moves with `HitCount > 1` (e.g., a `1.0s` 3-hit advancing whirlwind ticking every `0.333s`) re-evaluate the overlapped target part at **each individual hit tick's live position** (`attackSerial` + `hitIndex = 1..HitCount` validated authoritatively on the server).
- **Distinct Grounded States (`Stun` vs `Knockdown` vs `PartBreak`)**:
  - **Stun State (`Stun_Enter` -> `Stun_Loop` -> `Stun_Exit`)**: Triggered by `Head` hits reaching `StunThreshold`. Boss drops its head low (`2.5–4.0` studs) in a dizzy/reeling crouching posture on its feet/knuckles for `StunDurationSec`.
  - **Knockdown State (`Knockdown_Enter` -> `Knockdown_Loop` -> `Knockdown_Exit`)**: Triggered by `Leg` hits reaching `KnockdownThreshold`. Boss topples **completely onto its side/floor** (`1.5–3.5` studs) thrashing on the ground for `KnockdownDurationSec` — exposing `Head`, `Back`, and `Tail` to full melee punishes.
  - **PartBreak Stagger (`PartBreak`)**: Short dramatic recoil/stagger triggered immediately when a restraint seal shatters.
- **Dynamic Pattern & Mutual Charge Combat (`BossPatternDataSheet.xlsx`)**:
  - Boss patterns specify exact **lunge/charge movement windows** (`MoveDist`, `MoveStartSec..MoveEndSec`, `TrackStopSec`), **telegraph geometry** (`TelegraphShape`, `HitboxRange`, `HitboxWidth`), **player launch/knockdown impact** (`ImpactType`, `KnockbackDist`, `LaunchHeight`), **enrage scaling** (`EnrageHpRatio`), and **part-break hooks** (`RequiredUnbrokenPart`, `RequiredBrokenPart`, `WeakenedByBrokenPart`, `BrokenDamageMult`, `BrokenRangeMult`).
- **Four Damage Channels (Weapon-Differentiated)**:
  1. **Damage**: Reduces Boss HP (`BaseDamage × MotionValue × HitZoneMult` or `BrokenHitZoneMult`).
  2. **StunDamage**: Weapon/move-specific (`Hammer` excels) — accumulates toward `StunThreshold` **multiplied by `part.StunMult`** (`Head = 1.0`, others `0`).
  3. **KnockdownDamage**: Weapon/move-specific — accumulates toward `KnockdownThreshold` **multiplied by `part.KnockdownMult`** (`Leg = 1.0`, others `0`).
  4. **PartBreakDamage**: Accumulates per breakable seal part (`Head`, `Back`, `Tail`) -> triggers **Part Break** (stagger package + restraint VFX shatter + hitzone shift + pattern weakening/sealing + party-wide bonus loot).

---

## 8. Development Milestones (Antigravity -> Cursor Ticket Roadmap)

| Milestone | Scope | Pure Logic + Lune Verification First |
|---|---|---|
| **M1 — Economy & Core Persistence** | BigNumber formatter (`10^200`), PlayerProfile save (`DocumentService`), Pen capture cage taming & auto-gold loop, Training Dummy mastery & upgrades | `BigNumberRules`, `PenRules`, `MasteryRules`, `FacilityRules` + `tests/sim/IdleProgression.spec.luau` |
| **M2 — Combat Action Core** | 4 Weapon configs, Combo/Charge/Cancel/Input Buffer FSM, Attack Movement math, Soft Aim Assist, Combat Gauge, Skill Tree modifiers | `CombatActionFSM`, `WeaponMoveRules`, `SkillTreeRules`, `DamageRules` |
| **M3 — Equipment & Hunter Progression** | Hunter Level EXP/unlocks, Crafting rules, 8-Part Armor + 2/4-Set bonus resolver, 5-Slot Boss Accessory roll generator | `EquipmentRules`, `SetBonusRules`, `CraftingRules`, `AccessoryRollRules` |
| **M4 — Vertical Dungeon & Boss FSM** | 12-player Lobby PVP state, 4-player B1F–B15F dungeon session, 10s delayed HP scaling, Boss Arena barrier & respawn FSM, Weighted Random Target Selection, 4-axis Boss damage (HP/Stun/Knockdown/PartBreak) | `DungeonScalingRules`, `BossArenaFSM`, `TargetSelectionRules`, `BossCombatFSM` + `tests/sim/BossTimelines.spec.luau` |
| **M5 — Roblox Adapters, Tripo/NoCapMoCap & Polish** | Thin Server/Client adapters, `UnitMotionCodec` mob sync, `SoundVoiceBudget`, HUD + Localization (`EN`/`KO`), Atlases (`ItemIcons`/`MonsterIcons`), Studio smoke tests | `scripts/verify.ps1` + Studio verification checklist |
| **V1 Production Phases (Phase 0–6)** | See `docs/ROADMAP_V1.md`: Schema v4, Dummy 5-stud auto-train & Space exit, CarryCage + auto-return + dungeon/PVP lock, Pen owner sign/tier prefab/roam/Best Deploy/Dismantle, Boss drop Lobby broadcast, Zone 1 balance & map, Combat CC, real 3D/Anim/VFX/Atlas assets, Production UI & Onboarding | `scripts/verify.ps1` + Lune Balance Sims (`tests/sim/`) |


## Gymnimals training partners (TASK-155–160)

All encounters from Tutorial through B15 begin with paired dumbbells. The boss keeps the pair for the entrance flex and drops the pose before fighting. Only Tail breaks. A new boss Capture Cage guarantees the defeated species, while grade retains its acquisition roll. The tamed boss loses the pride tail. Larger grades grow taller in the Pen. Normal partners retain their original scale.

The Pen is 50 × 130 studs, expanding away from the lobby. At every level up to one boss curls toward the cages for 5–10 reps and one squats toward the entrance for 10–20. Free stations have equal selection probability. Rest lasts 30–60 seconds before eligibility. Workouts have no income modifier. Partners steer around exercise areas and allow soft contact.
