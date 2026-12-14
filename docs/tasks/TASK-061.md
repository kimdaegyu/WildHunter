# TASK-061: Runtime Integration — Full-Charge Character Body VFX, Overdrive Q Finish, Target Soft-Stop Lunge & Field Hitstop/Cooldown Sync

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Wire `TASK-060`'s Full-Charge Overdrive Buff, character body VFX (`WeaponDataSheet.FullChargeBuffVfx`), `OVERDRIVE FINISH!` Special presentation, `Skill1` Target Soft-Stop lunge against Bosses, field mob kill cooldown reduction sync, and Field-vs-Boss hitstop split into the server and client combat adapters.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/VfxContractRules.luau`
- `src/ReplicatedStorage/Shared/Rules/CombatFeelRules.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/VfxManager.luau`
- `src/ServerScriptService/Server/Adapters/CombatRuntimeAdapter.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau`
- `tests/unit/VfxContractRules.spec.luau`
- `tests/unit/CombatFeelRules.spec.luau`

### Out of Scope (Do NOT touch)
- `CombatActionFSM.luau`, `CombatSessionDomain.luau`, `CombatTableLoader.luau` (implemented in `TASK-060`; consume their exported APIs only).
- `FieldMobDomain.luau`, `FieldMobController.client.luau` (`TASK-062`).
- `ResponsiveUiRules.luau` / jump & touch pad controls (`TASK-059`).
- Any `.xlsx` / `.txt` / `.csv` files.

## 3. Reference (Optional — KDS Reuse)
- Depends on `TASK-060` (`WeaponStatsEntry.fullChargeBuff*`, `CombatSessionDomain.applyFieldKillCooldownReduce`, `CombatActionFSM.reduceSkillCooldowns`).

## 4. Specification & Data Contracts

### 4.1 Pure VFX & Feel Rules (`VfxContractRules.luau`, `CombatFeelRules.luau`)
1. **`VfxContractRules.luau`**:
   - Register the 4 Full-Charge body aura VFX entries in `defaultZone1VfxManifest()` under category `"World"` (or `"CombatHit"` — use `"CombatHit"`, `essential = true`, `defaultLifetimeSec = 4.5`, `minCooldownSec = 0`):
     - `VFX_Buff_Overdrive_Greatsword`
     - `VFX_Buff_Overdrive_Hammer`
     - `VFX_Buff_Overdrive_DualBlades`
     - `VFX_Buff_Overdrive_Staff`
   - Export pure resolver:
     ```luau
     export type CharacterAuraSpec = {
     	vfxName: string,
     	primaryColor: RgbColor,
     	rimColor: RgbColor,
     	particleRate: number,
     	fillTransparency: number,
     	essential: boolean,
     }

     function VfxContractRules.resolveCharacterAuraSpec(
     	vfxName: string,
     	reducedVfx: boolean
     ): CharacterAuraSpec?
     ```
     - Returns `nil` for blank/unknown names.
     - Distinct palettes per weapon:
       - `VFX_Buff_Overdrive_Greatsword`: crimson/amber (`{ r = 255, g = 96, b = 48 }`, rim `{ r = 255, g = 196, b = 64 }`)
       - `VFX_Buff_Overdrive_Hammer`: molten gold (`{ r = 255, g = 190, b = 40 }`, rim `{ r = 255, g = 235, b = 140 }`)
       - `VFX_Buff_Overdrive_DualBlades`: electric cyan/violet (`{ r = 56, g = 216, b = 255 }`, rim `{ r = 180, g = 120, b = 255 }`)
       - `VFX_Buff_Overdrive_Staff`: arcane violet/cyan (`{ r = 176, g = 96, b = 255 }`, rim `{ r = 96, g = 235, b = 255 }`)
     - Scales `particleRate` down (e.g., `24 -> 8`) when `reducedVfx == true`.

