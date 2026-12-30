# TASK-248: Boss Combat Redesign v3.2 Phase 3 — Remove Red Ground Telegraphs, 3D Diegetic VFX, 16-Boss Element Palettes, 2D HUD Overlays & Client BossSfx Wiring

- **Owner**: Codex (`GPT-6.3 Astra`)
- **Recommended Model**: Codex `GPT-6.3 Astra` — *3D/2D visual effects, diegetic telegraphs, 16-boss color/particle palettes, HUD visual polish, and client audio-visual sync*
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) if verification fails after 1 retry.
- **Status**: DONE (Telegraph 26/26, full 1183/1183 across 125 files, verify.ps1 exit 0)
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Implement Phase 3 of [BOSS_COMBAT_REDESIGN_V3.md](../BOSS_COMBAT_REDESIGN_V3.md) (§1.2, §6.1, §6.3): eliminate flat red ground UI telegraphs across all boss attacks, replace them with readable 3D diegetic VFX (limb flashes, landing shadows, ground fissures, 3D shockwave walls, 3D frost walls, magma/poison pools, boomerang guide beams), apply 16-boss attribute palettes, add responsive 2D combat overlays, and wire client playback + loop cleanup for the `BossSfx` packets emitted by `TASK-247`.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/TelegraphVisualRules.luau` *(pure Luau: 16-boss attribute palette resolver `resolveBossThemePalette(monsterId)`, diegetic telegraph mode resolver `resolveTelegraphVisualMode(patternCode, shape)`, `ReducedVfx` visibility rules)*
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/BossTelegraphController.luau` *(replace flat red UI fills with 3D diegetic VFX + limb flash + slash trails; wire `BossSfx` packet handler + looped SFX lifecycle cleanup)*
- `src/StarterPlayer/StarterPlayerScripts/Client/UI/` *(boss HUD shield/weaken status bar for `P046`/`P058`, 2D frost vignette for `P022`, 1-line `P031` boomerang guide banner, subtle element hit/enrage/just-dodge screen vignettes — strictly keeping Bottom-Right `Y >= 0.66` clear for mobile touch controls)*
- `src/localization/WildHunter.csv` *(only if adding new EN+KO keys for `WEAKENED +50%`, `EXHAUSTED`, `P031` boomerang guide; then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly`)*
- `tests/unit/TelegraphVisualRules.spec.luau` *(extend or create unit tests covering all 16 boss palettes, zero flat-red mode for `N01`–`N10` + v3.2 signatures, and `ReducedVfx` essential visibility)*

### Out of Scope (Do NOT touch)
- Do NOT modify server hit detection, timings, or pure combat rules (`BossCombatFSM.luau`, `BossMultiStageRules.luau`, `BossGimmickRules.luau`, `BossNeutralHabitRules.luau`, `BossSignatureBudgetRules.luau`, `DungeonRuntimeDomain.luau`, `BossPatternDataSheet.xlsx`). Server judgment must remain 100% unchanged.
- Do NOT edit Mixamo `.fbx` files, `Boss.model.json`, `BossAnimationDataSheet.xlsx`, or `scripts/studio/` (belongs to Phase 4 / `TASK-249`).
- Do NOT hand-edit generated files (`WildHunter.rojo.csv`, `LocalizationKeys.luau`, `*.txt`).

## 3. Specification & Data Contracts

### 3.1 Eliminate Red Ground UI Telegraphs → 3D Diegetic VFX (`TelegraphVisualRules` + `BossTelegraphController`)
- **Pure Mode Contract** in `TelegraphVisualRules.luau`:
  - Export `TelegraphVisualMode = "LimbFlashOnly" | "ChargeFissure" | "LandingShadow" | "WaveWall3D" | "FissurePillar" | "BreathStream3D" | "ResidualPool3D" | "DonutFissureBurst" | "FrostWall3D" | "SafeObject3D"`.
  - Export `resolveTelegraphVisualMode(patternCode: string, shape: string?): TelegraphVisualMode`:
    - `N01`, `N02`, `N03`, `N04`, `N05`, `N08`, `BasicAttack`, `P065` → `"LimbFlashOnly"` (**zero flat ground shape**; render 3D limb/eye flash sparkle + slash arc trail + `BossFlashCue` at `-0.22s` for `N02` finisher / `N03` / `N08`, and `BossTailWhistle` 3D on `N05` start).
    - `N06`, `P002`, `P044`, `P002_Magma`, `P044_Hyper` → `"ChargeFissure"` (3D ground dust/scorch crack strip + eye-lock beam, no red rectangle).
    - `N07`, `P006` (stage 1), `P066_LeapSlam` → `"LandingShadow"` (growing 3D dark ground shadow disc + rising gravel/dust particles, no red circle).
    - `N09`, `P010`, `P047`, `P006` (wave), `P035` (wave) → `"WaveWall3D"` (3D sculpted earth/frost/energy shockwave wall ring that clearly communicates `Space` jump height).
    - `P015` → `"FissurePillar"` (3D ground crack + rising smoke/ember column before detonation).
    - `N10`, `P023`, `P014` (breath), `P035` (beam) → `"BreathStream3D"` (mouth/hand energy gather VFX + 3D volumetric breath/beam stream).
    - `P042` (poison), `P002_Magma` (magma pool) → `"ResidualPool3D"` (3D bubbling toxic mist pool / sizzling magma pool, no red ring UI).
    - `P059` (donut `r=18.5..76`) → `"DonutFissureBurst"` (**simultaneous** 3D ground crack & upward burst across the entire donut zone — never a thin expanding ring so players never mistake it for a jump wave).
    - `P025` → `"FrostWall3D"` (3D jagged ice-spike + blizzard curtain ring shrinking in 1:1 lockstep with the live safe radius).
    - `P056` rocks / `P014` dome / `P058` pillars / `P054` prison / `P034` spears / `P022` braziers / `P028` chains / `P031` boomerangs → `"SafeObject3D"` (rely on crisp 3D objects + deep cover shadows / glowing dome / **3D magnetic guide Beam connecting `P031` boomerangs or boomerang-to-boss**).

### 3.2 16-Boss Attribute Theme Palettes (`TelegraphVisualRules.resolveBossThemePalette(monsterId)`)
- Define distinct 3D primary/accent/particle palette entries for all 16 bosses (`100..115`) matching [BOSS_COMBAT_REDESIGN_V3.md §6.3(B)](../BOSS_COMBAT_REDESIGN_V3.md#L254-L260):
  - `100` Buff Chick (golden feathers/sun dust)
  - `101..103` Zone 1 (Rabbit: forest leaf/earth; Fox: orange ember/wind; Wolf: silver-white claw/moonlight)
  - `104..106` Zone 2 (Boar: brown mud/rock; Crocodile: neon-lime toxic bubbles; Gorilla: mossy boulders/shockwave)
  - `107..109` Zone 3 (Bull: crimson sandstorm/brass sparks; Tiger: gold lightning/white-tiger shield aura; Lion: solar gold flame/clone afterimage)
  - `110..112` Zone 4 (Magma Rhino: magma cracks/embers; Inferno Bear: blazing chain fire; Magma Dragon: crimson dragonfire/gold dome)
  - `113..115` Zone 5 (Polar Bear: frost mist/warm brazier fire; Glacier Mammoth: giant ice spikes/blizzard; **Pomeranian `115`: pink + gold sparkles, stars/hearts/dumbbell gap-moe aura + hyper speed afterimages!**)

### 3.3 Responsive 2D Combat Overlays (Mobile-Safe, `Y < 0.66` Only)
- Follow `docs/UI_GUIDELINES.md` and `ResponsiveCanvas` rules; never cover center telegraph sightlines or bottom-right touch controls (`Y >= 0.66`):
  - **B7F `P058` Weaken (`+50% DMG`)**: broken-shield icon + live `10s` countdown bar attached to Boss HUD bar.
  - **B8F `P046` Reflect (`4s`) → Exhausted (`2s`)**: white metallic shield border on Boss HUD bar + brief white spark flash on `ReflectHit` → green `EXHAUSTED!` badge when reflect breaks.
  - **B13F `P022` Chill (`0..100%`)**: 4-corner 2D Frost Vignette scaling smoothly with chill ratio (melts away near braziers).
  - **B13F `P031` Boomerang**: clean top 1-line localized guide banner (`Collide the boomerangs!` / `부메랑을 충돌시키세요!`), auto-hides on clash/clear.
  - **Just Dodge / Enrage (`HP 40%`) / Element Hit**: crisp brief screen-edge vignette flashes (cyan/gold Just Dodge, crimson Enrage pulse, subtle lime/orange/cyan element hit).
  - **`ReducedVfx` Contract**: even when `ReducedVfx` is enabled, attack direction/limb flash, shield break, cover shadows, frost wall boundary, and safe dome boundary MUST stay 100% legible.

### 3.4 Client `BossSfx` Packet Playback & Looped Audio Lifecycle (`BossTelegraphController.luau`)
- Handle incoming `{ kind = "BossSfx", resetSeq, castId, stageId, cueKey, originX, originZ, floorY }` packets emitted by `DungeonRuntimeAdapter` (`TASK-247`):
  - Discard stale `resetSeq` packets immediately.
  - Guard against duplicate playback per `castId + stageId + cueKey` on the client side as well.
  - Dispatch through `SoundManager.playCue(cueKey, { position = Vector3.new(originX, floorY, originZ) })` so `Global2D` and `World3D` cues play accurately at the right spatial coordinates.
- Track active looped SFX handles (`BossChargeHum`, `BossLaserBeam`, `BossExhaustedPant`, `BossDumbbellSpin`, `BossHazardLoop`) by `castId` / `hazardId`:
  - Fade out and stop cast-bound loops immediately on `Cancel`, `End`, `Stun`, `Knockdown`, `PartBreak`, or `resetSeq` change (**zero ghost sounds**).
  - Stop residual hazard loops (`P042` poison, `P002_Magma` magma, `P022` brazier) strictly when the corresponding hazard instance despawns or resets.

## 4. Acceptance Criteria (Automated Tests Only)
- [ ] `tests/unit/TelegraphVisualRules.spec.luau` verifies all 16 boss palettes (`100..115`), verifies all `N01`–`N10` and v3.2 signature codes resolve to non-red diegetic modes (`LimbFlashOnly` / 3D modes), verifies `P059` maps to `DonutFissureBurst` (not `WaveWall3D`), and verifies `ReducedVfx` preserves essential readability.
- [ ] If `WildHunter.csv` is edited, `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly` succeeds cleanly.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + Excel/Localization checks + all `lune` tests).
- [ ] Zero Roblox engine globals inside `Shared/Rules/`.

## 5. Handoff Prompt (Copy & Paste into Codex)
> Select model: **`GPT-6.3 Astra`**
```text
Read docs/tasks/TASK-248.md and docs/BOSS_COMBAT_REDESIGN_V3.md (§1.2, §6.1, §6.3) and implement strictly within TASK-248 Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope (no server combat rules/FSM/Excel pattern table edits, no Mixamo/Studio scripts). Do NOT hand-edit generated localization or table files; if editing src/localization/WildHunter.csv, run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly`.
Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Telegraph -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-248.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
