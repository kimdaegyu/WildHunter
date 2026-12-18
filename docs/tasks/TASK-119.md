# TASK-119: Gymnimals Boss Pre-Combat Workout Idle & Intro/Defeat Cutscenes (2s Close-Up + KO Fall-Back)

- **Owner**: Cursor (Solo — Antigravity Review Pending)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Bring the **Gymnimals** worldview to life in Dungeon Boss Arenas per `docs/BOSS_CUTSCENE_CONTI.md`: bosses perform looped gym-workout Idles (dumbbell curls / bench press with gym props) until combat begins, trigger a ~2.0s dynamic close-up Intro Cutscene on first encounter (with AI freeze protection), and play a ~2.2s comedic KO Defeat Cutscene (backward starfish fall-back + spinning overhead dizzy stars VFX + crash/dizzy SFX + camera sweep) on kill.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/BossCutsceneRules.luau` *(NEW — pure Luau timeline math for Gym Workout routine selection, Intro `2.0s` shot evaluation, Defeat `2.2s` fall-back/bounce/camera shot evaluation, dizzy star 3D orbit math, and trigger predicates)*
- `src/ReplicatedStorage/Shared/Rules/AnimationContractRules.luau` *(add helper constants/resolvers for `Boss_Gym_Idle_DumbbellCurl`, `Boss_Gym_Idle_BenchPress`, `Boss_Gym_Intro_Flex`, `Boss_Gym_Defeat_FallBack` and recognize `_DumbbellCurl`/`_BenchPress` as looped clips)*
- `src/ServerScriptService/Server/Domain/DungeonRuntimeDomain.luau` *(add `bossIntroFreezeUntil: number?` on `FloorRuntimeState`; set `now + 2.2` when the first player enters an alive idle boss zone so players are never hit during the 2.0s intro cutscene; suppress boss attack selection while `now < bossIntroFreezeUntil`)*
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau` *(play Gym Workout Idle + mount/show `Prop_GymDumbbell` / `Prop_GymBenchPress` with clean whitebox fallback before combat starts; hide gym props on encounter start; play `Boss_Gym_Intro_Flex` during intro freeze and `Boss_Gym_Defeat_FallBack` on death; ensure `CORPSE_TOTAL_SEC >= 3.6`; include `resetSeq = runtime.bossResetSeq` in the `DungeonStateSync.boss` payload)*
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/BossCutsceneDriver.luau` *(NEW — mirrors `CageHatchCutsceneDriver.luau`; drives the `~2.0s` Intro and `~2.2s` Defeat cutscenes with input/movement lock, `FullSafeModalOwner = "Cutscene"` HUD hiding, cinematic letterbox + banners, dynamic camera tracking/FOV/shake, procedural fall-back fallback for whitebox/unauthored clips, persistent overhead spinning `VFX_Boss_DizzyStars` orbit + dust ring, SFX playback, and guaranteed cleanup/restoration)*
- `src/StarterPlayer/StarterPlayerScripts/Client/DungeonHudController.client.luau` *(track `resetSeq` and `wasInBossZone`/`wasBossAlive`, locate the active floor boss model in `Workspace.WildHunterDungeons`, and invoke `BossCutsceneDriver.playIntro` / `BossCutsceneDriver.playDefeat`)*
- `tests/unit/BossCutsceneRules.spec.luau` *(NEW — comprehensive unit tests for pure cutscene math, trigger guards, dizzy star orbits, and edge cases)*
- `tests/unit/DungeonRuntimeDomain.spec.luau` *(add regression test verifying `bossIntroFreezeUntil` suppresses boss attacks for 2.2s upon first boss-zone entry and resumes cleanly afterward)*

### Out of Scope (Do NOT touch)
- `IdleHudController.client.luau`, `DiabloHudBar.luau`, `LobbySignboardController.client.luau` (`TASK-117`).
- `LoadingScreen.client.luau`, `PreloadRules.luau`, `UiAssetPreloader.luau`, `EquipmentHudController.client.luau` (`TASK-118`).
- `CageHatchCutsceneDriver.luau`, `PenModalView.luau`, `SkillTreeView.luau`.
- Excel `.xlsx`/`.txt`, `WildHunter.csv`, `LocalizationKeys.luau` (all 4 localization keys and 3 SFX cues are ALREADY pre-synced by Antigravity!).

## 3. Storyboard Conti & Pre-Synced Assets
- **Authoritative Conti**: Read `docs/BOSS_CUTSCENE_CONTI.md` before coding!
- **Pre-Synced Localization Keys** (`LocalizationKeys.luau`):
  - `LocalizationKeys.Cutscene_Boss_IntroTag` -> `"GYMNIMAL BOSS"` / `"짐니멀 보스"`
  - `LocalizationKeys.Cutscene_Boss_IntroSub` -> `"Flexing on your turf! Knock 'em out to recruit!"` / `"헬스장을 점령했다! 꺾어서 파트너로 영입하자!"`
  - `LocalizationKeys.Cutscene_Boss_DefeatTitle` -> `"KNOCKED OUT!"` / `"완전 KO!"`
  - `LocalizationKeys.Cutscene_Boss_DefeatSub` -> `"Ready to become your Gym Partner!"` / `"이제 내 헬스 파트너가 될 시간!"`
- **Pre-Synced SFX Cues** (`SoundDataSheet.txt`):
  - `"BossIntroWhoosh"` (ID 38), `"BossRoar"` (ID 32, existing), `"BossDefeatCrash"` (ID 39), `"BossDizzySpin"` (ID 40).
- **Prefabs & Common R15 Clips** *(produced in parallel via Roblox Studio MCP; code MUST work seamlessly both when present AND via whitebox/procedural fallback when absent!)*:
  - Prefabs: `ServerStorage/Prefabs/Prop_GymDumbbell`, `ServerStorage/Prefabs/Prop_GymBenchPress`
  - Clips (`ReplicatedStorage/Animations/Boss/`): `Boss_Gym_Idle_DumbbellCurl`, `Boss_Gym_Idle_BenchPress`, `Boss_Gym_Intro_Flex`, `Boss_Gym_Defeat_FallBack`

## 4. Specification & Data Contracts

### 4.1 `BossCutsceneRules.luau` (Pure Luau — Zero Roblox Globals)
```luau
export type BossCutsceneKind = "Intro" | "Defeat"
export type GymWorkoutRoutine = "DumbbellCurl" | "BenchPress"
export type IntroBeat = "PushIn" | "HeroArc" | "Return"
export type DefeatBeat = "CutIn" | "FallBack" | "DizzyCloseUp" | "Return"

