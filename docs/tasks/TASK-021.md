# TASK-021: M5-F4a AudioZoneRules (BGM Routing & Boss/Idle Transition Cues) & Full Client Sound Wiring

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Status**: DONE
- **Pillar**: Infra / Idle / HackAndSlash / BossAction (Milestone M5-F4a — Connecting All Remaining `SoundDataSheet.xlsx` BGM, Boss, Idle, Loot & UI Cues)

## 1. Goal (1-2 sentences)
Introduce a 100% pure Luau `AudioZoneRules` module that deterministically resolves zone BGM tracks (`BgmLobby` / `BgmDungeon` / `BgmBoss`) and detects Boss & Idle progression audio cues from state transitions, then wire all remaining `SoundDataSheet.xlsx` cues (`BgmLobby`, `BgmDungeon`, `BgmBoss`, `BossTelegraph`, `BossPartBreak`, `BossStun`, `BossKnockdown`, `CageOpen`, `Upgrade`, `Reward`, `UiOpen`, `UiClose`, `UiClick`, `UiError`) across WildHunter's client HUD controllers so every single row in `SoundDataSheet.xlsx` is live in-game.

## 2. Scope & Files
### Create
- `src/ReplicatedStorage/Shared/Rules/AudioZoneRules.luau`
  - 100% pure Luau `--!strict` module for BGM track selection (`resolveBgmKey`) and state-delta cue detection (`detectBossTransitionCues`, `detectIdleTransitionCues`).
- `tests/unit/AudioZoneRules.spec.luau`
  - Lune unit tests covering all BGM zone states, boss phase/part-break transitions (including first-snapshot suppression, boss-ID/floor changes, and multi-part breaks), and idle progression transitions (Pen/Dummy upgrades, Capture Cage taming via HUD or 3D prompt, offline reward).

### Modify
- `src/StarterPlayer/StarterPlayerScripts/Client/DungeonHudController.client.luau`
  - Start with `SoundManager.playBgm("BgmLobby")` on init; on every `DungeonStateSync`, update BGM via `AudioZoneRules.resolveBgmKey(...)` -> `SoundManager.playBgm(bgmKey)` (only when the resolved key changes or on first sync) and trigger Boss cues (`BossTelegraph`, `BossPartBreak`, `BossStun`, `BossKnockdown`) via `AudioZoneRules.detectBossTransitionCues(prevBoss, nextBoss)`.
  - Wire modal `UiOpen` / `UiClose` and button `UiClick`.
- `src/StarterPlayer/StarterPlayerScripts/Client/IdleHudController.client.luau`
  - Use `AudioZoneRules.detectIdleTransitionCues(prevSummary, nextSummary)` inside `acceptSnapshot` to trigger `"CageOpen"`, `"Upgrade"`, and `"Reward"` (so opening a Capture Cage via either the HUD button OR the 3D Pen `ProximityPrompt` plays `"CageOpen"` cleanly).
  - Play `"UiClick"` on Idle action buttons (`PlaceEgg`, `HatchEgg`, `UpgradePen`, `UpgradeDummy`, `HitDummy`, `TogglePvp`).
- `src/StarterPlayer/StarterPlayerScripts/Client/EquipmentHudController.client.luau`
  - Play `"UiOpen"` / `"UiClose"` when opening/closing the Equipment modal, `"UiClick"` on tab switches / equip actions, `"Upgrade"` when `CraftWeapon` / `CraftArmor` / `UpgradeSkillNode` succeeds, and `"UiError"` when `not view.ok`.
- `src/StarterPlayer/StarterPlayerScripts/Client/PenRosterController.client.luau`
  - Play `"UiOpen"` / `"UiClose"` when opening/closing the Pen Beast Roster modal, `"UiClick"` on roster actions (`Deploy`, `Recall`, `Swap`, `AutoBest`, `Release`), and `"UiError"` on failed actions (`not ok` / `PenFull`).
