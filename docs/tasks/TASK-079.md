# TASK-079: Right-Lane Buff Shrine (+25% Attack / +20% MoveSpeed) 3D Landmark & Combat/Speed Integration

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: HackAndSlash / BossAction

## 1. Goal (1-2 sentences)
Implement the Right-lane optional farming landmark — a one-time-per-instance **Buff Shrine** (`layout.rightShrinePos`) powered by pure `DungeonShrineRules` that grants all hunters in the dungeon instance `+25%` Attack and `+20%` MoveSpeed for `60s` via server-authoritative attributes, complete with 3D shrine visual/prompt, combat/WalkSpeed wiring, and an active buff HUD indicator.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/DungeonShrineRules.luau` *(new 100% pure Luau rules module for one-time shrine activation, buff expiry, multiplier clamping, and remaining-time calculation)*
- `tests/unit/DungeonShrineRules.spec.luau` *(new unit test file covering activation, double-activation rejection, expiry, clamping, and NaN/Inf resilience)*
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau` *(build 3D Right-lane Buff Shrine at `layout.rightShrinePos` with `Prop_DungeonBuffShrine` prefab / gold crystal whitebox fallback + stud `BillboardGui` + `ProximityPrompt`; activate once per instance to grant `ShrineAtkMult`, `ShrineMoveSpeedBonus`, `ShrineBuffUntilServer` to all instance members; clear shrine attributes on leave/death/dissolve/expiry)*
- `src/ServerScriptService/Server/Adapters/CombatRuntimeAdapter.luau` *(apply active `ShrineAtkMult` to server-authoritative player attack damage across Field Mobs and Boss hits when `ShrineBuffUntilServer > Workspace:GetServerTimeNow()`)*
- `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau` *(apply active `ShrineMoveSpeedBonus` in `WalkSpeed` calculation and render a compact gold buff badge above/beside the hotbar showing remaining seconds while active)*
- `src/localization/WildHunter.csv` *(add EN+KO keys for Shrine 3D nameplate, prompt action, activation toast/badge; run `scripts/sync-content.ps1`)*

### Out of Scope (Do NOT touch)
- `DungeonDataSheet.xlsx`, `ConstDataSheet.xlsx` *(all constants `BuffShrineDurationSec=60`, `BuffShrineAtkBonus=0.25`, `BuffShrineMoveSpeedBonus=0.20` are already seeded in `TASK-076`)*.
- `FieldMobDomain.luau`, `DungeonRuntimeDomain.luau`, or `DungeonHudController.client.luau`.
- Bottom-right mobile touch pad (`Y >= 0.66`, `X >= 0.72`).

## 3. Reference (Optional — KDS Reuse)
- `CombatController.client.luau` computes `humanoid.WalkSpeed = 16 * (moveMult + nonCombatBonus + hasteBonus)` (around line 2023) using `MoveSpeedMult`, `MoveSpeedNonCombatBonus`, and `EvadePostHasteActive` attributes — add `+ shrineMoveBonus` cleanly into the same sum!
- Follow `docs/UI_GUIDELINES.md` and `docs/ASSET_SPEC.md`: stud-scaled `BillboardGui` (`UDim2.fromScale(10, 2.4)`), `AutoLocalize = false`, no hardcoded player-facing strings.

## 4. Specification & Data Contracts