export type IntroShotSample = {
	beat: IntroBeat,
	progress: number, -- [0, 1]
	cameraDistance: number, -- studs from boss chest
	cameraHeightOffset: number, -- studs relative to boss chest
	arcAngleDeg: number, -- horizontal sweep angle around boss front
	fov: number,
	returnBlend: number, -- 0 during boss shot, 0..1 blending back to saved camera
	letterboxAlpha: number, -- [0, 1]
	bannerAlpha: number, -- [0, 1]
	shouldTriggerRoar: boolean, -- true once elapsed >= 0.48
	shouldTriggerShake: boolean, -- true once elapsed >= 0.52
	finished: boolean,
}

export type DefeatShotSample = {
	beat: DefeatBeat,
	progress: number, -- [0, 1]
	cameraDistance: number,
	cameraHeightOffset: number,
	orbitAngleDeg: number,
	fov: number,
	returnBlend: number,
	letterboxAlpha: number,
	bannerAlpha: number,
	fallPitchDeg: number, -- 0 upright -> -88 comedic backward flat on back
	bounceOffsetY: number, -- small positive bounce impulse right after 0.85s floor crash
	dizzyActive: boolean, -- true once elapsed >= 0.98
	shouldTriggerCrash: boolean, -- true once elapsed >= 0.85
	shouldTriggerDizzySfx: boolean, -- true once elapsed >= 1.00
	finished: boolean,
}

