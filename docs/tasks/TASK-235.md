# TASK-235: Boss Revive System & 3-Minute Encounter Timer — Pure Rules, Domain & Content Tables

- **Owner**: Antigravity (`Gemini Neon`) *(implemented directly per user request)*
- **Recommended Model**: Cursor `Grok 4.7 High`
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (`1125/1125` tests passing, `verify.ps1` exit 0)
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Add data-driven constants, sound/localization entries, pure `BossReviveRules`, and `DungeonRuntimeDomain` pure state transitions for the B1F–B15F Boss Arena Downed/Revive system (2 free revives per encounter, 10s cooldown, unlimited with Monthly Boost, 30s AFK auto-outside timeout) and 3-minute Boss encounter timer (starts on first aggro target, 10s red warning threshold, resets boss on timeout).

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Table/ConstDataSheet.xlsx` (plus run `scripts/sync-content.ps1` to regenerate `.txt`)
- `src/ReplicatedStorage/Shared/Table/SoundDataSheet.xlsx` (plus run `scripts/sync-content.ps1` to regenerate `.txt`)
- `src/localization/WildHunter.csv` (plus run `scripts/sync-content.ps1` to regenerate `WildHunter.rojo.csv` & `LocalizationKeys.luau`)
- `src/ReplicatedStorage/Shared/Config/DungeonTableLoader.luau` (load new revive/timer constants with safe defaults)
- `src/ReplicatedStorage/Shared/Rules/BossReviveRules.luau` *(new pure module)*
- `src/ServerScriptService/Server/Domain/DungeonRuntimeDomain.luau` (integrate Downed state, revive counts/cooldowns/timeout, 3-minute encounter timer, timeout reset, and boss clear auto-recovery)
- `tests/unit/BossReviveRules.spec.luau` *(new)*
- `tests/unit/DungeonRuntimeDomain.spec.luau` *(extend tail with revive & 3-minute timer cases)*

### Out of Scope (Do NOT touch)
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau` (handled in `TASK-236`)
- `src/ServerScriptService/Server/Adapters/CombatRuntimeAdapter.luau` (handled in `TASK-236`)
- `src/ServerScriptService/Server/Adapters/MonetizationAdapter.luau` (handled in `TASK-236`)
- `src/StarterPlayer/StarterPlayerScripts/Client/*` (handled in `TASK-236`)
- `ServerStorage/Prefabs/*`, `default.project.json`, `PlayerStore.luau`, `DataConfig.luau`

## 3. Specification & Data Contracts

### 3.1 Content Tables (`ConstDataSheet.xlsx`, `SoundDataSheet.xlsx`, `WildHunter.csv`)
1. **`ConstDataSheet.xlsx`** — append rows:
   - `BossReviveCooldownSec = 10` (`number`)
   - `BossFreeReviveMaxCount = 2` (`number`)
   - `BossReviveInvulnSec = 3` (`number`)
   - `BossReviveDecisionTimeoutSec = 30` (`number`)
   - `BossTimeLimitSec = 180` (`number`)
   - `BossTimeWarnThresholdSec = 10` (`number`)
2. **`SoundDataSheet.xlsx`** — append rows (next free IDs `51`, `52`, reusing verified Roblox audio IDs from existing cues):
   - `51, BossTimerWarn, Combat, Global2D, rbxassetid://9119144736, 0.85, 1.25, 1.30, 0, 0.20, 1, 88, 0, 0, 0, 0.08, 0.8, 1, "보스전 제한시간 10초 이하 경고음"`
   - `52, PlayerRevive, System, Global2D, rbxassetid://9125641003, 0.88, 1.05, 1.12, 0, 0.15, 2, 75, 0, 0, 0, 0.1, 1.8, 1, "보스전 던전내 부활 효과음"`
3. **`WildHunter.csv`** — add EN (`Source`) + KO (`ko`) keys:
   - `Boss.Revive.HudCount` (`Revives: {remaining}/{max}` / `부활: {remaining}/{max}`)
   - `Boss.Revive.HudUnlimited` (`Revives: ∞` / `부활: ∞`)
   - `Boss.Revive.ModalTitle` (`YOU WERE DEFEATED` / `전투 불능`)
   - `Boss.Revive.InDungeonBtn` (`Revive in Dungeon` / `던전내 부활`)
   - `Boss.Revive.InDungeonCooldown` (`Revive in Dungeon ({sec}s)` / `던전내 부활 ({sec}초)`)
   - `Boss.Revive.OutsideBtn` (`Revive Outside` / `던전밖 부활`)
   - `Boss.Revive.MonthlyUpsellBtn` (`Monthly Boost — Unlimited Revives ({price} R$)` / `월정액 — 무한 부활 ({price} R$)`)
   - `Boss.Revive.NoRevivesLeft` (`No free revives left` / `무료 부활을 모두 사용했습니다`)
   - `Boss.Revive.AutoOutsideNotice` (`Auto outside revive in {sec}s` / `{sec}초 후 자동으로 던전 밖으로 이동합니다`)
   - `Boss.Timer.Label` (`Time Left` / `남은 시간`)
   - `Boss.Timer.ExpiredBanner` (`TIME UP! Boss has reset.` / `시간 초과! 보스가 초기화되었습니다.`)