### 4.1 Pure Rules (`src/ReplicatedStorage/Shared/Rules/DungeonShrineRules.luau`)
100% pure Luau (`--!strict`, zero Roblox engine globals):
```luau
export type ShrineState = {
	activated: boolean,
	activatedByUserId: number?,
	activatedAt: number?,
}

export type ShrineBuffState = {
	atkMult: number,        -- 1 + atkBonus, clamped [1.0, 2.0]
	moveSpeedBonus: number, -- clamped [0.0, 0.5]
	expiresAt: number,
}

export type ActivateResult = {
	accepted: boolean,
	reason: string?, -- "AlreadyActivated" | "InvalidInput"
	nextState: ShrineState,
	buff: ShrineBuffState?,
}

function DungeonShrineRules.createInitial(): ShrineState

function DungeonShrineRules.activate(
	state: ShrineState,
	userId: number,
	now: number,
	durationSec: number,
	atkBonus: number,
	moveSpeedBonus: number
): ActivateResult

function DungeonShrineRules.isBuffActive(buff: ShrineBuffState?, now: number): boolean

function DungeonShrineRules.resolveActiveMultipliers(
	atkMult: unknown,
	moveSpeedBonus: unknown,
	untilServer: unknown,
	nowServer: number
): (number, number, number) -- (effectiveAtkMult, effectiveMoveSpeedBonus, remainingSec)
```
Rules & edge cases:
1. `activate`:
   - Never mutates `state`.
   - If `state.activated == true` -> `{ accepted = false, reason = "AlreadyActivated", nextState = copy(state), buff = nil }`.
   - Non-finite `now` or `durationSec <= 0` -> `{ accepted = false, reason = "InvalidInput", nextState = copy(state), buff = nil }`.
   - `clampedAtk = math.clamp(finiteNonNeg(atkBonus, 0), 0, 1.0)` -> `atkMult = 1 + clampedAtk` (`1.25` for `0.25`).
   - `clampedMove = math.clamp(finiteNonNeg(moveSpeedBonus, 0), 0, 0.50)` (`0.20` for `0.20`).
   - Returns `{ accepted = true, nextState = { activated = true, activatedByUserId = userId, activatedAt = now }, buff = { atkMult = 1 + clampedAtk, moveSpeedBonus = clampedMove, expiresAt = now + durationSec } }`.
2. `resolveActiveMultipliers(atkMult, moveSpeedBonus, untilServer, nowServer)`:
   - Used identically by server (`CombatRuntimeAdapter`) and client (`CombatController`) against replicated Player attributes (`ShrineAtkMult`, `ShrineMoveSpeedBonus`, `ShrineBuffUntilServer`).
   - If any timestamp is non-finite or `untilServer <= nowServer`: returns `(1, 0, 0)`.
   - Otherwise returns `(math.clamp(finiteOr(atkMult, 1), 1, 2), math.clamp(finiteOr(moveSpeedBonus, 0), 0, 0.5), math.max(0, untilServer - nowServer))`.

