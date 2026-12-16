# TASK-098: Diablo-Style Dual-Orb Bottom HUD, Hunter Lv/EXP Sync, Lobby PVP Toggle & Mobile Option B

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Replace the legacy bottom combat hotbar (weapon 1–4 chips, weapon name text, and charging bar) with the confirmed Diablo-style dual-orb bottom HUD (`HP Orb` + left-anchored `Hunter Level / 10-segment EXP Bar` + `Q/E/R/Shift` cooldown skill slots + 4-weapon-colored `Special Energy Orb` + Lobby-only circular `PVP` toggle) and wire Mobile Option B zero-duplication layout with the existing 6-button `TouchCombatPad`.

## 2. Scope & Files
### Prerequisite
- Requires `TASK-096` (`UIThemeTokens`, `ResponsiveUiRules`, `DiabloHudRules`) and `TASK-097`.

### Create / Modify
- `src/ServerScriptService/Server/Adapters/EquipmentRuntimeAdapter.luau` (replicate `HunterLevel`, `HunterExp`, `HunterExpRequired` attributes on `player` on profile load & `grantHunterExp`)
- `src/ServerScriptService/Server/Adapters/IdleLoopAdapter.luau` (also set `HunterLevel`, `HunterExp`, `HunterExpRequired` attributes on `player` on session load & `grantHunterExp` so Lobby join is immediately synced)
- `src/StarterPlayer/StarterPlayerScripts/Client/UI/Components/DiabloHudBar.luau` *(NEW — reusable Deep Slate Action Pop Diablo dual-orb HUD widget)*
- `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau` (remove 1–4 weapon chips/keys, weapon caption, and charge bar; mount `DiabloHudBar`; sync HP, Hunter Lv/EXP, Energy Orb, cooldowns, Lobby PVP button, and Mobile Option B `TouchCombatPad`)

### Out of Scope (Do NOT touch)
- Do NOT change combat attack math, hitboxes, stamina/gauge rules, DataStore schema, or `EquipmentHudController` modal internals.
- Do NOT remove server-side `"SwitchWeapon"` handling (Equipment modal equipping still changes weapons via server sync!).
- Do NOT touch `IdleHudController`, `SettingsController`, `PenRosterController`, or `DungeonHudController` (completed in `TASK-097`).

## 3. Reference
- Confirmed visual guidelines & color tokens: `docs/UI_GUIDELINES.md` Sections 2, 5, and 6.3.
- Pure HUD rules from `TASK-096`: `DiabloHudRules`, `UIThemeTokens`, `ResponsiveUiRules`.
- Existing `LobbyPvpEnabled` attribute (`IdleLoopAdapter.luau:685`) and `ActiveFloor` attribute (`DungeonRuntimeAdapter.luau:349`).

## 4. Specification & Data Contracts

### 4.1 Server Attribute Sync (`HunterLevel`, `HunterExp`, `HunterExpRequired`)
In both `IdleLoopAdapter.luau` (on player session init & `grantHunterExp`) and `EquipmentRuntimeAdapter.luau` (on profile attach & `grantHunterExp`), write a tiny helper `syncHunterProgressAttributes(player, hunterLevel, hunterExp, hunterLevelsById)`:
- `player:SetAttribute("HunterLevel", math.max(1, math.floor(hunterLevel)))`
- `player:SetAttribute("HunterExp", math.max(0, hunterExp))`
- Look up `currentCfg = hunterLevelsById[level]` and `nextCfg = hunterLevelsById[level + 1]`:
  - If `currentCfg ~= nil and nextCfg ~= nil and currentCfg.requiredExp > 0`, set `player:SetAttribute("HunterExpRequired", currentCfg.requiredExp)`.
  - Otherwise (max level reached), set `player:SetAttribute("HunterExpRequired", 0)`.

### 4.2 New UI Component: `src/StarterPlayer/StarterPlayerScripts/Client/UI/Components/DiabloHudBar.luau`
Pure Roblox-native (`Frame`, `UICorner`, `UIStroke`, `UIGradient`, `ClipsDescendants`, `ImageButton`/`TextButton`) component styled in Deep Slate Action Pop (`UIThemeTokens` + `UITheme`). Zero external PNG border dependencies so it scales razor-sharp across 4K, Windowed, and Mobile.

