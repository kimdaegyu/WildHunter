# TASK-198: Fix Zero-Damage Hit SFX, Charge Pulse Ground Height & Death Weapon Loop

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High`
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (PASS 1040/1040, 110 files)
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Fix three combat polish bugs: suppress hit impact SFX whenever no HP damage is actually dealt by the server, emit charge-stage expanding ring pulses from the ground beneath the player's feet instead of their waist, and stop the equipped weapon from repeatedly detaching and snapping back to the player's hand after dying in a dungeon.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/CombatFeelRules.luau`
- `src/ReplicatedStorage/Shared/Rules/VfxContractRules.luau`
- `src/ReplicatedStorage/Shared/Rules/LobbyLayoutRules.luau`
- `src/ServerScriptService/Server/Adapters/CombatRuntimeAdapter.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau`
- `tests/unit/CombatFeelRules.spec.luau`
- `tests/unit/VfxContractRules.spec.luau`
- `tests/unit/LobbyLayoutRules.spec.luau`

### Out of Scope (Do NOT touch)
- Do NOT change server damage formulas, boss hitbox sizes, or combat move timings.
- Do NOT change `DungeonRuntimeAdapter.luau`, `DungeonHudController.client.luau`, `IdleHudController.client.luau`, or `VfxManager.luau` pool behavior.
- Do NOT alter Training Dummy auto-training SFX (`fireAutoDummyStrike`, since the dummy has no HP bar).

## 3. Reference (Optional — KDS Reuse)
- Root causes verified in current codebase:
  - **Item 5 (Zero-HP Hit SFX)**: `CombatController.client.luau` lines 1185–1190 (`triggerPredictedImpact`) plays `SoundManager.playCue` speculatively on client overlap BEFORE server damage confirmation, so server-rejected or 0-damage swings still emit hit SFX. Meanwhile `onCombatHit` (line 3607) does not check `damage > 0` before playing SFX.
  - **Item 11 (Charge Pulse Waist Height)**: `CombatController.client.luau` line 1635 (`Present.triggerChargeStageFeedback`) passes `root.Position` (`HumanoidRootPart` center = waist height) to `VfxManager.playChargePulse`.
  - **Item 13 (Death Weapon Drop/Snap Loop)**: `CombatRuntimeAdapter.luau` line 1979 calls `refreshWeaponVisual(player, now)` every `VISUAL_SCAN_SEC = 0.2s` without checking whether `humanoid` is dead; `placeWeapon` repeatedly sets `visual.weld.Part0 = host` on the dead character while Roblox's `Dead` state breaks joints, causing the weapon to fall and snap back every 0.2s.

## 4. Specification & Data Contracts
- **A. Item 5 — Server-Confirmed Damage-Only Hit SFX**:
  1. In `src/ReplicatedStorage/Shared/Rules/CombatFeelRules.luau`:
     - Keep existing `CombatFeelRules.shouldPlayBroadcastHitSfx(...)` signature and behavior intact for backward compatibility with existing tests.
     - Add pure helper:
       ```luau
       -- Returns true only when appliedDamage is finite and strictly > 0, then applies
       -- broadcast hit SFX debounce rules (treating confirmed hits as authoritative, not pre-played).
       function CombatFeelRules.shouldPlayConfirmedHitSfx(
           appliedDamage: number?,
           isLocalAttacker: boolean,
           isCrit: boolean,
           lastLocalImpactAt: number?,
           now: number,
           debounceSec: number?
       ): boolean
       ```
       - If `type(appliedDamage) ~= "number" or appliedDamage ~= appliedDamage or appliedDamage <= 0 or appliedDamage >= math.huge`, return `false`.
       - Otherwise delegate to `CombatFeelRules.shouldPlayBroadcastHitSfx(isLocalAttacker, isCrit, false, lastLocalImpactAt, now, debounceSec)`.
  2. In `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau`:
     - In `triggerPredictedImpact(...)` (lines 1185–1190): **remove** the speculative `SoundManager.playCue(cue, ...)` call and **remove** `audioState.lastLocalImpactAt = os.clock()` so client prediction never emits a hit SFX when HP does not drop! (Keep `predictedHitPending` for hitstop/shake/VFX dedup.)
     - In `onCombatHit(...)` (lines 3655–3679):
       - Resolve `hitZone`: `if body.isWeakPoint == true then "Weak" else nil` and `isBroken`: `brokenPartId ~= nil`.
       - Pass `hitZone` and `isBroken` into `CombatFeelRules.resolveHitImpactCue(...)`.
       - Gate `SoundManager.playCue(cue, ...)` with `CombatFeelRules.shouldPlayConfirmedHitSfx(damage, isLocalAttacker, if isDummyTarget then false else isCrit, audioState.lastLocalImpactAt, os.clock())`.
       - Also ensure `damage <= 0` skips damage popup & hit VFX/SFX appropriately (if `damage <= 0`, do NOT play hit SFX).

