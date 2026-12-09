# WildHunter — M5 Roblox Studio Playtest & Asset Integration Checklist

Use this checklist once `TASK-023` passes `scripts/verify.ps1` to verify the full end-to-end **HUNT & TAME: Wild Beasts (`WildHunter`)** vertical slice in Roblox Studio.

---

## 0. Preflight Sync
1. Run content & automated test verification in workspace root (`d:\WildHunter`):
   ```powershell
   powershell -ExecutionPolicy Bypass -File scripts/verify.ps1
   ```
   Confirm `VERIFY OK (stylua + selene + content-check + lune)`.
2. Start Rojo server:
   ```powershell
   rojo serve default.project.json
   ```
3. Open Roblox Studio → Connect Rojo plugin (`localhost:34872`) → Verify no errors in Output during Play Solo / Local Server (2 players).

---

## 1. 1F Lobby Idle Loop & Capture Cage Taming
- [ ] **Circular 12-Plot Layout**: Player spawns near `(0, 0)` Dungeon Portal; 12 radial Pen plots face inward toward `(0, 0)` with a Training Dummy in front of each Pen gate.
- [ ] **Tiered 3D Capture Cages**: Clicking `Place Cage` (`케이지 배치`) spawns a tiered cage (Wood → Iron → Heavy Iron → Beast Bone & Rune → Sovereign Bone & Rune) with bars, light, and aura/smoke seeping between bars.
- [ ] **Open & Tame Beast**: Waiting for the timer and clicking `Tame Beast` (`괴수 길들이기`) OR interacting with the 3D `ProximityPrompt` opens the cage, plays `CageOpen`, rolls a 5-Grade beast, and starts auto-generating Gold (`+N/s`).
- [ ] **Pen Beast Roster (`Beasts` / `괴수 관리`)**: Open modal → test `Deploy`, `Recall`, `Swap`, `Auto Best`, and 2-step `Release` confirmation. Verify Gold/sec updates immediately.
- [ ] **Training Dummy & Upgrades**: Hit the Training Dummy (via HUD button or melee swing) → Weapon Mastery % rises. Upgrade Pen & Training Dummy with Gold → plays `Upgrade`.
- [ ] **Opt-in 1F Lobby PVP**: Toggle `PVP Off` ↔ `PVP On` → weapon visually moves between back (`WeaponSheath`) and hand (`WeaponGrip`). In 2-player Local Server, verify PVP hits only land when BOTH players are `PVP On`, and dodge i-frames show `EVADED!` / `회피!`.

---

## 2. B1F–B15F Vertical Dungeon & Hack-and-Slash Field
- [ ] **Floor Selector (`Dungeons` / `던전 입장`)**: Enter B1F → teleports to `-500` Y vertical dungeon floor and crossfades BGM from `BgmLobby` to `BgmDungeon`.
- [ ] **Field Mob Swarm (`UnitMotionCodec` Interpolation)**: Field mobs (`Moss Slime`, `Fang Boar`) roam and chase smoothly at 60 FPS with stud-scaled overhead HP bars.
- [ ] **4-Weapon Action Feel**:
  - Tap LMB: 3-hit combo with Attack Movement, direction lock during swing, and soft aim assist.
  - Hold LMB: Charge attack (cancellable via Dodge `Space`).
  - `Q` (Special) consumes Combat Gauge; `E` / `R` fire Active Skills with cooldowns.
  - Multi-mob AoE cleave drops Hunter EXP, Crafting Mats, and Capture Cages with floating loot lines and `Reward` audio.

---

## 3. Boss Arena (Monster Hunter 4-Axis Combat)
- [ ] **Arena Lock & BGM**: Walk into the Boss Arena → Collision Barrier activates and BGM crossfades to `BgmBoss`.
- [ ] **4 Damage Axes & Visual Feedback**:
  - Hit `Horn` / `Tail` / `Wing` → Part Break gauge fills → breaking triggers `BossPartBreak` SFX, camera shake, and `PART BROKEN!` / `부위 파괴!` callout pill.
  - Stun & Knockdown thresholds trigger `BossStun` / `BossKnockdown` SFX, camera shake, and callout pills.
  - Boss `Telegraph` pad turns amber → crimson on active hit; dodging through with `Space` i-frames avoids damage and shows `EVADED!` / `회피!`.
- [ ] **Respawn & Reset**: Dying inside Boss Arena respawns at Arena entrance; when 0 players remain inside, Barrier unlocks and Boss resets.

---

## 4. Equipment, Crafting, Set Bonuses & Skill Tree
- [ ] **Equipment Modal (`Gear` / `Craft` / `Skills`)**:
  - Craft a Weapon or Armor part with dungeon mats + Gold → random 5-Grade roll toast + `Upgrade` SFX.
  - Equip 2 or 4 pieces of an Armor Set → 2-Set / 4-Set bonus text activates in stats header.
  - Equip Boss-dropped Accessories (`RingL`/`RingR`/`EarringL`/`EarringR`/`Necklace`).
  - Spend Skill Points in `Skills` tab → combat modifiers apply immediately.

---

## 5. Settings, Live EN/KO Switching, Reduced VFX & DataStore v3 Persistence
- [ ] **Settings Modal (Top-Right `Settings` / `설정`)**:
  - Adjust SFX/BGM volume (`-10%` / `+10%`), toggle `Reduced VFX`, `Damage Numbers`, `Camera Shake`, and switch `English` ↔ `한국어`.
  - Verify **every open HUD** updates language live without rejoin and is NOT reverted after 1 second.
  - Toggle `Reduced VFX` ON → Capture Cage smoke/aura particle rates halve; mob hit flash pauses; toggling OFF restores original particle rates cleanly.
  - Toggle `Damage Numbers` OFF → floating damage & evade popups hide.
  - Toggle `Camera Shake` OFF → `Humanoid.CameraOffset` stays `Vector3.zero` during hits & boss part breaks.
- [ ] **Persistence Across Rejoin** *(Enable Studio Access to API Services in Game Settings)*:
  - Change settings (e.g. `한국어`, SFX `60%`, BGM `30%`, `Reduced VFX = ON`), stop Play Solo, start Play Solo again → confirm settings restore automatically.

---

## 6. Live Audio Editing via `SoundDataSheet.xlsx`
1. Open `src/ReplicatedStorage/Shared/Table/SoundDataSheet.xlsx` in Excel.
2. Paste numeric Roblox audio AssetIds (e.g. `9113651789`) into the `AssetId` column (pre-formatted as Text `@`) and adjust `Volume`, `PlaybackSpeedMin`/`Max`, `Cooldown`, `MaxConcurrent`, `Priority`, `FadeIn`/`FadeOut`, `MaxDuration`, or `Enabled`.
3. Run:
   ```powershell
   powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly
   ```
4. Re-enter Play Solo (Rojo syncs `SoundDataSheet.txt` live) and confirm updated audio plays with zero code edits.

---

## 7. Cross-Platform Responsive UI Check (Studio Device Emulator)
Test in Studio **Device Emulator** on at least:
- **iPhone SE / iPhone 14** (Landscape — verify Bottom-Right touch controls never overlap Lobby/Settings/Dungeon/Pen HUDs)
- **iPad Air** (4:3 tablet)
- **Desktop 1920×1080** and **PC Windowed Resize** (drag viewport edges dynamically and confirm zero clipping or overlap)