2. **`CombatFeelRules.luau`**:
   - Export two pure helpers:
     ```luau
     -- Clamps field normal mob hitstop to fieldCapSec (e.g., 0.025s) so wide cleaves stay fluid.
     function CombatFeelRules.resolveFieldMobHitstop(
     	baseSec: number,
     	fieldCapSec: number,
     	reducedVfx: boolean
     ): number

     -- Computes remaining lunge distance when a high-distance gap-closer (e.g., Skill1 = 18..22 studs)
     -- approaches a Boss target along the attacker's facing ray.
     -- If targetForwardDist is finite and > 0 and <= desiredDist + stopMargin, clamps movement so the
     -- hunter stops cleanly at stopMarginStuds (default 5.5) in front of the target (min 0).
     function CombatFeelRules.computeSoftStopMoveDist(
     	desiredDist: number,
     	targetForwardDist: number?,
     	stopMarginStuds: number?
     ): number
     ```

### 4.2 Character Body Aura Driver (`VfxManager.luau`)
Export:
```luau
function VfxManager.setCharacterAura(character: Model, vfxName: string?)
```
- When `vfxName == nil` or `""`: cleanly destroy/disconnect any active aura tracked on `character` (idempotent).
- When `vfxName` matches `VfxContractRules.resolveCharacterAuraSpec(vfxName, reducedVfx)`:
  - If the same `vfxName` is already attached to `character`, no-op (zero per-frame rebuilds).
  - First look for an authored prefab under `ReplicatedStorage/Assets/VFX/<vfxName>`; if present, clone and weld/attach onto `character:FindFirstChild("UpperTorso") or character:FindFirstChild("HumanoidRootPart")`.
  - Otherwise build a lightweight procedural whitebox body aura on torso/root: a rising `ParticleEmitter` + subtle `PointLight` + `Highlight` rim (`FillTransparency = spec.fillTransparency`, `OutlineColor = spec.rimColor`) without colliding with `CombatIFrame`/`SuperArmor` highlights (name it `"CombatOverdriveAura"`).
  - Auto-clean on `character.Destroying` and inside `VfxManager.cleanup()`.

### 4.3 Server Replication & Field Kill Cooldown Sync (`CombatRuntimeAdapter.luau`)
1. **Replicate Full-Charge Buff to All Clients via Player Attributes** (clock-skew-safe using `Workspace:GetServerTimeNow()`):
   - Helper `syncBuffAttributes(player: Player, state: CombatSessionDomain.CombatantState, nowOs: number)`:
     - Computes `remaining = math.max(0, state.fullChargeBuffUntil - nowOs)`.
     - If `remaining > 0 and state.fullChargeBuffVfx ~= ""`:
       - `player:SetAttribute("FullChargeBuffUntilServer", Workspace:GetServerTimeNow() + remaining)`
       - `player:SetAttribute("FullChargeBuffMult", state.fullChargeBuffMult)`
       - `player:SetAttribute("FullChargeBuffVfx", state.fullChargeBuffVfx)`
     - Else clear: `FullChargeBuffUntilServer = 0`, `FullChargeBuffMult = 1`, `FullChargeBuffVfx = ""`.
   - Call `syncBuffAttributes` after every accepted hit (Dummy, Boss, Field Mob, PVP), on `SwitchWeapon`, and on character death/respawn.
2. **Enrich `CombatHitBroadcast` Payloads**:
   - Include `fullChargeBuffTriggered = result.fullChargeBuffTriggered`, `fullChargeBuffMult = result.fullChargeBuffMult`, `isOverdriveFinish = result.isOverdriveFinish`, and `isFieldMob = true` (on field mob cleave hits).
3. **Field Cleave Wide Target Cap + Kill Cooldown Reduction**:
   - Pass `loaded.fieldCleaveMaxTargetsWide` into `CombatTableLoader.cleaveSpecFor(state.weaponType, slot, loaded.fieldCleaveMaxTargetsWide)`.
   - After `dungeonAdapter().applyPlayerMobCleave` returns `killedCount > 0`:
     - Update `state` via `CombatSessionDomain.applyFieldKillCooldownReduce(state, now, killedCount, loaded.fieldKillSkillCooldownReduceSec)`.
     - Fire `CombatHitBroadcast:FireClient(player, { event = "FieldKillCooldown", attackerUserId = player.UserId, reduceSec = killedCount * loaded.fieldKillSkillCooldownReduceSec })`.

### 4.4 Client Presentation, Soft-Stop & Hitstop Split (`CombatController.client.luau`)
1. **Character Body VFX Sync (Local + Nearby Players)**:
   - On `RenderStepped` (throttled or lightweight attribute check across `Players:GetPlayers()`): read `FullChargeBuffUntilServer` and `FullChargeBuffVfx`. When `Workspace:GetServerTimeNow() < untilServer and vfxName ~= ""`, call `VfxManager.setCharacterAura(character, vfxName)`; otherwise call `VfxManager.setCharacterAura(character, nil)`.
