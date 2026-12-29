# TASK-236: Boss Revive & 3-Minute Timer Runtime Wiring, Downed State, Monthly Upsell & HUD

- **Owner**: Antigravity (`Gemini Neon`)
- **Recommended Model**: Antigravity `Gemini Neon` *(complex cross-system server/client sync: lethal-hit Downed interception without Roblox forced respawn, invulnerability & resource reset, live Monetization purchase callback unlocking revive while downed, 3-minute timer sync & warning SFX)*
- **Status**: DONE (`1125/1125` tests passing, `verify.ps1` exit 0)
- **Pillar**: BossAction
- **Depends On**: `TASK-235` (`DONE`)

## 1. Goal (1-2 sentences)
Wire the `TASK-235` pure boss revive and 3-minute encounter timer domain into Roblox Server Adapters (`DungeonRuntimeAdapter`, `CombatRuntimeAdapter`, `MonetizationAdapter`) and Client Controllers (`DungeonHudController`, `CombatController`), including lethal-hit Downed interception, opposite-side safe revive with 3s invulnerability, instant Monthly Boost purchase unlock from the death overlay, and responsive HUD timer/revive displays.

## 2. Scope & Files
### Create / Modify
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`
- `src/ServerScriptService/Server/Adapters/CombatRuntimeAdapter.luau`
- `src/ServerScriptService/Server/Adapters/MonetizationAdapter.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/DungeonHudController.client.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau`
- `tests/unit/BossReviveRules.spec.luau` (only if additional pure helper coverage is needed)

### Out of Scope (Do NOT touch)
- Tutorial (`Buff Chick`) death/respawn flow (`TutorialStart` stays unchanged)
- Field Mob death/respawn flow (`DungeonEntrance` stays unchanged)
- 1F Lobby PVP death flow
- `PlayerStore.luau` / `DataConfig.luau` (no DataStore schema changes)
- `ServerStorage/Prefabs/*`, `default.project.json`

## 3. Specification & Integration Contracts

### 3.1 Server Authority (`DungeonRuntimeAdapter` + `CombatRuntimeAdapter` + `MonetizationAdapter`)
1. **Lethal-Hit Interception → Downed State (B1F–B15F Boss Arena Only)**:
   - Whenever a boss attack or boss hazard would reduce a participant's `Humanoid.Health` to `<= 0` inside a non-tutorial Boss Arena:
     - Intercept before `Humanoid.Died` triggers: clamp `Humanoid.Health = 1` (or disable `Enum.HumanoidStateType.Dead` on the character while inside B1F–B15F boss arena and keep logical downed flag `BossDowned = true` attribute + `Health` display `0` in HUD state).
     - Call `DungeonRuntimeDomain.markPlayerDownedInBoss(world, data, userId, now)`.
     - Lock player movement (`WalkSpeed = 0`, `JumpPower = 0`, clear combat action/overdrive/gauge in `CombatRuntimeAdapter`), play knocked-out pose/state, grant damage immunity while downed, and push updated floor snapshot to all floor members.
   - **All-Downed Boss Standby**: When all players in `bossZonePlayers` are downed, smoothly return boss visual toward arena center/idle stance without resetting encounter.
   - **Safety Fallback**: If a downed player somehow triggers Roblox `Humanoid.Died` (e.g., void/Reset Character menu), treat as `revivePlayerOutside` cleanly so no soft-lock occurs.
2. **Remote Actions (`DungeonAction`)**:
   - `"ReviveInDungeon"`: rate-limited (`RequestGate`). Checks `MonetizationRules.isMonthlyBoostActive(profile.monthlyBoostExpiresAt, os.time())`. Calls `DungeonRuntimeDomain.revivePlayerInDungeon(...)`. On success:
     - Computes opposite-side safe arena coordinate via `BossReviveRules.computeSafeRevivePosition(...)`.
     - Teleports player cleanly (`PivotTo`, zero velocity, facing boss), restores `Humanoid.Health = Humanoid.MaxHealth`, restores movement speed, clears `BossDowned` attribute, sets `BossReviveInvulnUntil = now + invulnSec` (`3s` server-authoritative damage & hazard immunity), resets Combat Gauge & Overdrive via `CombatRuntimeAdapter`, preserves `BuffShrine` attributes, and broadcasts `PlayerRevive` SFX cue.
   - `"ReviveOutside"`: rate-limited (`RequestGate`). Allowed immediately while downed. Calls `DungeonRuntimeDomain.revivePlayerOutside(...)`, clears `BossDowned`, restores `Humanoid.Health = Humanoid.MaxHealth`, restores movement, teleports to `BossEntrance`, and resets boss visual if `bossResetSeq` incremented.
3. **Instant Monthly Boost Unlock While Downed (`MonetizationAdapter` hook)**:
   - Expose a server-side callback/signal on `MonetizationAdapter` when a player's Monthly Boost purchase succeeds (`ProcessReceipt`).
   - `DungeonRuntimeAdapter` subscribes and immediately calls `pushFloor(ownerId)` for that player's active floor so their Death Overlay transitions from `Monthly Upsell` to active `Revive in Dungeon` (with any remaining 10s cooldown preserved) without re-dying or relogging.
4. **3-Minute Timer Expiration (`BossTimerExpired`)**:
   - On `BossTimerExpired` event from `DungeonRuntimeDomain.stepFloor`:
     - Clear `BossDowned` and restore `Humanoid.Health = Humanoid.MaxHealth` + movement for all `ejectedUserIds`.
     - Teleport all `ejectedUserIds` to `BossEntrance`, reset boss visual (`Present.resetBossVisual`), unlock barrier, and include `timerExpiredSeq` / toast event in `DungeonStateSync` so clients display `Boss.Timer.ExpiredBanner`.
5. **Boss Clear Auto-Recovery**:
   - When the boss dies, any downed participant in `participantUserIds` immediately clears `BossDowned`, restores `Humanoid.Health = Humanoid.MaxHealth` + movement, and receives full Boss Clear rewards (Capture Cage, drops, EXP, Gold).
6. **Snapshot Payload Additions (`DungeonStateSync`)**:
   - Per-floor `boss`: `timerRemainingSec: number?`, `timerLimitSec: number`, `timerWarnThresholdSec: number`, `timerExpiredSeq: number`.
   - Per-player `localRevive`: `{ isDowned: boolean, usedCount: number, freeMaxCount: number, isUnlimited: boolean, cooldownRemainingSec: number, autoOutsideRemainingSec: number, monthlyPriceRobux: number }`.
   - Per-member status in `partyMembers`: `isDowned: boolean`.

### 3.2 Client HUD & Combat Controls (`DungeonHudController` + `CombatController`)
1. **ResponsiveCanvas Compliance (`docs/UI_GUIDELINES.md`)**:
   - All new HUD elements live inside `ResponsiveCanvas` (`1920×1080` virtual layout) and strictly avoid Bottom-Right (`Y >= 0.66`).
2. **Boss HUD — Timer & Remaining Revive Badge** (visible while inside B1F–B15F Boss Arena):
   - **3-Minute Timer (`MM:SS`)** attached near the top Boss HP bar:
     - Shows `03:00` countdown once started.
     - At `<= 10s`: turns **crimson red** (`#EF4444`) with subtle pulse and plays `SoundManager.play("BossTimerWarn")` once per integer second crossing (`10, 9, ..., 1`).
   - **Remaining Revive Counter** beside/below the Boss HP bar:
     - Standard: `부활: 2/2` (`Revives: 2/2`), dims when `0/2`.
     - Monthly Boost: gold badge `부활: ∞` (`Revives: ∞`).
3. **Downed / Death Choice Overlay**:
   - Displays dark vignette + modal card (`YOU WERE DEFEATED` / `전투 불능`) + remaining revives + auto-outside countdown (`autoOutsideRemainingSec` once 10s ends).
   - **`던전내 부활` (`Revive in Dungeon`)**:
     - During 10s cooldown: disabled, updates live `10s..1s`.
     - After 10s with remaining free revive OR Monthly Boost: enabled green/primary button; fires `DungeonAction("ReviveInDungeon")`.
     - When `0` free revives and no Monthly Boost: disabled/replaced with prominent gold **`월정액 — 무한 부활 (299 R$)`** CTA button firing `MonetizationAction("PromptMonthlyBoost")` (same remote used by existing Monthly Boost shop button).
   - **`던전밖 부활` (`Revive Outside`)**: **immediately enabled** on death; fires `DungeonAction("ReviveOutside")`.
4. **Input Lock & Invulnerability Feedback (`CombatController`)**:
   - While local player has `BossDowned == true`, suppress all attack/charge/dodge/skill/jump inputs and hide combat action error spam.
   - Show brief shield/blink feedback during 3s `BossReviveInvuln` window.

## 4. Acceptance Criteria
- [ ] All automated checks pass: `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0`.
- [ ] Clean connection/task cleanup on `PlayerRemoving`, `BossReset`, and floor leave (zero leaked `RBXScriptConnection`s).
- [ ] Manual Studio Verification Checklist provided to the user covering:
  1. Solo B1F Boss: die twice → 10s countdown → revive at opposite safe side with 3s invuln & reset gauge/overdrive (shrine buff kept) → 3rd death shows Monthly Upsell → immediate `Revive Outside` resets boss & restores `2/2`.
  2. Boss 3-minute timer starts on first aggro, turns red + plays `BossTimerWarn` at `<= 10s`, resets boss & ejects players at `00:00`.
  3. Party play: 1 downed while teammate kills boss → downed player auto-recovers and receives full rewards; AFK downed player auto-exits after 40s (`10s + 30s`).
  4. Mobile/Tablet/PC windowed HUD layout check (no overlap with Bottom-Right `Y >= 0.66`).
