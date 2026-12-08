# TASK-006: M5-B Combat Action Runtime Adapter & Cross-Platform Combat Controls

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Status**: DONE
- **Pillar**: BossAction / HackAndSlash (Milestone M5-B — Playable 4-Weapon Combat Loop)

## 1. Goal
Connect the M2 pure combat rules (`CombatActionFSM`, `SoftAimRules`, `DamageRules`, `SkillTreeRules`, `WeaponDataSheet`, `WeaponMoveDataSheet`) to Roblox runtime so players can actively swing, charge/cancel, dodge-roll with i-frames, build Combat Gauge, fire Special/Skill1/Skill2, switch between all 4 weapon archetypes (`Greatsword`, `Hammer`, `DualBlades`, `Staff`), and strike their own 1F **Training Dummy** (earning Mastery + floating damage numbers) on **both PC and Mobile/Tablet** using `ResponsiveCanvas` + `InputMode`.

## 2. Scope & Files
### Create
- `src/ReplicatedStorage/Shared/Config/CombatTableLoader.luau` (pure Luau builder: reads `WeaponDataSheet`, `WeaponMoveDataSheet`, `ConstDataSheet` rows into `CombatActionFSM.CombatConfig` per `WeaponType`)
- `src/ServerScriptService/Server/Domain/CombatSessionDomain.luau` (100% pure Luau server-side combat validation: move cooldown/gauge verification, range/cone hit validation, `DamageRules` + Mastery scaling, and dummy hit routing)
- `src/ServerScriptService/Server/Adapters/CombatRuntimeAdapter.luau` (thin Server adapter: `Remotes.CombatAction`, `Remotes.CombatHitBroadcast`, `RequestGate`, weapon sheath/grip visual attachment on R15 `WeaponGrip`/`WeaponSheath`, authoritative Training Dummy hit validation -> hooks into `IdleLoopAdapter` Mastery gain)
- `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau` (thin Client adapter: `CombatActionFSM` prediction, PC keybinds `LMB Tap/Hold`, `Space` Dodge, `Q` Special, `E` Skill1, `R` Skill2, `1–4` weapon switch, Attack Movement impulse, free-move lock during attack, Soft Aim toward nearest dummy/target, **Responsive Bottom-Center Gauge/Skill Bar + Mobile Touch Bottom-Right Combat Pad** via `ResponsiveCanvas` + `InputMode`, and whitebox slash VFX + floating damage popups)
- `tests/unit/CombatTableLoader.spec.luau`
- `tests/unit/CombatSessionDomain.spec.luau`

### Modify
- `src/ReplicatedStorage/Shared/Config/RemoteNames.luau` — add `CombatAction = "CombatAction"` and `CombatHitBroadcast = "CombatHitBroadcast"`.
- `src/ReplicatedStorage/Shared/Rules/ResponsiveUiRules.luau` — add `COMBAT_HUD` layout constants + `computeCombatHudLayout(metrics)` and verify non-overlap with `LOBBY_HUD` in `tests/unit/ResponsiveUiRules.spec.luau`.
- `src/ServerScriptService/Server/Adapters/IdleLoopAdapter.luau` — export `IdleLoopAdapter.applyCombatDummyHit(userId: number, weaponType: MasteryRules.WeaponType): (boolean, number?)` and `IdleLoopAdapter.getActiveMastery(userId: number, weaponType: MasteryRules.WeaponType): number` so real melee/staff attacks on the player's `TrainingDummy` grant Mastery seamlessly.
- `src/ServerScriptService/Server/ServerBootstrap.server.luau` — boot `CombatRuntimeAdapter.init()`.

### Out of Scope (Do NOT touch)
- B1F–B15F Dungeon/Boss runtime spawning (`TASK-007`), Crafting/Equipment UI, `.xlsx` files, `src/localization/WildHunter.csv`, `scripts/sync_*.py`, or M1–M4 pure rule logic (`CombatActionFSM`, `SoftAimRules`, `DamageRules`, `PenIdleRules`, `MasteryRules`).

## 3. Mandatory Harness Rules
- **Pure Logic Boundary**: `CombatTableLoader.luau` and `CombatSessionDomain.luau` MUST be 100% pure Luau with `--!strict` (ZERO `game`, `workspace`, `Players`, `RunService`, `Instance`, `task`). Use the dual `if script then ... else loadModule(...)` import pattern established in `IdleSessionDomain.luau`.
- **Cross-Platform Responsive UI (`docs/UI_GUIDELINES.md` + skill `responsive-roblox-ui`)**:
  - Mount the Combat HUD inside `ReplicatedStorage.Core.ResponsiveCanvas.create(playerGui, "WildHunterCombatHud", { displayOrder = 21 })`.
  - **Bottom-Center (`AnchorPoint(0.5, 1)`, `Y = 1, -18`)**: Compact Weapon Selector (`1–4`) + Combat Gauge Bar + Charge Progress Bar + Skill Cooldown slots (`<= 680 × 116` design px).
  - **Bottom-Right Mobile Touch Pad (`AnchorPoint(1, 1)`, inside the reserved `mobileJumpZone` / `Y >= 0.66`)**: Visible ONLY when `InputMode.get() == "Touch"` (`Attack` tap/hold, `Dodge`, `Special`, `Skill1`, `Skill2`). Updates live via `InputMode.onChanged`.
  - Never overlap `TopStatusStrip`, `BottomLeftGold`, or `RightActionRail` on any resolution (proven in `tests/unit/ResponsiveUiRules.spec.luau`).
