# TASK-049: Face-Down 90° Skinned Boss Knockdown Pose, CC Telegraph Clear, and Boss Kill Reward Hardening & Display

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High` *(exact pure-Luau rotation/grounding contracts, retarget root-neutralization rule, server reward hardening, and ResponsiveCanvas toast spec are fully specified below)*
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: TODO
- **Pillar**: BossAction / Infra (Phase 4.8 — Boss Knockdown Polish & Reward Feedback)

## 1. Goal (1-2 sentences)
Rotate skinned `HumanoidRigDescription` bosses (`Stage1/Boss`) cleanly **90° forward face-down** looking at the arena floor (resting flush on top of the floor without flipping upside-down or sinking, and clearing any active telegraph immediately on CC interrupt), while hardening server boss-kill reward grants and displaying full boss rewards (`Gold`, `EXP`, `Materials`, `Accessory`, `Capture Cage`) on both 2D HUD and eye-level world loot popups.

## 2. Root-Cause Diagnosis
1. **Boss Knockdown Upside-Down / Sinking & Lingering Telegraph**:
   - `AnimationDriver.buildRetargetedKfs` retargets legacy R15 `Boss_AshWyvern_Knockdown_Loop`'s `LowerTorso` rotation onto Mixamo `mixamorig:Hips`, tilting the boss head-first/sideways instead of 90° face-down; meanwhile `measureAnimatedGroundSample` measures bone centers without mesh thickness, sinking half the torso underground.
   - `DungeonRuntimeAdapter.applyPlayerBossHit` only clears `visual.telegraph` on `bossKilled == true`, leaving red/amber telegraph cones frozen on the floor when `KnockedDown`, `Stunned`, `PartBreak`, or `Flinch` interrupts an active boss pattern.
2. **Boss Kill Rewards Invisible / Silent-Fail Risk**:
   - `FieldMobController.client.luau` (`onLoot`) completely ignores `body.gold` (`+450 Gold`) and `body.carriedEggId` (Boss Capture Cage), spawns 3D popups at `bossRoot.Position.Y + 3` (`9–17` studs high in the sky, off-camera), sets `AlwaysOnTop = false` (blocked by the 12-stud boss mesh), and fades them in `1.1s` during death slow-mo.
   - `DungeonHudController.client.luau` has no 2D Boss Clear Reward banner, so when `EggDropChance` (`0.35`) does not roll a cage, zero reward feedback appears on screen.
   - `EquipmentRuntimeAdapter.commitProfile` returns `false` silently without `warn(...)` if `DataConfig.check` rejects a profile, and `DungeonRuntimeAdapter` calls `grantHunterExp` before `grantGold` without guaranteeing a final `EquipmentRuntimeAdapter.pushState(userId)` or warning on grant failure.

## 3. Scope & Files
### Modify — Pure Rules & Tests (`--!strict`, ZERO Roblox globals)
- `src/ReplicatedStorage/Shared/Rules/BossPoseRules.luau`
- `src/ReplicatedStorage/Shared/Rules/RigRetargetRules.luau`
- `tests/unit/BossPoseAndFeel.spec.luau`
- `tests/unit/RigRetargetRules.spec.luau`

### Modify — Localization (edit CSV, then run `scripts/sync-content.ps1 -LocalizationOnly`)
- `src/localization/WildHunter.csv` *(regenerates `WildHunter.rojo.csv` and `src/ReplicatedStorage/Core/LocalizationKeys.luau`)*

### Modify — Core & Server Adapters
- `src/ReplicatedStorage/Core/AnimationDriver.luau`
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`
- `src/ServerScriptService/Server/Adapters/EquipmentRuntimeAdapter.luau`

### Modify — Client Controllers
- `src/StarterPlayer/StarterPlayerScripts/Client/FieldMobController.client.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/DungeonHudController.client.luau`

### Out of Scope (Do NOT touch)
- Excel data sheets (`src/ReplicatedStorage/Shared/Table/*.xlsx` / `.txt`).
- `default.project.json`, `PrefabRegistry.luau`, `PrefabContractRules.luau`, `BossCombatFSM.luau`, `FieldMobDomain.luau`, `MobCollisionRules.luau`, `CombatController.client.luau`, `IdleHudController.client.luau`, `EquipmentHudController.client.luau`, `DataConfig.luau`, `PlayerStore.luau`.
- Existing `BossPoseRules.resolveBossPose("KnockedDown", ...)` return values (keep legacy whitebox unit tests intact!).

