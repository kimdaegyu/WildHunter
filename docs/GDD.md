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

### 3.3 Pen (울타리) & Tiered Capture Cages (등급별 포획 케이지)
*(Internal schema/table names such as `EggDataSheet.xlsx`, `penEggs`, and `HatchSeconds` are retained for save compatibility; all player-facing presentation uses Capture Cages and Beast Taming.)*

1. Defeat dungeon mobs/bosses to acquire **Capture Cages (포획 케이지)**.
2. Place a Capture Cage inside the player's **Pen** in the 1F Lobby.
3. Wait for the cage's taming timer (`HatchSeconds`, reduced by Pen upgrades).
4. When ready, the **player clicks/interacts with the Capture Cage** to open & tame the beast — the beast receives a **Grade (1–5)**:
   - Choose to **Deploy in Pen** (if slot available) or **Store in Inventory**.
5. Deployed beasts inside the Pen **automatically generate Gold** over time (`PenGoldPerSec × Grade.PenGoldMult × PenGoldMult`).
   - **Offline Gold Cap**: Gold continues accruing while offline up to **`OfflineGoldCapHours` (default 12h, tunable in `ConstDataSheet`)** and is presented in a claim popup on rejoin.
6. Spend Gold to upgrade **Pen Level** (more beast slots, higher gold/sec multiplier, faster tame speed).

#### Capture Cage Visual Progression (Wood → Iron → Beast Bone & Rune)
Higher-grade Capture Cages use visibly sturdier construction materials and emit intensifying grade-colored aura & smoke seeping out from between the cage bars:

| GradeId | Tier | Cage Material & Silhouette | Aura / Smoke Through Bars |
|---|---|---|---|
| `1` | **Common** | **Wooden Cage** (나무 케이지 — rough timber bars & rope bindings) | Subtle dust/breath puffs; occasional rattle |
| `2` | **Rare** | **Iron Cage** (철제 케이지 — riveted iron bars & padlock) | Cool blue (`#3B82F6`) mist/smoke seeping between bars |
| `3` | **Epic** | **Heavy Forged Iron & Chain Cage** (강화 철제·사슬 케이지 — thick forged bars & binding chains) | Violet (`#A855F7`) aura particles & dense smoke drifting out |
| `4` | **Legendary** | **Beast Bone & Rune Cage** (괴수 뼈·룬 케이지 — giant rib-bone bars & carved rune pillars) | Golden (`#F59E0B`) glowing runes + heat smoke & embers venting through bars |
| `5` | **Mythic** | **Sovereign Bone & Abyssal Rune Cage** (고대 괴수 뼈·신화 룬 케이지 — horned bone frame + floating rune seals) | Intense crimson (`#EF4444`) rune core + swirling aura & dark smoke pouring out of the bars |

### 3.4 Training Dummy (목각인형) & Weapon Mastery
- Positioned directly **in front of each player's Pen entrance** in the 1F Lobby.
- Attacking the Training Dummy increases **Weapon Mastery** for the currently equipped weapon type (`Greatsword`, `Hammer`, `DualBlades`, `Staff`), granting permanent `+N%` damage scaling for that weapon.
- Spend Gold to upgrade **Training Dummy Level** (higher Mastery gain per hit).

### 3.5 Hunter Level
- Gained by defeating dungeon mobs and bosses (**Hunter EXP**).
- Unlocks:
  1. Higher-tier **craftable Armor Parts**.
  2. Access to deeper **Dungeon Floors (B1F–B15F)**.

---

## 4. Combat, Weapons, Skills & Action Feel

### 4.1 Core Stats (Clean 3-Stat Foundation)
| Stat | Role |
|---|---|
| **Damage** | Base offensive power scaled by Weapon Mastery %, Motion Value, Set Bonuses, Skill Tree, Weak Points |
| **HP** | Survivability in dungeons, boss arenas, and Lobby PVP |
| **CriRate** | Critical hit probability (capped safely; excess/bonus tuning via skill tree & sets) |

### 4.2 Four Weapon Archetypes (Charge + Combo Action)
| Weapon | Range / Style | Combat Identity | Specialty |
|---|---|---|---|
| **Greatsword (대검)** | Melee | Heavy committed slashes & multi-stage charge | Highest single-hit Damage & PartBreak |
| **Hammer (해머)** | Melee | Charging swings & crushing finishers | Highest **StunDamage** & Knockdown |
| **DualBlades (쌍검)** | Melee | Rapid multi-hit combos & agile dashes | Fastest **Combat Gauge** build & high CriRate synergy |
| **Staff (마법봉)** | Ranged / Casting | Spell casting, charged AoE & elemental bursts | Safe positioning & fast Hack-and-Slash mob clear |

### 4.3 Control Scheme & Combat Gauge
*PC default bindings preserve Right Click (`RMB`) for Roblox camera rotation; Mobile automatically maps identical actions to on-screen touch buttons.*