- **Zero Hardcoded UI Strings**:
  - All Combat UI keys are ALREADY synced in `src/ReplicatedStorage/Core/LocalizationKeys.luau`:
    - `Combat_Attack_Btn`, `Combat_Dodge_Btn`, `Combat_Special_Btn`, `Combat_Skill1_Btn`, `Combat_Skill2_Btn`, `Combat_WeaponSwitch_Btn`, `Combat_Gauge_Label`, `Combat_Charge_Label`
    - `Weapon_IronGreatsword_Name`, `Weapon_IronHammer_Name`, `Weapon_TwinIronDaggers_Name`, `Weapon_OakStaff_Name`
- **Keyframe Marker Contract (`docs/ASSET_SPEC.md`)**:
  - Play animation clips when an asset ID exists, binding `GetMarkerReachedSignal("HitStart" | "HitEnd" | "IFrameStart" | "IFrameEnd" | "ComboWindow" | "DodgeCancel")` when available and falling back seamlessly to `WeaponMoveDataSheet` pure timing mirrors when whitebox/no clip is loaded.
- **KDS Pinpoint Reference (Optional)**:
  - `D:\KDefenceSimulator\src\ReplicatedStorage\Shared\Util\SoundVoiceBudget.luau` (only if adding hit SFX budget; keep pure).

## 4. Specification & Data Contracts

### 4.1 `src/ReplicatedStorage/Shared/Config/CombatTableLoader.luau`
```luau
export type CombatTablesInput = {
	consts: { { [string]: string } },
	weapons: { { [string]: string } },
	weaponMoves: { { [string]: string } },
}

export type WeaponStatsEntry = {
	id: number,
	weaponType: CombatActionFSM.WeaponType,
	nameKey: string,
	baseDamage: number,
	baseCriRate: number,
	gaugeMax: number,
}

export type LoadedCombatData = {
	weaponsByType: { [CombatActionFSM.WeaponType]: WeaponStatsEntry },
	configsByType: { [CombatActionFSM.WeaponType]: CombatActionFSM.CombatConfig },
	masteryDamagePctPerPoint: number,
}
```
- `CombatTableLoader.build(tables: CombatTablesInput, modifiers: SkillTreeRules.CombatModifiers?): LoadedCombatData`
  - Reads `WeaponDataSheet` (`BaseDamage`, `BaseCriRate`, `GaugeMax`), `WeaponMoveDataSheet` (all 8 `MoveSlot` rows per `WeaponType`), and `ConstDataSheet` (`InputBufferWindowSec`, `BaseDodgeCooldownSec`, `DodgeIFrameStartSec`, `DodgeIFrameEndSec`, `DodgeDurationSec`, `DodgeMoveDist`, `MasteryDamagePctPerPoint` — with safe defaults matching M2 if any optional const is omitted).

### 4.2 `src/ServerScriptService/Server/Domain/CombatSessionDomain.luau`
```luau
export type CombatantState = {
	weaponType: CombatActionFSM.WeaponType,
	combatGauge: number,
	lastMoveAt: number,
	dodgeCooldownEnd: number,
	skill1CooldownEnd: number,
	skill2CooldownEnd: number,
}

export type HitValidationInput = {
	weaponType: CombatActionFSM.WeaponType,
	moveSlot: CombatActionFSM.MoveSlot,
	attackerPos: SoftAimRules.Vec2,
	targetPos: SoftAimRules.Vec2,
	masteryPoints: number,
	targetDefense: number?,
	targetHasIFrame: boolean?,
	now: number,
	critRoll: number, -- [0, 1) injected RNG
}

export type HitValidationResult = {
	accepted: boolean,
	reason: string?,
	nextState: CombatantState,
	damage: number,
	isCritical: boolean,
	evaded: boolean,
	stunDamage: number,
	knockdownDamage: number,
}
```
Required pure functions (immutable):
1. `CombatSessionDomain.createState(weaponType?: CombatActionFSM.WeaponType): CombatantState`
2. `CombatSessionDomain.switchWeapon(state: CombatantState, weaponType: string): (boolean, CombatantState | string)`
3. `CombatSessionDomain.validateAndResolveHit(state: CombatantState, data: CombatTableLoader.LoadedCombatData, input: HitValidationInput): HitValidationResult`
   - Rejects invalid `weaponType` / `moveSlot` (`"InvalidMove"`), NaN/Inf positions (`"BadPosition"`), out-of-range distance (`> maxReach`, e.g. melee `14` studs, Staff `32` studs -> `"OutOfRange"`), insufficient gauge for `Special` (`"InsufficientGauge"`), or active cooldown for `Skill1`/`Skill2` (`"Cooldown"`).
   - Computes damage via `DamageRules.calculateHit` with `idlePowerMultiplier = 1 + (masteryPoints * data.masteryDamagePctPerPoint / 100)` and `isCritical = critRoll < weapon.baseCriRate`.
   - Updates `combatGauge` clamped to `[0, weapon.gaugeMax]` and cooldown timestamps cleanly.