### 3.2 Pure Module: `src/ReplicatedStorage/Shared/Rules/BossReviveRules.luau`
100% pure Luau (`--!strict`, zero Roblox globals; sibling dual-import pattern if needed).

```luau
export type ReviveConfig = {
	cooldownSec: number,           -- default 10
	freeMaxCount: number,          -- default 2
	invulnSec: number,             -- default 3
	decisionTimeoutSec: number,    -- default 30
	timeLimitSec: number,          -- default 180
	timeWarnThresholdSec: number,  -- default 10
}

export type DownedPlayerState = {
	downedAt: number,
	reviveReadyAt: number,
	autoOutsideAt: number,
}

export type ReviveEligibility = {
	canReviveInDungeon: boolean,
	reason: "Ready" | "Cooldown" | "NoRevivesLeft" | "NotDowned",
	cooldownRemainingSec: number,
	autoOutsideRemainingSec: number,
	usedCount: number,
	remainingFreeCount: number,
	isUnlimited: boolean,
}
```
Required pure helpers:
- `normalizeConfig(raw: any?): ReviveConfig` — sanitizes NaN/inf/negative values to defaults (`10 / 2 / 3 / 30 / 180 / 10`).
- `createDownedState(now: number, cfg: ReviveConfig): DownedPlayerState` — `reviveReadyAt = now + cfg.cooldownSec`, `autoOutsideAt = reviveReadyAt + cfg.decisionTimeoutSec`.
- `evaluateRevive(downed: DownedPlayerState?, usedCount: number, hasMonthlyBoost: boolean, now: number, cfg: ReviveConfig): ReviveEligibility`:
  - `hasMonthlyBoost == true`: `isUnlimited = true`, ignores `usedCount >= freeMaxCount` (allows immediate revive once `now >= reviveReadyAt`).
  - `hasMonthlyBoost == false`: requires `usedCount < freeMaxCount` AND `now >= reviveReadyAt`.
- `isAutoOutsideExpired(downed: DownedPlayerState, now: number): boolean` — `now >= downed.autoOutsideAt`.
- `computeSafeRevivePosition(bossPos: { x: number, z: number }, arenaCenter: { x: number, z: number }, arenaRadius: number, entrancePos: { x: number, z: number }): { x: number, z: number }`:
  - Computes a point inside the boss arena on the **opposite side of the boss** (`arenaRadius * 0.72` clamped inside `arenaRadius - 6` studs from `arenaCenter`). If boss is nearly on `arenaCenter`, falls back toward `entrancePos` direction (clamped inside arena).
- `computeTimerRemaining(expiresAt: number?, now: number): (number, boolean, boolean)` — returns `(remainingSec, isWarning, isExpired)` where `isWarning = remainingSec > 0 and remainingSec <= warnThresholdSec` (or `<= 10`) and `isExpired = remainingSec <= 0`.

### 3.3 Domain Integration: `DungeonRuntimeDomain.luau`
Extend `FloorRuntimeState` immutably (never mutate input tables):
- `downedPlayers: { [number]: BossReviveRules.DownedPlayerState }`
- `revivesUsedByUserId: { [number]: number }`
- `bossTimerStartedAt: number?`
- `bossTimerExpiresAt: number?`
- Extend `FloorStepEvent.kind` union with:
  - `"BossTimerStarted"`
  - `"BossTimerExpired"` (carries `ejectedUserIds: { number }?` — all players who were in `bossZonePlayers`, alive or downed, so Adapter moves them to `BossEntrance`)
  - `"PlayerAutoRevivedOutside"` (carries `targetUserId: number`)

Required domain functions & rules:
1. **`markPlayerDownedInBoss(world, data, userId, now): (boolean, DungeonWorldState | string)`**:
   - Reject if not in dungeon, `runtime.isTutorial == true`, `runtime.bossCleared == true`, not in `bossZonePlayers`, or already downed.
   - Records `downedPlayers[userId] = BossReviveRules.createDownedState(now, cfg)`.
   - Removes `userId` from boss aggro (`removeAggroUser`) so boss stops targeting them, **WITHOUT** removing them from `bossZonePlayers` or `encounterParticipants` (preserving boss HP scaling and preventing premature reset).
