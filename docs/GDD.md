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

### 1.3 Art Direction, Animal Dungeon Escalation & Seal-Purification Framing
- **Visual Silhouette & Contrast**:
  - **Field Mobs & Purified Pen Companions**: Cute, appealing **Zootopia-inspired bipedal anthropomorphic animals** (`3.5`-head Pixar/Disney 3D proportions, charming non-grotesque shapes, symmetrical compact ears/tails suited for Roblox R15 rigging).
  - **Dungeon Bosses (Frenzied Beast-Mutation Form)**: Corrupted by glowing **Seal / Restraint VFX** (`Head` orbiting laurel/rune crown, `Back` X-chains/rune plates, `Tail` shackle ring + mist) that bulk up their upper torso, shoulders, and forearms into a **hunched gorilla-walk beast silhouette** — keeping a cute-yet-mighty face (optional smooth non-grotesque small horns) while making grounded R15 head-sniping natural.
  - **Purification Framing**: Combat breaks the boss's 3 restraint seals (`Head` / `Back` / `Tail`) to weaken its frenzy and purify it; once tamed via Capture Cage, the purified companion roams the 1F Lobby Pen in its adorable bipedal form.
- **Per-Floor Animal Theme Escalation (B1F–B15F)**:
  - Each floor focuses on one iconic animal species with distinct mob silhouettes + a frenzied giant beast boss, escalating in perceived power and scale as players descend:
    - **B1F (Floor 1)**: **Rabbit / Hare** (토끼 — 3 cute bipedal rabbit field mobs + Frenzied Giant Beast-Rabbit Boss; retains legacy internal prefab/sheet IDs `Mob_MossSlime`, `Mob_FangBoar`, `Mob_CaveStalker`, `Boss_AshWyvern` for zero-break compatibility)
    - **B2F (Floor 2)**: **Fox / Cat** (여우 / 고양이)
    - **B3F (Floor 3)**: **Dog / Wolf** (강아지 / 늑대)
    - **B4F (Floor 4)**: **Boar / Bull** (멧돼지 / 소)
    - **B5F+ (Floor 5+)**: **Bear / Tiger / Lion** and deeper mythic beast tiers (곰 / 호랑이 / 사자 등)

---

## 2. Three-Pillar Core Loop

```text
[1F LOBBY: 12-Player Idle & Social Hub (Optional PVP)]
  • Place Capture Cages in Pen -> tame & release beasts to auto-generate Gold (up to 10^200)
  • Strike Training Dummy at Pen entrance -> Weapon Mastery % increases
  • Spend Gold -> Upgrade Pen (slots/income/tame speed) & Training Dummy (mastery gain)
        │  Stronger Weapon Mastery + Idle Economy
        ▼
[B1F–B15F DUNGEON FIELD: 4-Player Hack-and-Slash]
  • Vertical 500x500x500 stud floors (B1F = Floor 1 .. B15F = Floor 15)
  • Fast mob clearing -> Hunter EXP, Crafting Mats, Tiered Capture Cages
  • Hunter Level Up -> Unlocks higher Armor Parts & deeper Dungeon Floors
        │  Crafted Weapons & 8-Part Armor (2/4-Set) + Boss Access
        ▼
[DUNGEON BOSS ARENA: Skill-Based Monster Hunter Action]
  • Hunched bipedal giant beast (R15 + attached hitboxes)
  • 4 Damage Axes: Damage / Stun / Knockdown / PartBreak
  • Boss Kill & Part Breaks -> Random Accessories (5 slots), Mythic Capture Cages, Boss Mats
        └─────────────────────────────────────────────────────────────▲
```

---

## 3. Idle Growth & Progression System

### 3.1 Big-Number Currency Architecture (Luau 8-Byte `number`)
- **Storage Type**: Native Luau IEEE-754 64-bit `number` (8 bytes, max `~1.79e308`).
- **Design Target**: Supports progression cleanly up to **$100^{100} = 10^{200}$** (`1e200`, safety clamp `1e250` to prevent `math.huge` overflow).
- **Applies To**: `Gold` and per-weapon `Mastery` (damage multiplier `+N%`).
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
- **Weapons & Armor (Crafting Roll)**: Every time a player crafts a Weapon or Armor part, its **Grade (1–5)** is randomly rolled using `CraftGradeWeights` (driving Mythic-chase replayability and material sinks).
- **Accessories (Boss Drop Roll)**: Boss kills drop Accessories with a randomly rolled **Grade (1–5)** (`GradeWeights`) plus rolled combat stats (`Damage`, `HP`, `CriRate`) multiplied by `Grade.EquipStatMult`.
- **Instance Storage**: Tamed beasts, weapons, armor parts, and accessories are stored as individual instances carrying `{ templateId, gradeId, ... }`.

