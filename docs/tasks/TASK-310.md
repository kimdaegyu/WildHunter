# TASK-310: Unified Gym-Comedy Intro Flow (Prop Spawn -> 1s Boss Emote -> Move -> Pattern) & 150% Scale Rule SSOT

- **Owner**: Antigravity (`Gemini Neon`)
- **Recommended Model**: Antigravity `Gemini Neon` *(cross-system state machine timing refactor across all 8 G01–G08 gym-comedy patterns in `BossGymComedyRules.luau`, server Spawn packet contract enrichment in `DungeonRuntimeAdapter.luau`, and deterministic unit/sim test alignment)*
- **Fallback Escalation**: N/A (executed directly by Antigravity `Gemini Neon`).
- **Status**: DONE (PASS 1445/1445 tests across 131 files, exit 0)
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Standardize all 8 boss gym-comedy patterns (G01–G08) onto one consistent dramatic intro flow — **Prop Spawn -> Boss turns to notice (`0.20s`) + Boss overhead Emote (`1.00s`) -> Boss runs to prop -> Pattern executes** (`1.20s` total intro wait) — fixing G03 Barbell's rushed movement, exposing pure emote-profile and `150%` presentation-scale helpers in `BossGymComedyRules.luau`, and enriching all 8 server `*Spawn` packets in `DungeonRuntimeAdapter.luau`.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/BossGymComedyRules.luau` *(unify all 8 `DEFAULT_CONFIG` intro durations `g01SpottedSec`, `g02SpottedSec`, `g03DropSec`, `g04DropSec`, `g05DropSec`, `g06DropSec`, `g07DropSec`, `g08DropSec` to `1.20`; export `EMOTE_NOTICE_DELAY_SEC = 0.20`, `EMOTE_DURATION_SEC = 1.00`, `EMOTE_TOTAL_INTRO_SEC = 1.20`, `PRESENTATION_SCALE_MULT = 1.5`, `BossEmoteKind`, `BossEmoteProfile`, `getPatternEmoteProfile(patternId)`, and `scalePresentationSize(baseW, baseH)`)*
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau` *(add `patternId`, `emoteNoticeDelaySec`, `emoteDurationSec`, `bossX`, `bossZ` to all 8 `*Spawn` packets: `G01ProteinSpawn`, `G02MirrorSpawn`, `G03SquatSpawn`, `G04KettlebellSpawn`, `G05PushUpSpawn`, `G06TreadmillSpawn`, `G07CheatDaySpawn`, `G08FlexBattleSpawn`)*
- `tests/unit/BossGymComedyRules.spec.luau` *(update intro timing expectations where needed and add unit tests for unified `1.20s` intro flow across all 8 patterns, `getPatternEmoteProfile("G01".."G08")`, `PRESENTATION_SCALE_MULT = 1.5`, and `scalePresentationSize`)*
- `tests/unit/BossGymComedyDomain.spec.luau` & `tests/sim/BossGymComedy.spec.luau` *(adjust any hardcoded pre-1.20s intro step deltas if affected)*

### Out of Scope (Do NOT touch)
- `BossGymComedyVfx.luau`, `SoundDataSheet.xlsx`, `WildHunter.csv` (`TASK-311`)
- `assets/atlases/BossEmotes/`, `atlas-config.json`, `BossEmoteUtil.luau` (`TASK-309`)
- Any Roblox Studio prefabs or `default.project.json`

## 3. Specification & Data Contracts

### A. Unified Intro Flow & Constants (`BossGymComedyRules.luau`)
```luau
export type BossEmoteKind = "Surprised" | "Joy" | "Love" | "FiredUp" | "Drool" | "Smug"

export type BossEmoteProfile = {
	patternId: ComedyPatternId,
	initialEmote: BossEmoteKind,
	followUpEmote: BossEmoteKind,
	noticeDelaySec: number,
	flipAtSec: number,
	durationSec: number,
	sfxCue: string,
	accentR: number,
	accentG: number,
	accentB: number,
}