## 4. Specification & Data Contracts

### 4.1 Pure Skinned Boss Face-Down 90° Knockdown Pose (`BossPoseRules.luau`)
Export in `src/ReplicatedStorage/Shared/Rules/BossPoseRules.luau`:
```luau
-- Returns (useFaceDownOverride, pitchDeg, rollDeg, rootOffsetY) for skinned HumanoidRigDescription bosses.
-- In Roblox right-handed coordinates (+X right, +Y up, -Z forward), applyBossRenderTransform applies
-- CFrame.Angles(-math.rad(pitchDeg), 0, math.rad(rollDeg)). pitchDeg = +90 maps +Y (head) to -Z (forward),
-- -Z (face/chest) to -Y (straight down at floor), and +Z (back) to +Y (sky).
function BossPoseRules.resolveSkinnedKnockdownPose(
	phase: string,
	standingFootOffset: number,
	lyingHalfHeight: number?
): (boolean, number, number, number)
```
- If `phase ~= "KnockedDown"` -> return `false, 0, 0, 0`.
- When `phase == "KnockedDown"`:
  - If `not isFinite(standingFootOffset) or standingFootOffset <= 0` -> return `true, 90, 0, 0`.
  - `local rawLying = positiveOr(lyingHalfHeight, standingFootOffset * DEFAULT_LYING_HEIGHT_RATIO)`
  - `local clampedLying = math.clamp(rawLying, math.min(standingFootOffset, MIN_GROUND_HALF_HEIGHT), standingFootOffset)`
  - `local rootOffsetY = clampedLying - standingFootOffset` *(always in `[-standingFootOffset, 0]`, resting the face-down body flush on top of the floor without sinking)*
  - Return `true, 90, 0, rootOffsetY`.

### 4.2 Neutralize Root Hip Rotation on Retargeted Knockdown Clips (`RigRetargetRules.luau` + `AnimationDriver.luau`)
1. Export in `src/ReplicatedStorage/Shared/Rules/RigRetargetRules.luau`:
   ```luau
   -- Returns true when a retargeted R15 clip should zero out LowerTorso rotation because the runtime adapter
   -- drives root pitch/roll directly (prevents double-rotation or upside-down flips on Knockdown clips).
   function RigRetargetRules.shouldNeutralizeRootRotation(clipName: string, r15PoseName: string): boolean
   ```
   - Returns `true` iff `r15PoseName == "LowerTorso"` and `type(clipName) == "string"` and `string.find(string.lower(clipName), "knockdown", 1, true) ~= nil`.
   - Returns `false` for all other poses (`UpperTorso`, `Head`, limbs) and all non-knockdown clips (`Idle`, `Stun`, `Death`, attacks, empty/non-string).
2. In `src/ReplicatedStorage/Core/AnimationDriver.luau` (`buildRetargetedKfs`):
   - Inside `for poseName, bone in mapped`, if `RigRetargetRules.shouldNeutralizeRootRotation(clipName, poseName)` is `true`, set `bonePose.CFrame = CFrame.identity` (copying `EasingStyle`, `EasingDirection`, `Weight = sourcePose.Weight`) instead of injecting the R15 `LowerTorso` tilt; keep all other limbs (`UpperTorso`, `Head`, arms, legs) retargeted normally!

### 4.3 Wire Face-Down Knockdown & CC Telegraph Clear (`DungeonRuntimeAdapter.luau`)
1. In `updateBossTargets(visual, dt)`:
   - Check `local isSkinnedBoss = model:FindFirstChildOfClass("HumanoidRigDescription") ~= nil`.
   - When `not useTilt`:
     - First check `if isSkinnedBoss`:
       ```luau
       local useFaceDown, kdPitch, kdRoll, kdOffsetY =
           BossPoseRules.resolveSkinnedKnockdownPose(boss.phase, visual.bossFootOffset, visual.bossLyingHalfHeight)
       ```
       - If `useFaceDown`: set `rootOffsetY = kdOffsetY`, `pitchDeg = kdPitch` (`90`), `rollDeg = kdRoll` (`0`).
     - Otherwise keep the existing `Stunned`/`Dead`/`KnockedDown` (`resolveAnimatedGroundOffsetY`), standing `HumanoidRigDescription` (`resolveStandingGroundCorrectionY`), and default `pitchDeg = 0, rollDeg = 0` branches unchanged.
   - Keep `useTilt == true` (whitebox boss) behavior unchanged.