### 3.3 Pen (울타리), Tiered Capture Cages & Beast Dismantling
*(Internal schema/table names such as `EggDataSheet.xlsx`, `penEggs`, and `HatchSeconds` are retained for save compatibility; all player-facing presentation uses Capture Cages and Beast Taming.)*

1. **Boss Capture Cage Carry & Auto-Return Loop**:
   - Defeating a dungeon **Boss** can award a **Capture Cage (포획 케이지)** in addition to instant-loot items.
   - Upon receiving a Capture Cage from a boss, the player enters the **`CarryingCage`** state (visually holding the cage overhead with both hands via `Player_CarryCage_Idle` / `Player_CarryCage_Walk`).
   - While in `CarryingCage` inside a dungeon, **all dungeon mobs & bosses cease targeting/damaging the player** (aggro clear + damage immunity), and the player **automatically returns to the 1F Lobby** after a short celebration delay (`CageCarryAutoReturnDelaySec`).
   - Back in the 1F Lobby, `CarryingCage` persists until the player **places the cage into an open Pen Capture Cage slot** (`penEggs`) **or stores it into the Cage Inventory** (`cageInventory`).
   - **Safety Persistence**: If the player disconnects while `CarryingCage`, the carried cage is saved in `PlayerProfile.carryingCage` (Schema v4) and restored in the 1F Lobby on rejoin so no boss reward is ever lost.
   - **Entry & PVP Lock**: While a player is in **`CarryingCage`** OR their **Cage Inventory is full** (`#cageInventory >= CageInventoryMaxSlots`), the player **cannot enter any Dungeon** and **cannot toggle Lobby PVP On**.
2. **Pen Visuals, Floating Owner Portrait, Signboard Upgrade, Roaming & Hatching**:
   - High above each player's Pen center floats a **circular Roblox avatar headshot portrait + username (`OwnerAvatarBillboard`, stud-scaled `BillboardGui`)** visible across the 1F Lobby so players can spot their Pen from a distance.
   - Mounted beside the Pen entrance (`FenceFrontLeft`) is a **3D Pen Upgrade Signboard (`PenUpgradeSign`)** with an interactive clickable **`SurfaceGui` button** (showing `Lv.X > Lv.Y` and Gold cost; Emerald when affordable, Crimson when unaffordable, Neutral when MAX) — clicking directly upgrades the Pen.
   - As Pen Level crosses tier thresholds, the Pen fence/structure swaps its visual prefab (`PenPrefabName` in `FacilityUpgradeDataSheet`).
   - Place a Capture Cage into a Pen slot -> wait for `HatchSeconds` (reduced by `PenHatchSpeedMult`) -> cage opens with VFX/animation and grants a **5-Grade (1–5) Tamed Beast**.
   - Deployed beasts **roam autonomously inside the Pen bounds** (`PenBoundsMin`..`PenBoundsMax`) and **generate Gold every 1 second** (`PenGoldPerSec × Grade.PenGoldMult × PenGoldMult`) with clear per-second income feedback (`+Gold/s`).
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

### 3.4 Training Dummy (목각인형) Auto-Training & Weapon Mastery
- Positioned directly **in front of each player's Pen entrance** in the 1F Lobby.
- **Auto-Training Zone (`DummyAutoRadiusStuds = 5` studs)**:
  - Walking into the **5-stud circular zone** around the base of the owner's Training Dummy automatically snaps/faces the player toward the dummy and begins **continuous auto-attacking** (playing weapon swing animations + hit VFX/SFX).
  - Each auto-hit grants **Weapon Mastery** for the currently equipped weapon class (`Greatsword`, `Hammer`, `DualBlades`, `Staff`), permanently scaling its damage (`+N%`).
  - While auto-training, the HUD displays the live **Mastery gain per second** (`+X/s` / `+X%/s`).