BossGymComedyRules.EMOTE_NOTICE_DELAY_SEC = 0.20
BossGymComedyRules.EMOTE_DURATION_SEC = 1.00
BossGymComedyRules.EMOTE_TOTAL_INTRO_SEC = 1.20
BossGymComedyRules.PRESENTATION_SCALE_MULT = 1.50

function BossGymComedyRules.getPatternEmoteProfile(patternId: ComedyPatternId): BossEmoteProfile
function BossGymComedyRules.scalePresentationSize(baseW: number, baseH: number): (number, number)
```

- **Unified Intro Timing (`DEFAULT_CONFIG`)**:
  - `g01SpottedSec = 1.20`
  - `g02SpottedSec = 1.20`
  - `g03DropSec = 1.20`
  - `g04DropSec = 1.20`
  - `g05DropSec = 1.20`
  - `g06DropSec = 1.20`
  - `g07DropSec = 1.20`
  - `g08DropSec = 1.20`
- **Pattern Emote Profiles (`noticeDelaySec = 0.20`, `flipAtSec = 0.35`, `durationSec = 1.00`)**:
  - `G01`: `Surprised` -> `Love`, `sfxCue = "BossEmoteHappy"`, accent `(244, 114, 182)`
  - `G02`: `Surprised` -> `Love`, `sfxCue = "BossEmoteHappy"`, accent `(251, 113, 133)`
  - `G03`: `Surprised` -> `Joy`, `sfxCue = "BossEmoteExcited"`, accent `(251, 146, 60)`
  - `G04`: `Surprised` -> `Joy`, `sfxCue = "BossEmoteExcited"`, accent `(250, 204, 21)`
  - `G05`: `Surprised` -> `FiredUp`, `sfxCue = "BossEmoteFiredUp"`, accent `(239, 68, 68)`
  - `G06`: `Surprised` -> `Joy`, `sfxCue = "BossEmoteExcited"`, accent `(56, 189, 248)`
  - `G07`: `Surprised` -> `Drool`, `sfxCue = "BossEmoteSmug"`, accent `(251, 191, 36)`
  - `G08`: `Surprised` -> `Smug`, `sfxCue = "BossEmoteSmug"`, accent `(245, 185, 66)`
- **`scalePresentationSize(baseW, baseH)`**:
  - Returns `(math.max(0, baseW) * 1.5, math.max(0, baseH) * 1.5)`; guards non-finite inputs safely to `0`.

### B. Server `*Spawn` Packet Contract (`DungeonRuntimeAdapter.luau`)
Every one of the 8 `*Spawn` packets (`G01ProteinSpawn`, `G02MirrorSpawn`, `G03SquatSpawn`, `G04KettlebellSpawn`, `G05PushUpSpawn`, `G06TreadmillSpawn`, `G07CheatDaySpawn`, `G08FlexBattleSpawn`) includes:
- `patternId = "G01" | ... | "G08"`
- `emoteNoticeDelaySec = Present.comedyRules.EMOTE_NOTICE_DELAY_SEC` (`0.20`)
- `emoteDurationSec = Present.comedyRules.EMOTE_DURATION_SEC` (`1.00`)
- `bossX = visual.bossX`
- `bossZ = visual.bossZ`

## 4. Acceptance Criteria (Automated Tests Only)
- [x] All 8 patterns in `BossGymComedyRules` stay in their initial spotted/drop phase for `1.20s` (no premature run transition at `0.85s` or `1.00s`) and transition to running at `1.20s`.
- [x] `getPatternEmoteProfile` returns valid profiles for all 8 patterns (`G01`..`G08`) with `noticeDelaySec == 0.20`, `durationSec == 1.00`.
- [x] `scalePresentationSize` scales by `1.5` and safely handles `0`/negative/`NaN`/`Inf`.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + content check + all `lune` tests).
- [x] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.