Exported interface:
```luau
export type DiabloHudBarConfig = {
	parent: Instance,
	onSkillActivated: (slotId: DiabloHudRules.DiabloSkillSlotId) -> (),
	onPvpToggled: () -> (),
}

export type DiabloHudBarHandle = {
	root: Frame,
	setInputMode: (self: DiabloHudBarHandle, mode: "Keyboard" | "Touch" | "Gamepad") -> (),
	setHealth: (self: DiabloHudBarHandle, currentHp: number, maxHp: number) -> (),
	setEnergy: (self: DiabloHudBarHandle, currentGauge: number, maxGauge: number, weaponType: string) -> (),
	setHunterProgress: (self: DiabloHudBarHandle, hunterLevel: number, hunterExp: number, requiredExp: number) -> (),
	setSkillSlot: (self: DiabloHudBarHandle, snapshot: DiabloHudRules.SkillSlotSnapshot) -> (),
	setLobbyPvpState: (self: DiabloHudBarHandle, state: DiabloHudRules.LobbyPvpButtonState) -> (),
	destroy: (self: DiabloHudBarHandle) -> (),
}
```
Visual & Behavioral Contract (matching confirmed user decisions):
1. **Left Red HP Orb (`132×132` PC / `118×118` Touch)**:
   - Circular dark-slate bezel (`#141B2D`) with `#090D16` outer stroke (`3px`) and `#334155` inner rim.
   - Inner circular clipping container (`ClipsDescendants = true`, `UICorner(1, 0)`) holding a bottom-anchored fill frame whose `Size = UDim2.fromScale(1, ratio)` rises bottom-to-top using `UIThemeTokens.ORBS.Health` vertical gradient (`#FCA5A5` → `#EF4444` → `#991B1B`), plus a subtle top-left glossy highlight oval (`BackgroundTransparency = 0.72`).
   - **NO numbers/text inside the orb** (confirmed Decision #2).
2. **Center Bridge**:
   - **Top Strip (Hunter Level + 10-Segment EXP Bar)**:
     - **Left end** (overlapping the left corner of the EXP bar, Diablo 4 placement — confirmed Decision #1): crisp `40×40` dark-slate diamond badge (`Rotation = 45` outer frame + gold `#FFB800` border stroke, counter-rotated text inside showing integer `hunterLevel`, e.g. `"12"`, `GothamBlack`).
     - **10-Segment EXP Bar**: 10 evenly spaced recessed dark-inset slots (`#0F172A`, `2px` gap) filled left-to-right via `DiabloHudRules.computeExpBar(...)` using `UIThemeTokens.BARS.HunterExp` (`#D97706` → `#FDE047`).
   - **Main Row (4 Square Skill Slots — PC / Gamepad ONLY)**:
     - **Mobile Option B (`setInputMode("Touch")`)**: Set `skillRow.Visible = false` and resize `root` to `COMBAT_HUD.touchBarWidth × COMBAT_HUD.touchBarHeight` (`500 × 132`) so the bridge cleanly shows ONLY the Level diamond + 10-segment EXP bar between the two orbs (zero duplication with `TouchCombatPad`).
     - **PC / Gamepad**: Set `skillRow.Visible = true` and resize `root` to `COMBAT_HUD.pcBarWidth × COMBAT_HUD.pcBarHeight` (`760 × 144`).
     - 4 square buttons (`78×78`, `10px` gap) in exact left-to-right order:
       1. **`Special` (`Q`)**: Weapon-burst icon; when `snapshot.isSpecialFull == true`, apply bright golden active border (`#FDE047`, `UIStroke = 3.5`) & vibrant fill; when not full, muted dark slate frame.
       2. **`Skill1` (`E`)**: Dash-strike icon; when `cooldownRatio > 0`, show dark translucent top-down/bottom-up cooldown curtain (`Size = UDim2.fromScale(1, cooldownRatio)`, `BackgroundTransparency = 0.32`) + crisp white centered `snapshot.cooldownText` (e.g. `"2.4s"`). When locked (`not isUnlocked`), dim button + show `Lv.X` lock tag (`LocalizationKeys.Equip_Req_Level`).
       3. **`Skill2` (`R`)**: AoE cleave icon; same cooldown curtain + timer + lock behavior.
       4. **`Dodge` (`Shift`)**: Winged-boot/evade icon; same cooldown curtain + timer behavior.
     - Small dark keycap pill (`"Q"`, `"E"`, `"R"`, `"Shift"`) centered along the bottom edge of each slot (`Visible = (mode == "Keyboard")`).
     - Clicking any slot invokes `onSkillActivated(slotId)`.
3. **Right Special Energy Orb (`132×132` PC / `118×118` Touch)**:
   - Same circular liquid-fill architecture as HP Orb (**NO numbers/text inside the orb** — confirmed Decision #2).
   - Liquid gradient & active rim dynamically switch based on `UIThemeTokens.getWeaponEnergyOrbPalette(weaponType)` (`Greatsword` fiery orange-red, `Hammer` molten gold, `DualBlades` electric cyan, `Staff` arcane violet).
   - When `gaugeRatio >= 1.0`, intensify the outer rim glow to `palette.glow` so the player immediately feels `Special (Q)` is charged!
4. **Lobby-Only Circular `PVP` Toggle Button (`50×50` PC / `46×46` Touch)**:
   - Anchored at the **bottom-left edge of the right Energy Orb** (Diablo 4 `T` portal button position).
   - `Visible = state.visible` (visible ONLY in Lobby; hidden inside Dungeons).
   - Styled via `UIThemeTokens.getPvpBadgePalette(state.enabled)`:
     - `OFF`: cool slate-blue circular button + silver crossed-swords emblem + compact `"PVP"` tag.
     - `ON`: glowing crimson-red circular button + bright white crossed-swords emblem + pulsing/bright `#F87171` rim.
     - `locked`: slightly dimmed (`0.55` transparency) while still firing `onPvpToggled` so the server can return its standard carry-block feedback toast if clicked.

### 4.3 `CombatController.client.luau` Integration & Legacy Hotbar Removal
1. **Remove Legacy Bottom Hotbar Widgets & Weapon-Swap Hotkeys**:
   - Remove `weaponCaption`, `gaugeLabel`, `chargeLabel`, `gaugeBar`, `chargeBar`, `chargeTicks`, the 4 `chips` weapon-swap `PopButton`s (`1, 2, 3, 4`), and the `1 / 2 / 3 / 4` (`Enum.KeyCode.One..Four`) keyboard weapon-swap input branch. Weapons now change exclusively via `Equipment` GUI (server `ActiveWeaponType` / `WeaponEquip` sync continues to update `weaponType` automatically).
   - Keep Charge Attack mechanics (LMB hold + character VFX/SFX charge stage feedback) 100% intact — ONLY remove the old bottom HUD `ChargeBar` / `ChargeLabel` UI!
2. **Mount `DiabloHudBar`**:
   - Anchor bottom-center (`AnchorPoint(0.5, 1)`, `Position(0.5, 0, 1, -14)`) inside `WildHunterCombatHud`'s `ResponsiveCanvas` root.
   - Connect `onSkillActivated` -> `submit(slotId)`.
   - Connect `onPvpToggled` -> fire `IdleAction:FireServer("TogglePvp")` (resolve `RemoteNames.IdleAction` lazily/safely from `ReplicatedStorage[RemoteNames.Folder]`).
3. **Live Reactive Sync**:
   - **HP Orb**: Track `player.Character` -> `Humanoid.Health` & `Humanoid.MaxHealth` (`HealthChanged`, `GetPropertyChangedSignal("MaxHealth")`, plus `CharacterAdded` rebinding).
   - **Hunter Lv / EXP**: Read `HunterLevel`, `HunterExp`, `HunterExpRequired` attributes on `player` initially and on `GetAttributeChangedSignal`.
   - **Energy Orb & Skill Cooldowns (`Q/E/R/Shift`)**: In `Hud.updateHud()`, update `diabloBar:setEnergy(fsmState.combatGauge, config.gaugeMax, weaponType)` and compute all 4 `DiabloHudRules.computeSkillSlot(...)` snapshots for `Special`, `Skill1`, `Skill2`, `Dodge` (including `dodgeCooldownEnd` with `config.baseDodgeCooldownSec * dodgeCooldownMult`!).
   - **Lobby PVP Button**: Read `ActiveFloor`, `LobbyPvpEnabled`, `CarryingCage` attributes initially and on `GetAttributeChangedSignal` -> `DiabloHudRules.computeLobbyPvpButton(...)` -> `diabloBar:setLobbyPvpState(...)`.
   - **Mobile Option B (`TouchCombatPad`)**:
     - `Hud.applyInputMode(mode)` calls `diabloBar:setInputMode(mode)` and keeps `touchPad.Visible = (mode == "Touch")`.
     - Sync cooldown progress overlays & `Special` full-gauge glow onto the 4 corresponding buttons inside `TouchCombatPad` (`touchSpecial`, `touchSkill1`, `touchSkill2`, `dodgeButton`) so Mobile players see the exact same cooldown timers (`2.4s`) and full-gauge highlight directly under their right thumb!
   - Clean up `diabloBar:destroy()` and all new connections in the controller's cleanup path.

### Edge Cases
1. Character respawns mid-session -> HP orb cleanly rebinds to the new `Humanoid` without leaking the old connection.
2. Player dies (`Health == 0`) -> HP orb smoothly drops to `0%` without NaN.
3. Equipped weapon switches via `Equipment` modal -> Right Energy Orb color immediately updates to the new weapon's palette (`Greatsword` / `Hammer` / `DualBlades` / `Staff`).
4. Entering a Dungeon (`ActiveFloor` changes `0 -> 1`) -> Circular `PVP` button immediately hides; returning to Lobby (`1 -> 0`) -> Circular `PVP` button reappears with current `LobbyPvpEnabled` state.
5. `CombatController.client.luau` stays strictly under Luau's 200 local-register limit (keep new helpers inside `Hud` table and delegate UI construction to `DiabloHudBar.luau`).

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `DiabloHudBar.luau`, `CombatController.client.luau`, `EquipmentRuntimeAdapter.luau`, and `IdleLoopAdapter.luau` pass `--!strict`, `stylua`, and `selene` with zero errors/warnings.
- [x] Zero references to `KeyCode.One..Four` weapon-swap hotkeys, `ChargeBar`, or `WeaponCaption` remain in `CombatController.client.luau`.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + Excel/Localization checks + `lune`).

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-098.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope. Pay attention to Luau's 200 local-register limit in CombatController.client.luau by keeping widget logic inside DiabloHudBar.luau.
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files and test summary concisely.
```

## 7. Implementation Result
- **Status**: DONE (`Grok 4.7 High`)
- **verify.ps1**: `PASS 615/615 (75 files)`
- `DiabloHudBar` is the bottom-center dual-orb HUD (HP liquid, level diamond + 10-segment EXP, Q/E/R/Shift slots, weapon energy orb, lobby PVP). Touch mode hides the skill row and uses `500×132`.
- `CombatController` mounts that bar, drops the 1–4 weapon chips, caption, gauge, and charge bar, and paints the same cooldown / full-gauge state onto `TouchCombatPad`. Charge attacks stay on LMB. Server `SwitchWeapon` is unchanged.
- `IdleLoopAdapter` and `EquipmentRuntimeAdapter` replicate `HunterLevel`, `HunterExp`, and `HunterExpRequired` on session load and `grantHunterExp`. Equipped weapon color follows `IdleStateSync.activeWeaponType`. Lobby PVP reads `ActiveDungeonFloor` (the attribute `setActiveFloor` writes) and falls back to `ActiveFloor`.