export type DizzyStarPoint = {
	x: number,
	y: number,
	z: number,
	spinDeg: number,
}
```
- **Constants**:
  - `INTRO_DURATION_SEC = 2.0`
  - `DEFEAT_DURATION_SEC = 2.2`
  - `INTRO_FREEZE_SEC = 2.2`
  - `DIZZY_VFX_LIFETIME_SEC = 3.6`
- **Functions**:
  1. `resolveGymWorkoutRoutine(floorNumber: number): GymWorkoutRoutine`: odd finite positive floors (and invalid/non-positive fallback) -> `"DumbbellCurl"`; even positive floors -> `"BenchPress"`.
  2. `resolveGymWorkoutClipName(routine: GymWorkoutRoutine): string`: `"Boss_Gym_Idle_DumbbellCurl"` or `"Boss_Gym_Idle_BenchPress"`.
  3. `resolveCutsceneClipName(kind: BossCutsceneKind): string`: `"Boss_Gym_Intro_Flex"` or `"Boss_Gym_Defeat_FallBack"`.
  4. `shouldPlayIntroCutscene(wasInBossZone: boolean, isInBossZone: boolean, bossAlive: boolean, seenResetSeq: number?, currentResetSeq: number): boolean`:
     - Returns `true` ONLY when `isInBossZone == true`, `bossAlive == true`, `not wasInBossZone`, and `seenResetSeq ~= currentResetSeq` (finite `currentResetSeq`).
  5. `shouldPlayDefeatCutscene(isInBossZone: boolean, wasBossAlive: boolean, isBossAlive: boolean): boolean`:
     - Returns `true` ONLY when `isInBossZone == true`, `wasBossAlive == true`, and `isBossAlive == false`.
  6. `evaluateIntroShot(elapsedSec: number, durationSec: number?): IntroShotSample`:
     - Default `durationSec = 2.0` (non-finite / `<= 0` falls back to `2.0`; `elapsedSec` clamped `[0, duration]`).
     - `0.00..0.35s` (`PushIn`): `cameraDistance` eases `24 -> 13`, `cameraHeightOffset` `2.0 -> -1.5`, `fov` `70 -> 48`, `arcAngleDeg = -16`, `letterboxAlpha` `0 -> 1`, `bannerAlpha = 0`.
     - `0.35..1.45s` (`HeroArc`): `cameraDistance = 13`, `cameraHeightOffset = -1.5`, `fov = 48`, `arcAngleDeg` eases `-16 -> +16`, `letterboxAlpha = 1`, `bannerAlpha` eases `0 -> 1` over `0.35..0.55s` then stays `1`.
     - `1.45..2.00s` (`Return`): `returnBlend` cubic-out `0 -> 1`, `fov` `48 -> 70`, `letterboxAlpha` `1 -> 0`, `bannerAlpha` `1 -> 0`.
  7. `evaluateDefeatShot(elapsedSec: number, durationSec: number?): DefeatShotSample`:
     - Default `durationSec = 2.2`.
     - `0.00..0.20s` (`CutIn`): `cameraDistance = 15`, `cameraHeightOffset = 1.5`, `orbitAngleDeg = 32`, `fov = 54`, `fallPitchDeg = 0`, `bounceOffsetY = 0`, `letterboxAlpha` `0 -> 1`.
     - `0.20..0.98s` (`FallBack`): `fallPitchDeg` eases-in-quad from `0` to `-88` by `0.85s` (`t = clamp((elapsed - 0.20) / 0.65, 0, 1)` -> `-88 * t * t`); for `0.85..0.98s`, comedic damped bounce `bounceOffsetY = math.sin(((elapsed - 0.85) / 0.13) * math.pi) * 0.9`! Camera tracks slightly higher (`cameraHeightOffset` `1.5 -> 5.0`, `fov` `54 -> 48`, `orbitAngleDeg` `32 -> 18`).
     - `0.98..1.85s` (`DizzyCloseUp`): `fallPitchDeg = -88`, `bounceOffsetY = 0`, `dizzyActive = true`, `cameraDistance` `15 -> 11`, `cameraHeightOffset = 4.6`, `orbitAngleDeg` `18 -> 6`, `fov` `48 -> 44`, `bannerAlpha` eases `0 -> 1` by `1.15s`.
     - `1.85..2.20s` (`Return`): `returnBlend` cubic-out `0 -> 1`, `letterboxAlpha` `1 -> 0`, `bannerAlpha` `1 -> 0`, `dizzyActive = true`, `fallPitchDeg = -88`.
  8. `computeDizzyStarOffset(elapsedSec: number, starIndex: number, totalStars: number, radiusStuds: number?): DizzyStarPoint`:
     - Safe guards for non-finite inputs, `totalStars = math.max(1, math.floor(totalStars))`, `radius = positive(radiusStuds, 2.4)`.
     - Orbit angular speed `240 deg/s` (`math.rad(240)`), evenly spaced around circle: `angle = elapsed * rad(240) + (starIndex - 1) * (2 * pi / totalStars)`.
     - `x = math.cos(angle) * radius`, `z = math.sin(angle) * radius`, `y = math.sin(elapsed * 7 + starIndex * 1.3) * 0.35`, `spinDeg = (elapsed * 360 + starIndex * 72) % 360`.

### 4.2 `AnimationContractRules.luau`
- Append `"_DumbbellCurl"`, `"_BenchPress"` to `LOOP_CLIP_SUFFIXES` (or check in `isLoopedClip`).
- Export `AnimationContractRules.GYM_BOSS_CLIPS = table.freeze({ DumbbellCurl = "Boss_Gym_Idle_DumbbellCurl", BenchPress = "Boss_Gym_Idle_BenchPress", IntroFlex = "Boss_Gym_Intro_Flex", DefeatFallBack = "Boss_Gym_Defeat_FallBack" })`.

### 4.3 Server: Pre-Combat Gym Idle, Gym Props & Intro Freeze (`DungeonRuntimeDomain.luau` + `DungeonRuntimeAdapter.luau`)
1. **`DungeonRuntimeDomain.luau`**:
   - Add `bossIntroFreezeUntil: number?` to `FloorRuntimeState` (initialized `nil`, cleared on `resetEncounterBoss` / boss respawn).
   - In `enterBossZone`: if `not runtime.bossCleared` and `runtime.boss.hp > 0` and `not runtime.session.bossEncounterActive` and `countFlags(runtime.session.bossZonePlayers) == 0` (first player entering the idle boss arena), set `nextFloor.bossIntroFreezeUntil = now + BossCutsceneRules.INTRO_FREEZE_SEC`.
   - In `stepFloor`: while `nextFloor.bossIntroFreezeUntil ~= nil and now < nextFloor.bossIntroFreezeUntil`, skip selecting/starting boss attack patterns (let boss stay in `"Idle"` phase, never damaging players during the 2s intro cutscene!). Clear `bossIntroFreezeUntil = nil` once `now >= bossIntroFreezeUntil`.
2. **`DungeonRuntimeAdapter.luau`**:
   - Ensure `C.CORPSE_TOTAL_SEC = math.max(C.CORPSE_TOTAL_SEC, 3.6)` and add `"_DumbbellCurl"`, `"_BenchPress"` to `C.BOSS_LOOPED_CLIP_SUFFIXES`.
   - **Pre-Combat Gym Workout Idle**:
     - When `runtime.boss.hp > 0` and `runtime.boss.phase == "Idle"` and `not runtime.session.bossEncounterActive`:
       - If `runtime.bossIntroFreezeUntil ~= nil and now < runtime.bossIntroFreezeUntil`:
         - Hide gym props (`setBossGymPropVisible(visual, false)`).
         - Play `BossCutsceneRules.resolveCutsceneClipName("Intro")` (`Boss_Gym_Intro_Flex`, fallback `Boss_AshWyvern_Roar_Enrage` -> `Boss_AshWyvern_Idle`).
       - Else (calm pre-combat gym workout!):
         - Resolve routine `BossCutsceneRules.resolveGymWorkoutRoutine(floorNumber)`.
         - Mount/show the gym prop (`Prop_GymDumbbell` welded to boss `RightHand` / `LeftHand` bone or part via `WeldConstraint`/`RigidConstraint`, or `Prop_GymBenchPress` placed at boss spawn floor; if prefab is not yet in `ServerStorage/Prefabs/`, build a clean lightweight whitebox dumbbell or bench-press Model with `CanCollide = false`, `Massless = true` so it looks unmistakably like gym gear immediately!).
         - Play `BossCutsceneRules.resolveGymWorkoutClipName(routine)` (fallback `Boss_AshWyvern_Idle`).
     - When `runtime.session.bossEncounterActive == true` or `runtime.boss.phase == "Dead"`:
       - Hide/detach gym props (`setBossGymPropVisible(visual, false)`).
     - When `runtime.boss.phase == "Dead"`:
       - Prefer playing `BossCutsceneRules.resolveCutsceneClipName("Defeat")` (`Boss_Gym_Defeat_FallBack`) first inside `playBossClip`, falling back to `pose.animClipName` (`<Boss>_Death` / `Boss_AshWyvern_Death`).
   - Add `resetSeq = runtime.bossResetSeq` inside `bossHudFor(...)` so `DungeonStateSync.boss` carries `resetSeq`.

### 4.4 Client: `BossCutsceneDriver.luau` (NEW) & `DungeonHudController.client.luau`
1. **`BossCutsceneDriver.luau`** (follow `CageHatchCutsceneDriver.luau` safety & lock architecture strictly!):
   - Exported API:
     ```luau
     export type IntroRequest = {
         bossModel: Model,
         bossName: string,
         durationSec: number?,
         onFinish: (() -> ())?,
     }
     export type DefeatRequest = {
         bossModel: Model,
         bossName: string,
         durationSec: number?,
         onFinish: (() -> ())?,
     }
     function BossCutsceneDriver.isActive(): boolean
     function BossCutsceneDriver.playIntro(request: IntroRequest): boolean
     function BossCutsceneDriver.playDefeat(request: DefeatRequest): boolean
     function BossCutsceneDriver.cancel()
     ```
   - **Lock & HUD Protocol** (exact match to `CageHatchCutsceneDriver.luau`):
     - On start: `player:SetAttribute("FullSafeModalOwner", "Cutscene")`, `player:SetAttribute("FullSafeModalOpen", true)`, `player:SetAttribute("BossCutsceneActive", true)`, disable `PlayerModule:GetControls()`, bind `ContextActionService` sink (`WildHunterBossCutsceneSink`) for movement/combat/jump keys, save `ProximityPromptService.Enabled = false`, save `camera.CameraType`, `camera.FieldOfView`, `camera.CFrame`, and freeze character horizontal velocity.
     - On finish OR `cancel()` OR `player.CharacterRemoving` OR `bossModel` removed: **unconditionally restore** camera (`CameraType`, `FieldOfView`, `CFrame`), controls, `ContextActionService:UnbindAction`, `ProximityPromptService.Enabled`, clear `BossCutsceneActive = false`, and release `FullSafeModalOwner` / `FullSafeModalOpen` if owner is still `"Cutscene"`.
   - **Cinematic Overlay (`ResponsiveCanvas`, `displayOrder = 80`)**:
     - Top & bottom black letterbox bars (`10%` height, sliding smoothly with `letterboxAlpha`).
     - Styled bottom banner (`UITheme.createPanel("Modal", ...)` / deep slate + gold stroke) showing:
       - Intro: Gold pill `LocalizationKeys.Cutscene_Boss_IntroTag` + bold `request.bossName` + muted subtitle `LocalizationKeys.Cutscene_Boss_IntroSub`.
       - Defeat: Crimson/Gold bold `LocalizationKeys.Cutscene_Boss_DefeatTitle` (`KNOCKED OUT!` / `완전 KO!`) + subtitle `LocalizationKeys.Cutscene_Boss_DefeatSub`.
   - **Intro Shot (`playIntro`)**:
     - Play `SoundManager.playCue("BossIntroWhoosh")` at `0.0s`.
     - Per-frame `RunService:BindToRenderStep("WildHunterBossCutscene", Enum.RenderPriority.Camera.Value + 50, ...)`:
       - Sample `BossCutsceneRules.evaluateIntroShot(elapsed, duration)`.
       - Position camera around boss chest/front using `cameraDistance`, `cameraHeightOffset`, `arcAngleDeg`, and blend back to `savedCFrame` via `returnBlend`.
       - Fire `SoundManager.playCue("BossRoar")` once when `shouldTriggerRoar`, and `CameraShakeDriver` (respecting `ClientSettingsStore.get().cameraShake`) once when `shouldTriggerShake`.
   - **Defeat Shot (`playDefeat`)**:
     - Sample `BossCutsceneRules.evaluateDefeatShot(elapsed, duration)`.
     - **Procedural Fall-Back Fallback**: Check if boss model is playing `Boss_Gym_Defeat_FallBack` (`bossModel:GetAttribute("BossAnimClip") == "Boss_Gym_Defeat_FallBack"` and an `Animator` has an active track). If NOT playing the authored fall-back clip (e.g. whitebox or pre-MCP boss), apply a clean local-client visual `fallPitchDeg` + `bounceOffsetY` tilt on `bossModel`'s `PrimaryPart` (or restored cleanly before finish) so the comedic backward starfish flop is **always** visible!
     - Once `shouldTriggerCrash`: play `SoundManager.playCue("BossDefeatCrash")`, trigger impact camera shake (`amplitude = 0.65`, `0.30s`), and spawn a fast expanding white dust shockwave ring at the boss's floor impact point (respecting `reducedVfx`).
     - Once `dizzyActive`: spawn **`VFX_Boss_DizzyStars`** above the boss's head (`Head` part/bone position or `PrimaryPart` head offset + `2.6` studs):
       - 5 bright neon-gold 4-point star assemblies (`Neon`, `#FDE047`, `CanCollide = false`, `Anchored = true`) + 1 tilted cyan/white spiral halo ring orbiting continuously via `BossCutsceneRules.computeDizzyStarOffset(...)`!
       - Play `SoundManager.playCue("BossDizzySpin")` once when `shouldTriggerDizzySfx`.
       - Keep the dizzy stars spinning above the knocked-out boss for `BossCutsceneRules.DIZZY_VFX_LIFETIME_SEC` (`3.6s`) or until the boss model disappears, even after the 2.2s camera returns to gameplay, then destroy the VFX folder cleanly!