### 4.2 Server Shrine Landmark & Attribute Replication (`DungeonRuntimeAdapter.luau` & `CombatRuntimeAdapter.luau`)
*(Note: `DungeonRuntimeAdapter.luau` currently has ~177 main-chunk locals out of Luau's 200 limit — place new shrine helpers such as `Present.buildBuffShrine`, `Present.clearShrineBuff`, and `Present.applyShrineBuff` on the `Present` table so main-chunk locals stay <= 179.)*
1. **3D Shrine Build (`DungeonRuntimeAdapter.luau`)**:
   - Store `shrineState: DungeonShrineRules.ShrineState`, `shrineCrystal: BasePart?`, `shrineLight: PointLight?`, `shrinePrompt: ProximityPrompt?`, `shrineLabel: TextLabel?` on `FloorVisual` (init `shrineState = DungeonShrineRules.createInitial()` in `buildFloor`).
   - Call `Present.buildBuffShrine(visual)` from `buildZoneLandmarks(visual, hasTerrainFloor)`:
     - Check whether `floorCfg.sideFeatures` includes a `"BuffShrine"` entry (or place at `visual.layout.rightShrinePos` whenever `visual.layout.rightShrinePos ~= nil`).
     - Place `PrefabRegistry.clone("Prop_DungeonBuffShrine", "Landmark")` at `CFrame.new(pos.x, deckY, pos.z)`, or build a clean whitebox stone pedestal + floating neon gold crystal (`Color = C.GOLD`, `PointLight`) when no prefab is present.
     - Attach stud `BillboardGui` (`UDim2.fromScale(10, 2.4)`, `LocalizationKeys.Dungeon_Shrine_Name`) and `ProximityPrompt` (`E`, `MaxActivationDistance = 14`, `LocalizationKeys.Prompt_ActivateShrine`).
2. **Activation & Party Buff Broadcast**:
   - On `ProximityPrompt.Triggered(player)`:
     - Verify `world.memberOwner[player.UserId] == visual.ownerUserId` and `isAlive(player)`.
     - Call `DungeonShrineRules.activate(visual.shrineState, player.UserId, os.clock(), data.buffShrineDurationSec, data.buffShrineAtkBonus, data.buffShrineMoveSpeedBonus)`.
     - If `result.accepted` and `result.buff ~= nil`:
       - Update `visual.shrineState = result.nextState`.
       - Disable `shrinePrompt.Enabled = false`, dim `shrineCrystal` (`Material = Enum.Material.SmoothPlastic`, `Color = C.STONE_COLOR`, `shrineLight.Enabled = false`), update `shrineLabel` to `LocalizationKeys.Dungeon_Shrine_Used`.
       - Compute `untilServer = Workspace:GetServerTimeNow() + data.buffShrineDurationSec`.
       - For every member `uid` in `world.memberOwner` where `ownerId == visual.ownerUserId`: set Player attributes `ShrineAtkMult = result.buff.atkMult`, `ShrineMoveSpeedBonus = result.buff.moveSpeedBonus`, `ShrineBuffUntilServer = untilServer`.
   - Clear attributes helper `Present.clearShrineBuff(player)` (`ShrineAtkMult = 1`, `ShrineMoveSpeedBonus = 0`, `ShrineBuffUntilServer = 0`): call on `tryLeave`, `forgetPlayer`, `onDied`, `ClearReturnExpired` dissolve, `tryEnter` prior-instance dissolve/switch, and `Players.PlayerAdded` init.
3. **Server Attack Damage Hook (`CombatRuntimeAdapter.luau`)**:
   - In `onHitBoss` (right before `CheatRuntimeAdapter.resolveDealtDamage(player.UserId, ...)`) and `onHitFieldMobs` (right before `CheatRuntimeAdapter.resolveDealtDamage(player.UserId, ...)`):
     - Call `local shrineAtkMult = DungeonShrineRules.resolveActiveMultipliers(player:GetAttribute("ShrineAtkMult"), player:GetAttribute("ShrineMoveSpeedBonus"), player:GetAttribute("ShrineBuffUntilServer"), Workspace:GetServerTimeNow())`.
     - Pass `result.damage * shrineAtkMult` into `CheatRuntimeAdapter.resolveDealtDamage(player.UserId, result.damage * shrineAtkMult)`.
     - This cleanly scales both geared and starter (`equipmentStats == nil`) hunters without mutating any cached equipment table, and leaves Lobby `onHitDummy` / `onHitLobbyPlayer` untouched.

### 4.3 Client MoveSpeed & Buff Pill (`CombatController.client.luau`)
*(Store `DungeonShrineRules` on `C` and shrine UI handles/functions on `Hud` so `CombatController.client.luau` stays well under Luau's 200 local limit.)*
1. **WalkSpeed Integration**:
   - Inside the existing WalkSpeed calculation (`humanoid.WalkSpeed = 16 * (moveMult + nonCombatBonus + hasteBonus)`):
     - Call `local _, shrineMoveBonus = C.DungeonShrineRules.resolveActiveMultipliers(player:GetAttribute("ShrineAtkMult"), player:GetAttribute("ShrineMoveSpeedBonus"), player:GetAttribute("ShrineBuffUntilServer"), Workspace:GetServerTimeNow())`.
     - Add `shrineMoveBonus` into the multiplier sum: `16 * (moveMult + nonCombatBonus + hasteBonus + shrineMoveBonus)`.
2. **Compact Shrine Buff Badge**:
   - Mount `Hud.mountShrineBuff()` inside `WildHunterCombatHud` (`ResponsiveCanvas`) directly above `ShieldPanel` (`AnchorPoint = Vector2.new(0.5, 1)`, `Position = UDim2.new(0.5, 0, 1, -(C.HUD.bottomMargin + C.HUD.hotbarHeight + 46))`, `Size = UDim2.fromOffset(360, 30)`, `Visible = false` when inactive) so it never overlaps `ShieldPanel` (`bottomMargin + hotbarHeight + 8`, height `30`) or the bottom-right mobile touch pad.
   - Displays `LocalizationKeys.Combat_ShrineBuff_Label` (`Shrine +{atk}% ATK / +{spd}% SPD ({sec}s)` / `제단 버프 공격+{atk}% · 이속+{spd}% ({sec}초)`), refreshes on `ShrineAtkMult`/`ShrineMoveSpeedBonus`/`ShrineBuffUntilServer` attribute changes and ticks smoothly every frame/interval while active, hides automatically at `<= 0`s, and cleans up on `cleanup()`.
3. **Localization (`src/localization/WildHunter.csv`)**:
   - Add EN (`Source`) + KO (`ko`) rows:
     - `Dungeon.Shrine.Name`: `Buff Shrine` / `버프 제단`
     - `Dungeon.Shrine.Used`: `Shrine Activated` / `활성화 완료`
     - `Prompt.ActivateShrine`: `Activate Shrine` / `버프 받기`
     - `Combat.ShrineBuff.Label`: `Shrine +{atk}% ATK / +{spd}% SPD ({sec}s)` / `제단 버프 공격+{atk}% · 이속+{spd}% ({sec}초)`
   - Run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1`.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/DungeonShrineRules.spec.luau` verifies:
  1. First `activate` succeeds with exact `atkMult = 1.25`, `moveSpeedBonus = 0.20`, `expiresAt = now + 60`, and does not mutate input state.
  2. Second `activate` is rejected with `"AlreadyActivated"`.
  3. `resolveActiveMultipliers` returns active clamped multipliers before expiry, and `(1, 0, 0)` at/after expiry or on `nil`/`NaN`/`Inf` attributes.
  4. Excessive inputs are safely clamped (`atkMult <= 2.0`, `moveSpeedBonus <= 0.50`).
- [x] `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1` and `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` both exit 0 (`stylua` + `selene` + all Lune tests + localization audit).
- [x] Zero Roblox engine globals inside `Shared/Rules/DungeonShrineRules.luau`.

## 7. Completion Note
- **Done**: `2026-12-15`, `Grok 4.7 High`. `verify.ps1` `PASS 572/572 (73 files)`. Localization `372 -> 376 keys`.
- Pure `DungeonShrineRules` activates once (`atkMult = 1.25`, `moveSpeedBonus = 0.20`, `expiresAt = now + 60`), rejects a second activation and a non-finite clock or non-positive duration, and clamps excess bonuses to `atkMult <= 2` and `moveSpeedBonus <= 0.5`. `resolveActiveMultipliers` returns `(1, 0, 0)` at or after expiry and on nil/NaN/Inf timestamps.
- `Present.buildBuffShrine` places `Prop_DungeonBuffShrine` (whitebox gold crystal fallback) at `layout.rightShrinePos`. One activation broadcasts `ShrineAtkMult`, `ShrineMoveSpeedBonus`, and `ShrineBuffUntilServer` to current instance members. Attributes clear on leave, death, dissolve, floor switch, join, PlayerAdded, and expiry. Adapter main-chunk locals are 178.
- Field damage is `onHitMobs` (the field-mob hit path named `onHitFieldMobs` in the ticket) and `onHitBoss`, both before `resolveDealtDamage`. Lobby dummy and PVP hits are unchanged. WalkSpeed adds `ShrineMoveSpeedBonus`, and `Hud.mountShrineBuff` sits 8px above `ShieldPanel`.
- Out of scope files were not edited (Excel sheets, `FieldMobDomain`, `DungeonRuntimeDomain`, `DungeonHudController`). `docs/ARCHITECTURE.md` already described this contract.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-079.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope (no Excel sheets, FieldMobDomain, DungeonRuntimeDomain, or DungeonHudController edits).
Create pure DungeonShrineRules + unit tests, spawn the one-time Right-lane Buff Shrine at layout.rightShrinePos via Present methods in DungeonRuntimeAdapter (keep main-chunk locals <= 179 and clear shrine attributes on leave/death/dissolve/switch/join), multiply result.damage * shrineAtkMult in CombatRuntimeAdapter's onHitBoss & onHitFieldMobs before CheatRuntimeAdapter.resolveDealtDamage (leaving Lobby Dummy/PVP untouched), and wire ShrineMoveSpeedBonus + Hud.mountShrineBuff above ShieldPanel in CombatController without colliding with TempShield or the bottom-right mobile touch pad.
After updating src/localization/WildHunter.csv, run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1`.
Then run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, update TASK-079.md (Status -> DONE + Completion Note) and Section 6 of docs/CURSOR_SOLO_PROTOCOL.md, and report changed files and test summary concisely.
```