2. In `applyPlayerBossHit(player, cmd)`:
   - When `visual ~= nil` and `outcome.bossKilled ~= true`:
     - If `outcome.triggeredKnockdown == true or outcome.triggeredStun == true or outcome.triggeredPartBreakStagger == true or outcome.triggeredFlinch == true`, call `Present.clearTelegraph(visual)` immediately so interrupted boss attacks never leave red/amber cones stuck on the floor.

### 4.4 Boss Kill Reward Hardening (`EquipmentRuntimeAdapter.luau` + `DungeonRuntimeAdapter.luau`)
1. **`EquipmentRuntimeAdapter.luau` (`commitProfile`)**:
   - If `DataConfig.check(nextProfile) ~= true`: `warn("[Equipment] DataConfig.check rejected profile update for userId=" .. tostring(userId))` and return `false`.
   - If `IdleLoopAdapter.updateProfile(userId, nextProfile) ~= true`: `warn("[Equipment] IdleLoopAdapter.updateProfile failed for userId=" .. tostring(userId))` and return `false`.
2. **`DungeonRuntimeAdapter.luau` (`applyPlayerBossHit` `if outcome.bossKilled then`)**:
   - Recipient fallback guard:
     ```luau
     local recipients = outcome.participantUserIds
     if #recipients == 0 then
         recipients = { player.UserId }
     end
     ```
   - Grant order per `userId` in `recipients`:
     1. If `outcome.goldReward > 0`: `local goldOk = IdleLoopAdapter.grantGold(userId, outcome.goldReward)` (warn if `not goldOk`).
     2. `local expOk = EquipmentRuntimeAdapter.grantHunterExp(userId, outcome.hunterExpReward)` (warn if `outcome.hunterExpReward > 0 and not expOk`).
     3. Roll `FieldMobDomain.rollMonsterDrops(bossMonster, ...)`: if `#items > 0`, `materialsGranted = EquipmentRuntimeAdapter.grantMaterials(userId, items)` (warn if `not materialsGranted`); process `droppedEggIds` via `startCarryCage` -> `grantDroppedEgg` -> `penFullEggIds` as before.
     4. `local accGranted, dropped = EquipmentRuntimeAdapter.grantBossAccessory(userId, floorCfg.bossMonsterId)` (warn if `not accGranted`).
     5. Call `EquipmentRuntimeAdapter.pushState(userId)` once after all grants so the client's Equipment snapshot has the latest Gold, HunterLv/EXP, Materials, and Accessories even if one step was a no-op.
   - `FieldLootNotify` payload:
     - Set `local lootY = if visual ~= nil then visual.layout.originY + 3.2 else anchorY` (eye-level above arena floor, never `bossRoot.Position.Y`!).
     - Pass `isBossKill = true`, `x = anchorX`, `y = lootY`, `z = anchorZ`, `gold = if outcome.goldReward > 0 then outcome.goldReward else nil`, `hunterExp = outcome.hunterExpReward`, `items = if materialsGranted then items else {}`, `accessory = accessory`, `carriedEggId = carriedEggId`, `placedEggIds = placedEggIds`, `penFullEggIds = penFullEggIds`.