- **B. Item 11 — Charge Pulse Ring on Ground Beneath Feet**:
  1. In `src/ReplicatedStorage/Shared/Rules/VfxContractRules.luau`:
     - Add pure helper:
       ```luau
       -- Computes ground-level Y right beneath a character's feet for floor-emitted ring VFX.
       -- Formula: rootY - (rootSizeY * 0.5 + hipHeight) + groundOffset (default 0.15 studs).
       -- Falls back safely to rootY - 2.85 + groundOffset if rootSizeY or hipHeight is non-finite/negative.
       function VfxContractRules.computeGroundFeetY(
           rootY: number,
           rootSizeY: number?,
           hipHeight: number?,
           groundOffset: number?
       ): number
       ```
       - If `rootY` is non-finite, return `0`.
       - Default `groundOffset = 0.15` (if nil or non-finite).
       - If `rootSizeY` and `hipHeight` are finite and `>= 0` (with `rootSizeY > 0`), return `rootY - (rootSizeY * 0.5 + hipHeight) + offset`.
       - Otherwise return `rootY - 2.85 + offset`.
  2. In `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau`:
     - In `Present.triggerChargeStageFeedback(stage, isOvercharged)` (lines 1633–1636):
       - Read `local humanoid, root = currentBody()`.
       - Compute `local feetY = VfxContractRules.computeGroundFeetY(root.Position.Y, root.Size.Y, if humanoid ~= nil then humanoid.HipHeight else nil, 0.15)`.
       - Call `VfxManager.playChargePulse(Vector3.new(root.Position.X, feetY, root.Position.Z), pulseSpec)`.

- **C. Item 13 — Stop Equipped Weapon Drop/Snap Loop on Death**:
  1. In `src/ReplicatedStorage/Shared/Rules/LobbyLayoutRules.luau`:
     - Add pure helper:
       ```luau
       -- Returns true only while the character has a live Humanoid (finite Health > 0 and not Dead state).
       function LobbyLayoutRules.shouldRenderWeaponVisual(
           humanoidHealth: number?,
           isDeadState: boolean
       ): boolean
       ```
       - Returns `false` if `isDeadState == true`, or `type(humanoidHealth) ~= "number"`, or `humanoidHealth ~= humanoidHealth`, or `humanoidHealth <= 0`, or `humanoidHealth >= math.huge`. Otherwise `true`.
  2. In `src/ServerScriptService/Server/Adapters/CombatRuntimeAdapter.luau`:
     - Add local helper `isCharacterAlive(character: Model?): boolean`:
       - Returns `false` if `character == nil or character.Parent == nil`.
       - Finds `Humanoid`; returns `LobbyLayoutRules.shouldRenderWeaponVisual(humanoid.Health, humanoid:GetState() == Enum.HumanoidStateType.Dead)`.
     - In `refreshWeaponVisual(player, now)` (line 545):
       - Immediately check `if not isCharacterAlive(player.Character) then destroyVisual(player.UserId); return end`.
     - In `ensureVisual(player, weaponType)` (line 439):
       - Guard `if not isCharacterAlive(character) then destroyVisual(player.UserId); return nil end`.
     - In BOTH `humanoid.Died` listeners inside `watchPlayer` (lines 1841 and 1863):
       - Call `destroyVisual(player.UserId)` immediately on death so no unanchored `CanCollide=false` weapon falls through the floor or re-attaches on the next `Heartbeat` scan.
       - On respawn (`CharacterAdded`), the existing `task.defer -> refreshWeaponVisual(player, os.clock())` cleanly restores the weapon.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `tests/unit/CombatFeelRules.spec.luau` tests `shouldPlayConfirmedHitSfx` for `damage = 0`, negative, NaN, Inf (all `false`), positive damage (plays on first hit, debounces rapid duplicates, allows crit/witness).
- [ ] `tests/unit/VfxContractRules.spec.luau` tests `computeGroundFeetY` for R15 standard (`rootY=10, rootSizeY=2, hipHeight=2 -> 7.15`), custom offset, missing/invalid hipHeight fallback, and NaN `rootY`.
- [ ] `tests/unit/LobbyLayoutRules.spec.luau` tests `shouldRenderWeaponVisual` for alive (`100, false -> true`), dead health (`0, false -> false`), dead state (`100, true -> false`), negative/nil/NaN/Inf (`false`).
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + all `lune` tests).
- [ ] Zero Roblox engine globals inside `Shared/Rules/`.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-198.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope. Do NOT update docs/HANDOFF.md.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter CombatFeel -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-198.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