- `src/StarterPlayer/StarterPlayerScripts/Client/FieldMobController.client.luau`
  - Play `SoundManager.playCue("Reward")` when a valid `FieldLootNotify` drop event arrives (note: `SoundDataSheet`'s `Cooldown = 0.25` and `MaxConcurrent = 2` naturally prevent audio spam during multi-kill AoE cleaves).

### Out of Scope (Do NOT touch)
- `SoundDataSheet.xlsx`, `SoundDataSheet.txt`, `SoundTableLoader.luau`, `SoundManager.luau`, `CombatFeelRules.luau`, `SoundVoiceBudget.luau`, `SettingsRules.luau`.
- Server adapters (`IdleLoopAdapter`, `DungeonRuntimeAdapter`, `EquipmentRuntimeAdapter`, `CombatRuntimeAdapter`), `DataConfig.luau`, `RemoteNames.luau`, `WildHunter.csv`.
- `CombatController.client.luau` and `SettingsController.client.luau` (already wired in `TASK-019` / `TASK-020`).

## 3. Architecture & Safety Constraints
- **Pure Logic Boundary**: `AudioZoneRules.luau` MUST be 100% pure Luau with `--!strict` (ZERO `game`, `workspace`, `SoundService`, `Instance`, `os.clock`, or `typeof`).
- **No Spurious Join/Reconnect Audio**: When `prev == nil` (initial snapshot on player join), `detectBossTransitionCues` and `detectIdleTransitionCues` MUST NOT emit `BossPartBreak`, `BossStun`, `BossKnockdown`, `CageOpen`, or `Upgrade` (only `offlineEarned > 0` may emit `"Reward"` on the first idle snapshot if `offlineAlreadyLatched ~= true`).
- **Exact `BossCombatFSM.BossPhase` Literals**: Match `src/ReplicatedStorage/Shared/Rules/BossCombatFSM.luau` line 12 verbatim: `"Idle" | "Telegraph" | "Active" | "Recovery" | "Stunned" | "KnockedDown" | "Dead"` (note `"KnockedDown"`, NOT `"Knockdown"`!).
- **No Double `UiClose` or `SoundManager.cleanup()` Interference**: Hook `UiClose` once per close (e.g., inside `ModalShell`'s `onClose` callback or a single close path — never fire twice when clicking `X` vs toggle button). Do NOT call `SoundManager.cleanup()` from newly wired HUD controllers (lifecycle cleanup already lives in `CombatController` / `SettingsController`).

## 4. Specification & Data Contracts

### 4.1 `src/ReplicatedStorage/Shared/Rules/AudioZoneRules.luau`
```luau
export type BgmKey = "BgmLobby" | "BgmDungeon" | "BgmBoss"

export type BossPartSnapshot = {
	partId: string,
	broken: boolean,
}

export type BossAudioSnapshot = {
	monsterId: number,
	phase: string,
	parts: { BossPartSnapshot },
}

export type BossTransitionResult = {
	sfxCues: { string },
	feedbackEvents: { string }, -- subset of CombatFeelRules.FeedbackEvent ("BossPartBreak" | "BossStun" | "BossKnockdown")
}

export type IdleAudioSnapshot = {
	penLevel: number,
	dummyLevel: number,
	eggCount: number,
	totalMonsterCount: number, -- #deployedMonsters + #inventoryMonsters
	offlineEarned: number?,
}

local AudioZoneRules = {}

function AudioZoneRules.resolveBgmKey(
	activeFloor: number?,
	inBossZone: boolean?,
	bossPhase: string?
): BgmKey

function AudioZoneRules.detectBossTransitionCues(
	prev: BossAudioSnapshot?,
	next: BossAudioSnapshot?
): BossTransitionResult

function AudioZoneRules.detectIdleTransitionCues(
	prev: IdleAudioSnapshot?,
	next: IdleAudioSnapshot?,
	offlineAlreadyLatched: boolean?
): { string }
```

#### Deterministic Rules
1. **`resolveBgmKey(activeFloor, inBossZone, bossPhase)`**:
   - If `activeFloor == nil` or non-finite or `activeFloor < 1` -> `"BgmLobby"`.
   - If `inBossZone == true` and `bossPhase ~= nil` and `bossPhase ~= ""` and `bossPhase ~= "Dead"` -> `"BgmBoss"`.
   - Otherwise -> `"BgmDungeon"`.
2. **`detectBossTransitionCues(prev, next)`**:
   - Returns `{ sfxCues = {}, feedbackEvents = {} }` if `prev == nil` or `next == nil` or `prev.monsterId ~= next.monsterId`.
   - Check newly broken parts: build a lookup of `prev.parts` where `broken == true`; if ANY part in `next.parts` has `broken == true` and was NOT broken in `prev.parts` -> append `"BossPartBreak"` to `sfxCues` AND `"BossPartBreak"` to `feedbackEvents` (at most once per call even if 2 parts break in the same tick).
   - Check phase transitions (only when `next.phase ~= prev.phase`):
     - `next.phase == "Telegraph"` -> append `"BossTelegraph"` to `sfxCues`.
     - `next.phase == "Stunned"` -> append `"BossStun"` to `sfxCues` AND `"BossStun"` to `feedbackEvents`.
     - `next.phase == "KnockedDown"` -> append `"BossKnockdown"` to `sfxCues` AND `"BossKnockdown"` to `feedbackEvents`.
   - Deterministic order in returned arrays: `BossPartBreak` -> `BossTelegraph` -> `BossStun` -> `BossKnockdown`.
   - Never mutate `prev` or `next`.
3. **`detectIdleTransitionCues(prev, next, offlineAlreadyLatched)`**:
   - Returns `{}` if `next == nil`.
   - `cues: { string } = {}`
   - If `prev ~= nil`:
     - If `next.penLevel > prev.penLevel` or `next.dummyLevel > prev.dummyLevel` -> append `"Upgrade"`.
     - If `next.totalMonsterCount > prev.totalMonsterCount` and `next.eggCount < prev.eggCount` -> append `"CageOpen"`.
   - If `offlineAlreadyLatched ~= true` and `type(next.offlineEarned) == "number"` and `next.offlineEarned == next.offlineEarned` and `next.offlineEarned > 0` and `next.offlineEarned < math.huge` -> append `"Reward"`.
   - Deterministic order: `"Upgrade"` -> `"CageOpen"` -> `"Reward"`.
   - Never mutate `prev` or `next`.

### 4.2 Client Controller Wiring Summary
1. **`DungeonHudController.client.luau`**:
   - Track `local lastBgmKey: AudioZoneRules.BgmKey? = nil` and `local prevBossSnapshot: AudioZoneRules.BossAudioSnapshot? = nil`.
   - Helper `syncBgm(activeFloor, inBossZone, bossPhase)`: resolves `key = AudioZoneRules.resolveBgmKey(...)`; if `key ~= lastBgmKey`, sets `lastBgmKey = key` and calls `SoundManager.playBgm(key)`.
   - On startup (after UI setup), call `syncBgm(nil, false, nil)` so `"BgmLobby"` begins cleanly on join.
   - Inside `syncRemote.OnClientEvent`:
     - Call `syncBgm(parsed.activeFloor, parsed.inBossZone, if parsed.boss ~= nil then parsed.boss.phase else nil)`.
     - Build `nextBossSnapshot` (if `parsed.inBossZone` and `parsed.boss ~= nil`), run `local delta = AudioZoneRules.detectBossTransitionCues(prevBossSnapshot, nextBossSnapshot)`, play each cue in `delta.sfxCues` via `SoundManager.playCue(cue)`, and update `prevBossSnapshot = nextBossSnapshot`. (When outside boss zone or `parsed.boss == nil`, reset `prevBossSnapshot = nil`.)
   - Play `"UiOpen"` when opening the floor selector modal, `"UiClose"` in `ModalShell` `onClose`, and `"UiClick"` on floor enter / leave floor buttons.
2. **`IdleHudController.client.luau`**:
   - Track `local prevIdleAudio: AudioZoneRules.IdleAudioSnapshot? = nil`.
   - Inside `acceptSnapshot`, build `nextIdleAudio` from `penLevel`, `dummyLevel`, `#eggs`, `#deployedMonsters + #inventoryMonsters`, and `offlineEarned`.
   - Call `AudioZoneRules.detectIdleTransitionCues(prevIdleAudio, nextIdleAudio, toastLatched)` BEFORE `showOffline(earned)` flips `toastLatched = true`, play each returned cue via `SoundManager.playCue(cue)`, and update `prevIdleAudio = nextIdleAudio`.
   - Inside `makeAction`'s `onActivated`, call `SoundManager.playCue("UiClick")`.
3. **`EquipmentHudController.client.luau`**:
   - Play `"UiOpen"` when opening modal (`not modal:isOpen()` -> `modal:open()`), `"UiClose"` via `ModalShell` `onClose`, and `"UiClick"` on tab selection & equip/unequip buttons.
   - Inside `presentToast(view)`:
     - When `not view.ok`: call `SoundManager.playCue("UiError")`.
     - When `view.ok` and (`view.lastAction == "CraftWeapon"` or `view.lastAction == "CraftArmor"` or `view.lastAction == "UpgradeSkillNode"`): call `SoundManager.playCue("Upgrade")`.
4. **`PenRosterController.client.luau`**:
   - Play `"UiOpen"` when opening modal, `"UiClose"` via `ModalShell` `onClose`, and `"UiClick"` on roster buttons (`AutoBest`, `Deploy`, `Recall`, `Swap`, `CancelSwap`, `Release`).
   - Inside `presentToast(snapshot)`: when `type(snapshot.lastAction) == "string"` and `snapshot.actionOk ~= true`, call `SoundManager.playCue("UiError")`.
5. **`FieldMobController.client.luau`**:
   - Inside `onLoot(payload)` (after validating the payload is a valid loot notification table), call `SoundManager.playCue("Reward")`.

## 5. Edge Cases to Verify (`tests/unit/AudioZoneRules.spec.luau`)
- `resolveBgmKey`:
  - `nil`, `0`, `-1`, `0/0` (`NaN`), `math.huge` -> `"BgmLobby"`.
  - `floor = 1, inBossZone = false` -> `"BgmDungeon"`.
  - `floor = 1, inBossZone = true, bossPhase = "Idle" | "Telegraph" | "Active" | "Stunned" | "KnockedDown"` -> `"BgmBoss"`.
  - `floor = 1, inBossZone = true, bossPhase = "Dead" | nil | ""` -> `"BgmDungeon"` (after boss dies, music relaxes back to dungeon track).
- `detectBossTransitionCues`:
  - `prev = nil` with `phase = "Stunned"` and `broken = true` -> empty cues & empty feedback events (no spurious join spam).
  - `prev.monsterId ~= next.monsterId` -> empty cues & empty feedback events.
  - Same phase repeated (`Telegraph -> Telegraph`, `Stunned -> Stunned`, `KnockedDown -> KnockedDown`) -> empty cues.
  - Already-broken part staying broken (`true -> true`) -> no repeat `BossPartBreak`.
  - Simultaneous 2-part break + `"KnockedDown"` in a single tick -> single `"BossPartBreak"` + `"BossKnockdown"` in deterministic order.
- `detectIdleTransitionCues`:
  - `prev = nil` with `penLevel = 5, offlineEarned = 0` -> `{}`.
  - `prev = nil` with `offlineEarned = 1200, offlineAlreadyLatched = false` -> `{"Reward"}`; with `offlineAlreadyLatched = true` -> `{}`.
  - `penLevel: 1 -> 2` -> `{"Upgrade"}`; `dummyLevel: 1 -> 2` -> `{"Upgrade"}`; both at once -> single `"Upgrade"`.
  - `eggCount: 2 -> 1` and `totalMonsterCount: 1 -> 2` -> `{"CageOpen"}`.
  - `eggCount: 1 -> 2` (placing a cage) or `totalMonsterCount: 2 -> 1` (releasing a beast) -> `{}`.
  - Non-finite `offlineEarned` (`NaN`, `math.huge`, `-5`) -> `{}`.

## 6. Acceptance Criteria (Automated Tests Only)
- [x] `src/ReplicatedStorage/Shared/Rules/AudioZoneRules.luau` is 100% pure Luau with `--!strict` (zero Roblox globals).
- [x] `tests/unit/AudioZoneRules.spec.luau` covers all `resolveBgmKey`, `detectBossTransitionCues`, and `detectIdleTransitionCues` paths & edge cases.
- [x] `DungeonHudController`, `IdleHudController`, `EquipmentHudController`, `PenRosterController`, and `FieldMobController` wire all remaining `SoundDataSheet` cues cleanly with `--!strict`, zero `selene`/`stylua` issues, and no duplicate close sounds or spurious join sounds.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + `content-check` + `lune`).