2. **`DungeonHudController.client.luau`**:
   - Read `resetSeq` on `BossHud` (`readNumber(row.resetSeq) or 0`).
   - Track `wasInBossZone: boolean`, `wasBossAlive: boolean`, `seenIntroResetSeqByFloor: { [number]: number }`.
   - Add helper `findFloorBossModel(floorNumber: number): Model?` searching `Workspace:FindFirstChild("WildHunterDungeons")` for the floor's model with `GetAttribute("IsBoss") == true`.
   - When `DungeonStateSync` arrives:
     - If `BossCutsceneRules.shouldPlayIntroCutscene(wasInBossZone, nextInBossZone, nextBossAlive, seenSeq, nextResetSeq)`:
       - Record `seenIntroResetSeqByFloor[floor] = nextResetSeq`.
       - Locate boss model -> call `BossCutsceneDriver.playIntro({ bossModel = model, bossName = localizedBossName })`.
     - If `BossCutsceneRules.shouldPlayDefeatCutscene(nextInBossZone, wasBossAlive, nextBossAlive)`:
       - Locate boss model -> call `BossCutsceneDriver.playDefeat({ bossModel = model, bossName = localizedBossName })`.
   - Call `BossCutsceneDriver.cancel()` in `cleanup()`.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/BossCutsceneRules.spec.luau` verifies:
  - Odd/even floor gym workout routine selection (`DumbbellCurl` vs `BenchPress`) and clip names.
  - `shouldPlayIntroCutscene` triggers once per `resetSeq` on `false -> true` zone entry, ignores duplicate syncs, and re-triggers when `resetSeq` increments.
  - `shouldPlayDefeatCutscene` triggers only on `alive: true -> false` inside boss zone.
  - `evaluateIntroShot` (`0.0`, `0.35`, `0.55`, `1.45`, `2.0`) and `evaluateDefeatShot` (`0.0`, `0.5`, `0.85`, `0.90`, `1.2`, `2.2`) satisfy exact beat transitions, `fallPitchDeg` reaches `-88`, positive post-crash `bounceOffsetY`, `dizzyActive` & `finished` bounds, and NaN/negative guards.
  - `computeDizzyStarOffset` produces finite evenly spaced orbital points.
- [x] `tests/unit/DungeonRuntimeDomain.spec.luau` verifies `bossIntroFreezeUntil` suppresses boss attacks for `2.2s` after first boss-zone entry and allows attacks after `2.2s`.
- [x] All modified client/server scripts stay under Luau's 200 local-register limit.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content-check + all `lune` tests).
- [x] Zero Roblox engine globals inside `Shared/Rules/BossCutsceneRules.luau` or `Server/Domain/DungeonRuntimeDomain.luau`.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/BOSS_CUTSCENE_CONTI.md and docs/tasks/TASK-119.md, then implement strictly within Scope & Files and Data Contracts.
Summary of changes:
1) Create pure `src/ReplicatedStorage/Shared/Rules/BossCutsceneRules.luau` + `tests/unit/BossCutsceneRules.spec.luau` (gym workout routines, 2.0s Intro & 2.2s Defeat shot curves, trigger predicates, dizzy-star orbit math) and register gym clip names in `AnimationContractRules.luau`.
2) Update `DungeonRuntimeDomain.luau` (+ regression test in `tests/unit/DungeonRuntimeDomain.spec.luau`) with `bossIntroFreezeUntil` (2.2s AI attack freeze on first idle boss-zone entry).
3) Update `DungeonRuntimeAdapter.luau` to play pre-combat Gym Workout Idle + mount/show `Prop_GymDumbbell`/`Prop_GymBenchPress` (with clean whitebox fallback), hide props on combat start, play `Boss_Gym_Intro_Flex` / `Boss_Gym_Defeat_FallBack` with safe fallbacks, ensure `CORPSE_TOTAL_SEC >= 3.6`, and emit `resetSeq` in `DungeonStateSync.boss`.
4) Create `src/StarterPlayer/StarterPlayerScripts/Client/Systems/BossCutsceneDriver.luau` (following `CageHatchCutsceneDriver.luau` lock/HUD/camera restore safety, procedural fall-back fallback, overhead spinning `VFX_Boss_DizzyStars` + dust ring, pre-synced SFX & LocalizationKeys) and wire it into `DungeonHudController.client.luau`.
Do NOT touch IdleHudController, DiabloHudBar, LoadingScreen, PreloadRules, EquipmentHudController, Excel sheets, or WildHunter.csv (all keys and SFX are already synced).
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, confirm scripts stay under 200 locals, and report changed files and test summary concisely.
```

## 7. Result
- `verify.ps1`: `PASS 684/684 (79 files)`
- Module locals: adapter 179, dungeon HUD 173, cutscene driver 67, domain 39
- Excel / `WildHunter.csv` / `LocalizationKeys.luau` unchanged. Studio playtest not run.