| Input (PC Default) | Action | Core Rule |
|---|---|---|
| **Left Click (Tap)** | Normal Attack | Chains weapon combo; builds **Combat Gauge**; has recovery delay |
| **Left Click (Hold)** | Heavy / Charge Attack | Charges power tiers; builds high **Combat Gauge**; **can be cancelled**; has recovery delay |
| **Space** | Dodge (Roll) | Grants i-frames (`IFrameStart`..`IFrameEnd`); cooldown reduced via Skill Tree |
| **Q** | Special Attack | Consumes **Combat Gauge** for signature burst/finisher |
| **E** | Active Skill 1 | Cooldown-based; weapon-specific Attack Movement |
| **R** | Active Skill 2 | Cooldown-based; weapon-specific Attack Movement |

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
7. **Recovery (후딜레이)**: Every attack ends with a defined recovery window (`DodgeCancel` marker allows skilled players to cancel early into dodge).
8. **Soft Aim Assist**: Gentle cone/range aim correction toward nearby enemies on attack start so casual Roblox players land hits comfortably.
9. **Weighted Random Target Selection (AI)**: Enemies and bosses select targets using weighted probability (e.g., base weight + recent damage/threat + proximity weight) rather than pure deterministic closest-target kiting.

---

## 5. Equipment & Parts System

All equipment categories (**Weapons**, **Armor**, **Accessories**) carry a **5-Grade rating (`GradeId 1..5`)** from `GradeDataSheet`.

| Category | Slots | Acquisition | Grade & Special Mechanics |
|---|---|---|---|
| **Weapons** | 1 active (4 weapon classes) | **Crafting** (Dungeon & Boss mats) | **Random Grade 1–5 roll on craft** scales stats; separate Mastery per weapon class; distinct combo/charge/skill kits |
| **Armor** | **8 Parts**: Head, Torso, Shoulder, Hands(주먹), UpperArm(윗팔), LowerArm(아래팔), Legs(하의), Feet(신발) | **Crafting** (unlocked by Hunter Level) | **Random Grade 1–5 roll on craft** per part scales stats; **2-Set & 4-Set Bonuses** (`4+4` or `4+2+2` hybrid builds!) |
| **Accessories** | **5 Slots**: Ring L, Ring R, Earring L, Earring R, Necklace | **Random drop from Boss Kills** | **Grade 1–5** rolled on drop + random stat rolls (endgame chase loot) |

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

## 7. Monster Hunter Boss Combat Spec

- **Body Silhouette & Rig**: Hunched-forward bipedal monstrous beast built on **R15 + attached Hitbox parts** (see `docs/ASSET_SPEC.md`).
- **Four Damage Channels**:
  1. **Damage**: Reduces Boss HP.
  2. **StunDamage**: Accumulates toward `StunThreshold` -> triggers **Stun** (dazed, high punish window; Hammer excels here).
  3. **KnockdownDamage**: Accumulates toward `KnockdownThreshold` -> triggers **Knockdown** (toppled state, weak points exposed).
  4. **PartBreakDamage**: Accumulates per attachable part (`Horn`, `Tail`, `Arm`, etc.) -> triggers **Part Break** (stagger + visual break + bonus loot/materials + altered attack reach).

---

## 8. Development Milestones (Antigravity -> Cursor Ticket Roadmap)

| Milestone | Scope | Pure Logic + Lune Verification First |
|---|---|---|
| **M1 — Economy & Core Persistence** | BigNumber formatter (`10^200`), PlayerProfile save (`DocumentService`), Pen capture cage taming & auto-gold loop, Training Dummy mastery & upgrades | `BigNumberRules`, `PenRules`, `MasteryRules`, `FacilityRules` + `tests/sim/IdleProgression.spec.luau` |
| **M2 — Combat Action Core** | 4 Weapon configs, Combo/Charge/Cancel/Input Buffer FSM, Attack Movement math, Soft Aim Assist, Combat Gauge, Skill Tree modifiers | `CombatActionFSM`, `WeaponMoveRules`, `SkillTreeRules`, `DamageRules` |
| **M3 — Equipment & Hunter Progression** | Hunter Level EXP/unlocks, Crafting rules, 8-Part Armor + 2/4-Set bonus resolver, 5-Slot Boss Accessory roll generator | `EquipmentRules`, `SetBonusRules`, `CraftingRules`, `AccessoryRollRules` |
| **M4 — Vertical Dungeon & Boss FSM** | 12-player Lobby PVP state, 4-player B1F–B15F dungeon session, 10s delayed HP scaling, Boss Arena barrier & respawn FSM, Weighted Random Target Selection, 4-axis Boss damage (HP/Stun/Knockdown/PartBreak) | `DungeonScalingRules`, `BossArenaFSM`, `TargetSelectionRules`, `BossCombatFSM` + `tests/sim/BossTimelines.spec.luau` |
| **M5 — Roblox Adapters, Tripo/NoCapMoCap & Polish** | Thin Server/Client adapters, `UnitMotionCodec` mob sync, `SoundVoiceBudget`, HUD + Localization (`EN`/`KO`), Atlases (`ItemIcons`/`MonsterIcons`), Studio smoke tests | `scripts/verify.ps1` + Studio verification checklist |