### 4.3 `src/ServerScriptService/Server/Adapters/CombatRuntimeAdapter.luau`
- Ensures `Remotes.CombatAction` and `Remotes.CombatHitBroadcast`.
- Uses `RequestGate` (`Capacity = 16`, `RefillPerSecond = 10`, actions: `SwitchWeapon = 0.2`, `HitDummy = 0.1`, `Dodge = 0.25`).
- On `CombatAction("HitDummy", { moveSlot = ... })`:
  - Locates the player's assigned plot `TrainingDummy` position and the player's `HumanoidRootPart` position.
  - Validates via `CombatSessionDomain.validateAndResolveHit(...)`.
  - On `accepted`: calls `IdleLoopAdapter.applyCombatDummyHit(player.UserId, weaponType)` to award Mastery + sync idle HUD, and fires `CombatHitBroadcast` (position, damage, isCritical, moveSlot) for floating damage numbers + hit VFX!
- Attaches a clean whitebox weapon visual to the player's character (`WeaponGrip` when PVP On or attacking, `WeaponSheath` on back when PVP Off in 1F Lobby — ready for Stage-2 Tripo weapon mesh swap!).

### 4.4 `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau`
- Steps `CombatActionFSM.step(...)` on `RunService.RenderStepped` using `LoadedCombatData` from `TableData`.
- **PC Controls (GDD 4.3)**:
  - `LMB Tap` -> `NormalAttack`
  - `LMB Hold (> 0.18s)` -> `ChargeStart`, release -> `ChargeRelease`
  - `Space` -> `Dodge` (also cancels active charge via `ChargeCancel` -> `Dodge`)
  - `Q` -> `Special`, `E` -> `Skill1`, `R` -> `Skill2`
  - `1` / `2` / `3` / `4` -> switch `Greatsword` / `Hammer` / `DualBlades` / `Staff`
  - Preserves `RMB` for Roblox camera rotation!
- **Mobile/Tablet Controls (`InputMode.get() == "Touch"`)**:
  - Renders touch buttons in Bottom-Right safe zone (`Attack` supports press/hold/release for Charge!, `Dodge`, `Special`, `Skill1`, `Skill2`) + Bottom-Center weapon switcher chips.
- Applies Attack Movement velocity smoothly along `fsmState.facing`, locks `WalkSpeed` during `!canFreeMove`, runs `SoftAimRules` toward the player's `TrainingDummy` when within range, and fires `CombatAction("HitDummy", ...)` once per `HitStart` window when in range!
- Renders crisp pooled floating damage numbers (`BillboardGui` using stud-scaled `UDim2.fromScale(4, 1.2)`) on `CombatHitBroadcast`.

## 5. Edge Cases to Cover in Tests
1. `tests/unit/CombatTableLoader.spec.luau`:
   - Loads real `WeaponDataSheet.txt`, `WeaponMoveDataSheet.txt`, `ConstDataSheet.txt` and builds valid `CombatActionFSM.CombatConfig` for all 4 weapon types (`Greatsword`, `Hammer`, `DualBlades`, `Staff`), each containing all 8 move slots (`Normal1..Skill2`).
2. `tests/unit/CombatSessionDomain.spec.luau`:
   - Rejects `OutOfRange`, `InsufficientGauge` on `Special`, `Cooldown` on `Skill1`/`Skill2`, `BadPosition` (`NaN`/`Inf`), and `InvalidMove`.
   - Mastery multiplier increases damage accurately (`+MasteryDamagePctPerPoint` per point).
   - `critRoll < baseCriRate` triggers critical multiplier cleanly; `targetHasIFrame = true` returns `evaded = true, damage = 0`.
   - Immutability check: input `CombatantState` is never mutated.
3. `tests/unit/ResponsiveUiRules.spec.luau`:
   - Verifies `computeCombatHudLayout(metrics)` rects stay inside canvas AND have ZERO overlap with `TopStatusStrip`, `BottomLeftGold`, and `RightActionRail` across all 10 device profiles (Phone, Tablet, Windowed, 1080p/1440p/4K).

## 6. Acceptance Criteria (Automated Tests Only)
- [ ] `CombatTableLoader.luau` and `CombatSessionDomain.luau` are 100% pure Luau with `--!strict` (zero Roblox globals).
- [ ] `CombatController.client.luau` uses `ResponsiveCanvas`, `InputMode`, and `LocalizationKeys` (zero hardcoded UI text, zero pixel-offset `BillboardGui`).
- [ ] `ResponsiveUiRules.spec.luau` proves zero overlap across all 10 device viewports for Lobby + Combat HUD zones.
- [ ] `rojo sourcemap default.project.json --output NUL` exits `0`.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + `content-check` + `lune`).