2. **`revivePlayerInDungeon(world, data, userId, hasMonthlyBoost, now): (boolean, DungeonWorldState | string)`**:
   - Validates `BossReviveRules.evaluateRevive(...)`.
   - If `canReviveInDungeon` is false, returns `false, eligibility.reason`.
   - Clears `downedPlayers[userId]`, increments `revivesUsedByUserId[userId] = used + 1`, and returns updated world.
3. **`revivePlayerOutside(world, data, userId, now): (boolean, DungeonWorldState | string)`**:
   - Allowed **immediately** while downed (even during the 10s cooldown).
   - Clears `downedPlayers[userId]` and invokes the same boss-zone removal & empty-zone boss reset logic as `DungeonSessionRules.onPlayerDeath` (so when the last participant exits via `revivePlayerOutside`, `resetEncounterBoss` fires cleanly and clears `downedPlayers`, `revivesUsedByUserId`, `bossTimerStartedAt`, `bossTimerExpiresAt`).
4. **3-Minute Encounter Timer in `stepFloor` (and `applyBossHit` first aggro)**:
   - Ignored when `runtime.isTutorial == true` or `runtime.bossCleared == true`.
   - Starts (`bossTimerStartedAt = now`, `bossTimerExpiresAt = now + cfg.timeLimitSec`) on the **first step where `session.bossEncounterActive == true` and `not introFrozen` and `mainTargetId ~= nil`** (and `bossTimerExpiresAt == nil`), emitting `"BossTimerStarted"`.
   - On `stepFloor`:
     - Auto-expires any `downedPlayers` with `isAutoOutsideExpired(downed, now)`: removes them via outside-revive semantics and emits `"PlayerAutoRevivedOutside"`. If that empties `bossZonePlayers`, triggers `resetEncounterBoss` + `"BossReset"`.
     - Filters `downedPlayers` out of `aggroCandidates` so boss never targets downed players. If all `bossZonePlayers` are downed (zero alive candidates), boss cancels pre-lock Telegraph / exits Approach and stays idle without resetting.
     - If `bossTimerExpiresAt ~= nil and now >= bossTimerExpiresAt` and `not nextFloor.bossCleared`: captures all `bossZonePlayers` into `ejectedUserIds`, clears `bossZonePlayers` / `encounterParticipants` / `barrierActive` / `bossEncounterActive` / `downedPlayers` / `revivesUsedByUserId` / timer fields, calls `resetEncounterBoss`, and emits `"BossTimerExpired"` (plus `"BossReset"`).
5. **Boss Clear (`applyBossHit` kill path)**:
   - Clears `downedPlayers`, `bossTimerStartedAt`, `bossTimerExpiresAt` while keeping downed participants in `participantUserIds` so they receive full Boss Clear rewards.
6. **Reset (`resetEncounterBoss`) & Leave (`leaveFloor`)**:
   - `resetEncounterBoss` resets `downedPlayers = {}`, `revivesUsedByUserId = {}`, `bossTimerStartedAt = nil`, `bossTimerExpiresAt = nil`.
   - `leaveFloor` clears `downedPlayers[userId]` and `revivesUsedByUserId[userId]`.

## 4. Acceptance Criteria (Automated Tests Only)
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1` succeeds and updates `.txt`, `WildHunter.rojo.csv`, and `LocalizationKeys.luau`.
- [ ] `tests/unit/BossReviveRules.spec.luau` covers: 10s cooldown gating, 2 free revive limit, Monthly Boost unlimited override (including mid-down upgrade), 30s AFK auto-timeout, opposite-side safe position math (including boss-at-center fallback), timer remaining/warning (`<= 10s`)/expired edge cases, and NaN/inf/negative sanitization.
- [ ] `tests/unit/DungeonRuntimeDomain.spec.luau` covers:
  1. Solo player downed -> boss does NOT reset during 10s cooldown; boss ignores downed target; player revives in dungeon twice; 3rd death blocks in-dungeon revive without Monthly Boost, succeeds with Monthly Boost.
  2. Immediate `revivePlayerOutside` works before 10s cooldown; when last participant revives outside, boss resets and revive counts reset to `0`.
  3. AFK downed player auto-exits outside at `now >= downedAt + 10 + 30` and resets boss if empty.
  4. Boss encounter 3-minute timer starts on first aggro target (after intro freeze, never in Tutorial), expires at `+180s`, emits `BossTimerExpired` with `ejectedUserIds`, unlocks barrier, and resets boss.
  5. Downed participant still appears in `participantUserIds` on Boss kill and `downedPlayers` clears.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + content checks + all `lune` tests).
- [ ] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.

## 5. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-235.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope. Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1` after updating ConstDataSheet.xlsx, SoundDataSheet.xlsx, and WildHunter.csv.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Revive -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-235.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