2. **Overdrive Popups & Enhanced Q Finish**:
   - When `onHitBroadcast` arrives for local attacker:
     - If `body.fullChargeBuffTriggered == true`: show `Present.popupAbovePlayer(Localization.getText(LocalizationKeys.Combat_Overdrive_Popup, nil, { mult = string.format("%.2g", body.fullChargeBuffMult or 1.5) }), C.GOLD_COLOR)` + `CameraShakeDriver.triggerFovPunch("Medium")`.
     - If `body.isOverdriveFinish == true`: show `Present.popupAbovePlayer(Localization.getText(LocalizationKeys.Combat_OverdriveFinish_Popup), C.CRIMSON_COLOR)` + `CameraShakeDriver.triggerPreset("Ultra")` + `CameraShakeDriver.triggerFovPunch("Ultra")`.
3. **Field Kill Cooldown Reduction**:
   - When `body.event == "FieldKillCooldown"` for local player and `reduceSec > 0`: update `fsmState = CombatActionFSM.reduceSkillCooldowns(fsmState, reduceSec)` so HUD cooldown overlays snap down immediately.
4. **Field vs. Boss Hitstop Split**:
   - For predicted and server-confirmed field mob hits (`isFieldMob == true`), use `CombatFeelRules.resolveFieldMobHitstop(moveHitstop, fieldMobHitstopSec, settings.reducedVfx)` (`0.025s` cap). Boss hits retain full `CombatFeelRules.getHitstopForHitZone`.
5. **Target Soft-Stop on `Skill1` Lunge**:
   - When `fsmState.phase == "Attacking" and fsmState.activeMove == "Skill1"` and `liveBossRoot ~= nil`, compute forward projection of `(liveBossRoot.Position - rootPart.Position)` along `fsmState.facing` (only if lateral offset `<= 10` studs and `forward > 0`), and clamp horizontal lunge displacement via `CombatFeelRules.computeSoftStopMoveDist` using `stopMargin = math.max(5.5, Present.readBossCoreRadius(liveBoss) + 1.5)` so `Skill1` dashes stop right in front of the Boss instead of overshooting!

### 4.5 Edge Cases
- Switching weapons or dying while Full-Charge buff is active MUST immediately clear both server attributes and client body VFX (`VfxManager.setCharacterAura(char, nil)`).
- Missing `ReplicatedStorage/Assets/VFX/VFX_Buff_Overdrive_*` prefabs MUST fall back cleanly to procedural body aura with zero warnings.
- `Skill1` aimed away from the Boss (or in open Field with no Boss) MUST travel the full `18–22` studs uninhibited.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `VfxContractRules.spec.luau` verifies all 4 `VFX_Buff_Overdrive_*` manifest entries, `resolveCharacterAuraSpec` color/rate scaling under `reducedVfx`, and `nil` on unknown/empty names.
- [x] `CombatFeelRules.spec.luau` verifies `resolveFieldMobHitstop` clamping and `computeSoftStopMoveDist` (open field full travel, boss in front stops at margin, already inside margin returns 0, NaN/negative safe).
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0.
- [x] Zero Roblox engine globals inside `Shared/Rules/`.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-061.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope.
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files and test summary concisely.
```

## 7. Result
- `verify.ps1` PASS `485/485` (67 files).
- Full-charge hits replicate `FullChargeBuff*` attributes; clients attach weapon overdrive body auras and show `OVERDRIVE` / `OVERDRIVE FINISH!` popups.
- Field cleaves use the wide target cap, cap field hitstop at `0.025s`, and shave Skill1/Skill2 cooldowns on kills. `Skill1` lunges soft-stop in front of a live boss.
- Changed files: `VfxContractRules.luau`, `CombatFeelRules.luau`, `VfxManager.luau`, `CombatRuntimeAdapter.luau`, `CombatController.client.luau`, matching specs, plus `DungeonRuntimeAdapter.luau` so field cleave returns `killedCount` and broadcasts carry overdrive / `isFieldMob` flags.