- **Jump-to-Exit (`Space`)**:
  - Pressing **Space (Jump)** during auto-training immediately stops auto-attacking and **repositions the player 5 studs to the right of the Training Dummy** (`DummyExitOffsetRightStuds = 5`, relative to the dummy's facing right vector) so the player exits cleanly without re-triggering the 5-stud zone.
- **Signboard Gold Upgrade (`DummyUpgradeSign`)**: A freestanding 3D signboard stands directly beside the Training Dummy (outside the 5-stud auto-train ring on the left `-X` side so it never blocks the `+X` Space-exit lane), displaying `Lv.X > Lv.Y` and a clickable **`SurfaceGui` Gold button** (Emerald/Crimson/MAX) to upgrade **Training Dummy Level** (higher Mastery gain per hit/second).

### 3.5 Hunter Level & Monster Rewards
- Defeating dungeon mobs and bosses awards both **Hunter EXP** and **Gold** (`HunterExp`, `GoldDrop` in `MonsterDataSheet.xlsx`).
- Hunter Level Up unlocks:
  1. Higher-tier **craftable Armor Parts** and **Weapons**.
  2. Access to deeper **Dungeon Floors (B1F–B15F)**.
  3. **Skill Points** for the combat Skill Tree.

---

## 4. Combat, Weapons, Skills & Action Feel

### 4.1 Core Stats (Clean 3-Stat Foundation)
| Stat | Role |
|---|---|
| **Damage** | Base offensive power scaled by Weapon Mastery %, Motion Value, Set Bonuses, Skill Tree, Weak Points |
| **HP** | Survivability in dungeons, boss arenas, and Lobby PVP |
| **CriRate** | Critical hit probability (capped safely; excess/bonus tuning via skill tree & sets) |

### 4.2 Four Weapon Archetypes (Monster Hunter: World Action Benchmark)
Combat targets **Monster Hunter: World** tactile action feel — deliberate positioning, head-sniping weak points from the ground, mutually charging clashes, heavy hitstop, and risk-reward charge/tackle counters.

| Weapon | Range / Style | Combat Identity | Specialty |
|---|---|---|---|
| **Greatsword (대검)** | Melee *(Primary Benchmark)* | MHW-style **3-stage Charged Slash chain** (Charged Slash -> Strong Charged Slash -> True Charged Slash), **Shoulder Tackle** (super-armor damage reduction + stun + charge-step skip), heavy **Hitstop**, & forward commitment | Highest single-hit Damage, PartBreak, & counter-punish burst |
| **Hammer (해머)** | Melee | Charging swings & crushing finishers | Highest **StunDamage** & Knockdown |
| **DualBlades (쌍검)** | Melee | Rapid multi-hit combos & agile dashes | Fastest **Combat Gauge** build & high CriRate synergy |
| **Staff (마법봉)** | Ranged / Casting | Spell casting, charged AoE & elemental bursts | Safe positioning & fast Hack-and-Slash mob clear |

### 4.3 Control Scheme, Jump Separation & Combat Gauge
*PC default bindings preserve Right Click (`RMB`) for Roblox camera rotation and `Space` for native Roblox Jumping; Mobile automatically maps identical actions onto an ergonomic two-hand Touch layout (Left Thumbstick + Right-Thumb Radial Arc with dedicated Jump button).*

| Input (PC Default) | Action | Core Rule |
|---|---|---|
| **Left Click (Tap)** | Normal Attack | Chains 3-hit weapon combo (`Normal1 -> Normal2 -> Normal3`); builds **Combat Gauge**; `Normal3` unlocks immediate post-hit skill cancel (`E / R / Q`) |
| **Left Click (Hold)** | Heavy / Charge Attack | Charges power tiers (`Charge1..3` for Greatsword, `Charge1..2` for Hammer/DualBlades/Staff); **can be cancelled** via Dodge/Tackle; full-charge hit activates **Overdrive Buff** (`WeaponDataSheet`) & unlocks immediate post-hit skill cancel (`E / R / Q`) |
| **LeftShift** | Dodge (Roll) | Grants i-frames (`IFrameStart`..`IFrameEnd`); cooldown reduced via Skill Tree; cancels charge/recovery (`DodgeCancelSec`) |
| **Space** | Jump | Native Roblox jump for terrain traversal, Dummy auto-train exit, and **future Boss jump-dodgeable shockwave/low-sweep patterns**. **Bidirectional Air-Lock**: no attacks, skills, tackle, or dodge while airborne; no jumping during active attack/charge/dodge/CC frames (prevents jump-cancel exploits) |
| **C** | Shoulder Tackle | Greatsword super-armor counter & charge-step skip (`Charge1 -> Charge2 -> Charge3`) |
| **Q** | Special Attack | Consumes **Combat Gauge** *(gauge is gained only on confirmed hits; it is spent the moment Q is used, hit or whiff — server-authoritative, `TASK-063`)* for signature burst/finisher; triggers enhanced **OVERDRIVE FINISH!** presentation when landed while Full-Charge Buff is active |
| **E** | Active Skill 1 | Cooldown-based **long-range gap-closer / dash strike** (`18–22` studs melee; stops cleanly in front of Boss via Target Soft-Stop) |
| **R** | Active Skill 2 | Cooldown-based **advancing multi-hit AoE cleave** (`15–18` studs, `HitCount = 2–3`, up to `16` field targets) |

### 4.4 Skill Tree
- Modifies combat tempo and build specialization:
  - Attack Speed (`+X%`), Charge Time Reduction (`-X%`), Damage (`+X%`), Dodge Cooldown Reduction (`-X%`), Gauge Gain, Crit Bonus, etc.

### 4.5 Action Feel Contract (9 Non-Negotiable Mechanics)
Every player attack and skill implements these deterministic rules (modeled in Pure Luau + bound to NoCapMoCap Keyframe Markers in `docs/ASSET_SPEC.md`):
1. **Attack Movement**: Attacks and skills move the character forward/along the attack direction according to per-motion distance/curve data.
2. **Per-Combo Direction Change**: Character may re-orient toward input/camera direction **only at the transition into the next combo step**.
3. **Direction Lock During Attack**: Facing direction locks once the active swing starts.
4. **Free Movement Restriction During Attack**: Standard WASD walking is disabled during active attack frames; movement comes solely from Attack Movement (or Dodge Cancel).
5. **Input Buffering**: Attack/Dodge/Skill inputs pressed near the end of an attack window (e.g. last `0.20s`) are buffered and fire immediately on window open.
6. **Charge Attack Cancel**: Holding a charge can be cleanly cancelled (via Dodge/Cancel input) without suffering full recovery.
7. **Recovery (후딜레이) & Unconditional Post-Hit Skill Cancel (`HitEndSec`)**: Every attack ends with a defined recovery window (`DodgeCancel` marker allows skilled players to cancel early into dodge). To fuse Diablo-style Hack-and-Slash chaining with MHW combat weight, **unconditional immediate skill cancel opens right at `HitEndSec`** (immediately after the active hit window `HitStartSec..HitEndSec` ends) along the following Full-Combo matrix:
   - **`Normal3` (3rd finisher ONLY — NOT `Normal1`/`Normal2`)** -> `Skill1 (E)` / `Skill2 (R)` / `Special (Q)`
   - **Max-Charge (`Greatsword: Charge3`, `Hammer/DualBlades/Staff: Charge2`)** -> `Skill1 (E)` / `Skill2 (R)` / `Special (Q)`
   - **`Skill1 (E)`** -> `Skill2 (R)` / `Special (Q)`
   - **`Skill2 (R)`** -> `Skill1 (E)` / `Special (Q)`
   - **`Special (Q)`** -> `Skill1 (E)` / `Skill2 (R)`
   - *(Existing `Dodge` and Greatsword `Tackle` cancel windows remain unchanged.)*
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
2. **Super-Armor / Tackle (슈퍼아머 태클)**: Moves with an active `SuperArmor` window (e.g., Greatsword Shoulder Tackle) resist `Hitstun`/`Launch`/`Knockdown` while reducing incoming damage (`SuperArmorDmgMult`), letting skilled players shoulder-check through a boss lunge to punish the head.
3. **Hitstun / Flinch (`Hit`)**: Brief recoil on light attacks (interrupts light startup; ignored during super-armor or boss hyper-armor).
4. **Launch / Knockback (`Launch`)**: Heavy boss charges, tail sweeps, or slams send the hunter flying backward/upward along the impact vector (`KnockbackDist`, `LaunchHeight`).
5. **Knockdown (`Knockdown`) -> Getup (`Getup`)**: Target lands downed on the ground for `DownDurationSec`, then rises with brief **Getup i-frames** so players cannot be stunlocked on wakeup.

---

## 5. Equipment, Inventory, Drops & Dismantling

All equipment categories (**Weapons**, **Armor**, **Accessories**) carry a **5-Grade rating (`GradeId 1..5`)** from `GradeDataSheet`.

| Category | Slots | Acquisition | Grade & Special Mechanics |
|---|---|---|---|
| **Weapons** | 1 active (4 weapon classes) | **Crafting** (Dungeon & Boss mats) | **Random Grade 1–5 roll on craft** scales stats; separate Mastery per weapon class; distinct combo/charge/skill kits |
| **Armor** | **8 Parts**: Head, Torso, Shoulder, Hands(주먹), UpperArm(윗팔), LowerArm(아래팔), Legs(하의), Feet(신발) | **Crafting** (unlocked by Hunter Level) | **Random Grade 1–5 roll on craft** per part scales stats; **2-Set & 4-Set Bonuses** (`4+4` or `4+2+2` hybrid builds!) |
| **Accessories** | **5 Slots**: Ring L, Ring R, Earring L, Earring R, Necklace | **Random drop from Boss Kills** | **Grade 1–5** rolled on drop + random stat rolls (endgame chase loot) |

### 5.1 Production Inventory Structure
- **Equipment & Material Inventory**: Stores crafted Weapons, 8-Part Armors, 5-Slot Accessories (each with optional `locked` flag), and stackable Crafting Materials.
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
    - `LobbyPlotSideLength` (default `44` studs): side length of each square player Pen plot.
    - `LobbyPlotDummyOffset` (default `28` studs): distance from the plot center toward `(0, 0)` where the **Training Dummy** stands in front of the Pen entrance, also **facing `(0, 0)`**.
  - Built from a **single master prefab (`PlayerPlotTemplate`)** cloned into all 12 computed CFrame slots at runtime.
- **Opt-in PVP Zone**:
  - Each player has a **PVP On / Off** toggle.
  - **PVP Off**: Weapon is visually sheathed on the player's **back**; player cannot deal or take PVP damage.
  - **PVP On**: Weapon is held in **hand**; player can duel other `PVP On` players in the 1F Lobby.

### 6.2 Vertical Dungeons (B1F–B15F, Up to 4 Players / Dungeon)
- **Vertical Spatial Layout**:
  - 15 floors stacked vertically beneath the 1F Lobby.
  - Each dungeon occupies a **`500 × 500 × 500` stud** volume (`B1F = Floor 1`, `B2F = Floor 2`, ..., `B15F = Floor 15`).
  - Up to **4 players** per dungeon instance/floor.
- **Floor Zone Flow (Zone 1 / B1F Production Standard)**:
  1. **Warp Arrival Point (워프 지점)**: Safe spawn pad where players enter from the 1F Lobby portal (and respawn if defeated in the mob field).
  2. **Field Mob Hunting Zone (잔몹 사냥터)**: Hack-and-Slash farming ground with Zone-specific normal mobs (`MobPool`) awarding Hunter EXP, Gold, and crafting materials.
  3. **Boss Entrance Zone (보스몬스터 입구 지역)**: Distinct staging threshold with Boss Gate visuals, boss info/drop preview, and respawn location for players defeated inside the Boss Arena.
  4. **Boss Arena (보스몬스터 지역)**: Enclosed combat arena with collision barrier lock during active boss encounters.
- **Spawning**:
  - Both **Field Mobs (Hack-and-Slash)** and the floor's **Boss Monster (Action)** respawn on floor timers.

### 6.3 Dynamic Party HP Scaling (Pure Domain Rule)
- **Field Mobs**:
  - Player enters dungeon -> Mob max/current HP scales **up immediately** (preserving HP ratio).
  - Player leaves dungeon -> Mob HP scales **down after a 10-second grace delay** (prevents leave/rejoin cheese).
- **Boss Monster**:
  - Scales strictly by the **number of players currently inside the Boss Arena zone** (not the whole dungeon floor).
  - Player count increases -> scales **up immediately**.
  - Player count decreases -> scales **down after 10 seconds**.

### 6.4 Boss Arena Lock, Combat Participation & Respawn Rules
1. When Boss combat starts:
   - **Only players currently inside the Boss Arena zone** participate in the encounter.
   - **Arena Collision Barrier activates** around the Boss Arena so participants cannot walk out mid-fight (and outsiders cannot interfere).
2. **Player Death & Respawn**:
   - Die **inside Boss Arena** -> Respawn at the **Boss Arena entrance** (outside/threshold).
   - Die **outside Boss Arena** (in Field Mob zone) -> Respawn at the **Dungeon entrance**.
3. **Arena Reset / Unlock**:
   - When **0 players remain inside the Boss Arena**, the **Collision Barrier deactivates** and the boss resets.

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
  2. **StunDamage**: Weapon/move-specific (`Hammer` & `Greatsword Tackle` excel) — accumulates toward `StunThreshold` **multiplied by `part.StunMult`** (`Head = 1.0`, others `0`).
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