### 4.5 Localization Keys (`src/localization/WildHunter.csv`)
Append these 3 keys to `src/localization/WildHunter.csv`, then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly`:
| Key | Source (`en-us`) | `ko` |
|---|---|---|
| `Loot.GoldGain` | `+{amount} Gold` | `+{amount} 골드` |
| `Loot.CageDrop` | `{name} Captured!` | `{name} 획득!` |
| `Boss.Reward.Title` | `BOSS CLEAR REWARDS` | `보스 처치 보상` |

### 4.6 Client Loot Popup & 2D Boss Clear Reward Banner (`FieldMobController.client.luau` + `DungeonHudController.client.luau`)
1. **`FieldMobController.client.luau`**:
   - In `makeLootPopup`: set `gui.AlwaysOnTop = true` so boss meshes never occlude loot text.
   - Add `life: number` to `LootPopup` (`LOOT_LIFE = 1.1` for field mobs, `BOSS_LOOT_LIFE = 2.6` when `body.isBossKill == true`), and use `popup.life` in `updateLoot(now)`.
   - In `onLoot(payload)`:
     - Append `body.carriedEggId` (if finite positive int) via `eggNames` using `LocalizationKeys.Loot_CageDrop` in `EMERALD_COLOR`.
     - Append `body.gold` (if finite `> 0`) using `LocalizationKeys.Loot_GoldGain` (`amount = BigNumberRules.format(gold)`) in `GOLD_COLOR`.
     - Keep `accessory`, `placedEggIds`, `penFullEggIds`, `items`, `hunterExp`.
     - When `body.isBossKill == true`, do NOT truncate `#lines` down to 1 under `reducedVfx` (cap at `math.max(4, ...)` so boss drops stay readable), and pass `Vector3.new(x, y, z)` directly (keep `Vector3.new(x, y + 3, z)` for non-boss mob kills).
2. **`DungeonHudController.client.luau`**:
   - Require `TableData` and `BigNumberRules` and build `itemNameKeys`, `eggNameKeys`, `accessoryNameKeys`, `gradeNameKeys` lookup maps once at startup (same pattern as `FieldMobController.client.luau`).
   - Add a non-blocking 2D **Boss Clear Reward Banner (`BossRewardToast`)** on `root` (`ResponsiveCanvas`, `AnchorPoint = (0.5, 0)`, positioned at `UDim2.new(0.5, 0, 0, hud.bossCalloutOffsetY + hud.bossCalloutHeight + 10)`, `Size = UDim2.fromOffset(720, 112)`, `Active = false`, `ZIndex = 7`, `Visible = false`, styled with `UITheme.applyPanelStyle` + `goldColor` rim):
     - Header `TextLabel`: `Localization.getText(LocalizationKeys.Boss_Reward_Title)` in `goldColor` (`maxSize = 26`).
     - Summary `TextLabel` (`TextWrapped = true`, `maxSize = 22`): concatenates all granted rewards from the `FieldLootNotify` payload with `"  ·  "` (Gold, EXP, Accessory `[Grade] Name`, Capture Cage, and Materials `+count Name`).
   - Inside the existing `lootInstance.OnClientEvent` listener (lines 1338–1342):
     - When `type(payload) == "table"` and `(payload :: { [string]: any }).isBossKill == true`, show `BossRewardToast` for `4.5` seconds (token-guarded so rapid kills reset the timer cleanly, and hidden in `cleanup()`).
     - Refresh localized text on `Localization.onChanged` while visible (or hide cleanly).

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `tests/unit/BossPoseAndFeel.spec.luau`:
  - Tests `BossPoseRules.resolveSkinnedKnockdownPose` for `"KnockedDown"` (returns `true, 90, 0, clampedLying - standingFootOffset`), non-knockdown phases (`false, 0, 0, 0`), default `lyingHalfHeight`, min/max clamping, and zero/negative/NaN `standingFootOffset`.
  - Existing `resolveBossPose("KnockedDown", false)` test remains green.
- [ ] `tests/unit/RigRetargetRules.spec.luau`:
  - Tests `RigRetargetRules.shouldNeutralizeRootRotation` returns `true` for `("Boss_AshWyvern_Knockdown_Loop", "LowerTorso")` and `("Stage1_Boss_Knockdown_Enter", "LowerTorso")`, and `false` for non-root poses (`"UpperTorso"`, `"Head"`, `"LeftUpperArm"`), non-knockdown clips (`"Boss_AshWyvern_Idle"`, `"Boss_AshWyvern_Stun_Loop"`, `"Boss_AshWyvern_Death"`), and empty strings.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly` runs cleanly with EN + KO entries synced into `WildHunter.rojo.csv` and `LocalizationKeys.luau`.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + content checks + all `lune` tests).
- [ ] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-049.md and implement strictly within its Scope & Files and Data Contracts.
Append the 3 new localization keys to src/localization/WildHunter.csv and run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly` (never hand-edit WildHunter.rojo.csv or LocalizationKeys.luau).
Do NOT modify anything listed under Out of Scope (no .xlsx/.txt changes, no default.project.json or DataConfig changes, and keep legacy BossPoseRules.resolveBossPose whitebox return values unchanged).
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files and test summary concisely.
```
