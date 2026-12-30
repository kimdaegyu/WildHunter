# TASK-257: Conditional Q/E/R Burst Bonuses, 3-Tier Hit Feel Popups, KO Cutscene Polish, and B8 Floor Separation

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High`
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (Damage 9/9, full verification 1232/1232 across 125 files, exit 0)
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Elevate hit impact feel and tactical skill choices so players save and unleash `Q/E/R` at peak moments (`Q` on Large burst windows, `E` to gap-close after boss lunges, `R` on `Tail`), see crisp 3-tier damage popups (`Normal` / `WeakTail` / `BurstCrit`) and stronger `JUST DODGE!` feedback, keep KO cutscenes unobstructed by weapons or level-up popups, and visually distinguish B8 Tiger's arena floor from B7 Bull's.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/DamageRules.luau` *(add pure `computeConditionalSkillBonus` for `Q` burst-window bonus, `E` gap-close bonus, and `R` tail part-break bonus with strict cap so stacking never explodes)*
- `src/ReplicatedStorage/Shared/Rules/CombatFeelRules.luau` *(add pure `resolveDamagePopupTier` returning `Normal` / `WeakTail` / `BurstCrit` scale, color RGB, bounce pop, hitstop & FOV punch; add pure `resolveJustDodgeFeedbackSpec` for punchier evade feedback)*
- `src/ReplicatedStorage/Shared/Rules/LevelUpFeedbackRules.luau` *(add pure `shouldDeferLevelUpBanner(bossKoCutsceneActive: boolean, koElapsedSec: number): boolean` so milestone modals wait until Boss KO + Gym Partner beat finishes)*
- `src/ReplicatedStorage/Shared/Rules/EnvironmentRules.luau` *(give floor 8 / B8 Sunstripe Tiger arena a distinct warm golden-stone/temple floor accent color so B7 Bull and B8 Tiger do not look identical back-to-back)*
- `src/ServerScriptService/Server/Adapters/CombatRuntimeAdapter.luau` *(apply `DamageRules.computeConditionalSkillBonus` for `Skill1`/`Skill2`/`Special` (`E`/`R`/`Q`) and include `isBurstWindow` / `isWeakTail` flags in hit feedback payloads)*
- `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau` *(render 3-tier damage numbers via `CombatFeelRules.resolveDamagePopupTier`, stronger `JUST DODGE!` callout + micro-punch, and temporarily hide local player weapon mesh while Boss KO cutscene attribute is active)*
- `src/StarterPlayer/StarterPlayerScripts/Client/UI/BossCombatOverlay.luau` *(display bold `"TAIL BROKEN! DMG x1.5"` / `"GROGGY! BURST TIME!"` banner during Large burst windows using `ResponsiveCanvas`)*
- `src/StarterPlayer/StarterPlayerScripts/Client/LevelUpFeedbackController.client.luau` *(consult `LevelUpFeedbackRules.shouldDeferLevelUpBanner` so `Feet Slot Unlocked` etc. appear ~2.2s after Boss KO starts instead of covering the knocked-out boss)*
- `src/localization/WildHunter.csv` *(add EN+KO keys for `Boss_Banner_Burst_Groggy`, `Boss_Banner_Burst_TailBreak`, `Combat_JustDodge_Callout`; run `scripts/sync-content.ps1 -LocalizationOnly`)*
- `tests/unit/DamageRules.spec.luau`, `tests/unit/CombatFeelRules.spec.luau`, `tests/unit/LevelUpFeedbackRules.spec.luau`, `tests/unit/EnvironmentRules.spec.luau`

### Out of Scope (Do NOT touch)
- Do NOT change boss turn rate, tail hitbox, knockdown wiggle pose, or stun dizzy stars (`TASK-254`).
- Do NOT change ground telegraphs, leap-slam/jump-ring windups, or boss highlights (`TASK-255`).
- Do NOT change `P056`, `P058`, `P046`, `N08`, or timeout HUD banner retention (`TASK-256`).
- Do NOT touch DataStore schemas, save migrations, or Studio 3D prefabs (`ServerStorage.Prefabs`).

## 3. Reference
- `docs/B6_B7_B8_GAMEPLAY_REVIEW.md` (§2 Q·E·R skill choices, B7 level-up modal covering KO boss).
- `docs/B6_B8_BOSS_COMBAT_EVALUATION.md` (§4.1 B6 greatsword covering KO boss, §4.2 B7 level-up covering KO boss, §5.1 single-answer dodge->QER loop, §5.4 B7/B8 identical floor, §5.5 tiny damage numbers & weak EVADED feedback).
- `docs/UI_GUIDELINES.md` & skill `responsive-roblox-ui` (keep all HUD banners inside `ResponsiveCanvas`, never overlap Bottom-Right mobile combat buttons `Y >= 0.66`).

## 4. Specification & Data Contracts
- **Pure `DamageRules.luau` Conditional Skill Bonus**:
  ```luau
  export type ConditionalSkillInput = {
      moveKey: string,            -- "Special" (Q), "Skill1" (E), "Skill2" (R), or normal move
      bossPhase: string?,         -- "KnockedDown" | "Stunned" | "PartBreak" | ...
      bossDamageState: string?,   -- "GroggyExpose" | "Vulnerable" | ...
      startDistanceStuds: number?,-- distance from attacker to boss at skill cast start
      hitPartId: string?,         -- "Tail" | nil
      partAlreadyBroken: boolean?,
  }

  export type ConditionalSkillBonus = {
      hpDamageMult: number,       -- clamped [1.0, 1.45]
      partBreakMult: number,      -- clamped [1.0, 2.0]
      bonusTag: "None" | "BurstFinisher" | "GapClose" | "TailBreaker",
  }

  function DamageRules.computeConditionalSkillBonus(input: ConditionalSkillInput): ConditionalSkillBonus
  ```
  - Rules:
    1. **`Q` (`Special`)**: If `bossPhase == "KnockedDown" or bossPhase == "Stunned" or bossDamageState == "GroggyExpose"` → `hpDamageMult = 1.35`, `partBreakMult = 1.0`, `bonusTag = "BurstFinisher"`. *(Note: stacks cleanly with `GroggyExpose` `1.5x` or caps combined external mult safely in `CombatRuntimeAdapter` at `<= 1.85x`.)*
    2. **`E` (`Skill1`)**: If `startDistanceStuds >= 12` (finite) → `hpDamageMult = 1.30`, `partBreakMult = 1.0`, `bonusTag = "GapClose"`.
    3. **`R` (`Skill2`)**: If `hitPartId == "Tail" and partAlreadyBroken ~= true` → `hpDamageMult = 1.0`, `partBreakMult = 2.0`, `bonusTag = "TailBreaker"`.
    4. Any other move or invalid/NaN inputs → `1.0, 1.0, "None"`.
- **Pure `CombatFeelRules.luau` 3-Tier Damage Popup & Just-Dodge Spec**:
  ```luau
  export type DamagePopupTier = "Normal" | "WeakTail" | "BurstCrit"

  export type DamagePopupStyle = {
      tier: DamagePopupTier,
      scaleMult: number,      -- Normal: 1.0, WeakTail: 1.28, BurstCrit: 1.60
      colorRgb: { r: number, g: number, b: number },
      bounceScalePeak: number,-- Normal: 1.12, WeakTail: 1.35, BurstCrit: 1.55
      lifetimeSec: number,    -- Normal: 0.75, WeakTail: 0.95, BurstCrit: 1.15
      hitstopBoostSec: number,-- Normal: 0, WeakTail: 0.015, BurstCrit: 0.035
      fovPunchPreset: CameraShakePreset, -- Normal: "None", WeakTail: "Light", BurstCrit: "Medium"
  }

  function CombatFeelRules.resolveDamagePopupTier(
      isWeakPoint: boolean?,
      isCrit: boolean?,
      isBurstWindow: boolean?,
      isFullChargeOrSpecial: boolean?
  ): DamagePopupStyle
  -- BurstCrit (gold rgb(255, 215, 64)) when (isBurstWindow and (isCrit or isFullChargeOrSpecial)) or (isWeakPoint and isFullChargeOrSpecial).
  -- WeakTail (vibrant orange rgb(255, 145, 40)) when isWeakPoint == true.
  -- Normal (crisp white rgb(248, 250, 252)) otherwise.
  ```
- **Pure `LevelUpFeedbackRules.luau` KO Deferral**:
  ```luau
  function LevelUpFeedbackRules.shouldDeferLevelUpBanner(
      bossKoCutsceneActive: boolean?,
      koElapsedSec: number?
  ): boolean
  -- Returns true while bossKoCutsceneActive == true and finite koElapsedSec < 2.2 (clamped guard: max defer 3.0s so modals never stall permanently).
  ```
- **Pure `EnvironmentRules.luau` B8 Floor Distinction**:
  - Override floor `8` arena floor tint/surface palette so B8 (Sunstripe Temple) uses warm temple sandstone/gold-ochre distinct from B7 (Canyon red-brown sand), while preserving contrast against crimson/cyan telegraphs.
- **Edge Cases**:
  1. Ensure weapon mesh visibility is ALWAYS restored when Boss KO cutscene finishes, cancels, or player respawns/teleports (store & restore previous `LocalTransparencyModifier` cleanly).
  2. Ensure deferred level-up modals flush reliably even if KO cutscene ends early or player leaves dungeon.
  3. All banners respect `ResponsiveCanvas` safe insets and leave Bottom-Right (`Y >= 0.66`) completely unobstructed on mobile.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `DamageRules.spec.luau` verifies `Q`/`E`/`R` conditional bonuses, broken-tail guard on `R`, distance boundary (`11.9` vs `12.0`) on `E`, and NaN/unknown inputs.
- [ ] `CombatFeelRules.spec.luau` verifies all 3 `DamagePopupTier` branches (`Normal` / `WeakTail` / `BurstCrit`) and scale/color/hitstop/FOV ordering.
- [ ] `LevelUpFeedbackRules.spec.luau` verifies deferral during `0..2.2s` of KO cutscene and release afterward or when inactive.
- [ ] `EnvironmentRules.spec.luau` verifies floor 7 and floor 8 return distinct arena floor colors.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly` succeeds cleanly.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content checks + all `lune` tests).
- [ ] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-257.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope. Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
After editing src/localization/WildHunter.csv, run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly`.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Damage -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-257.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
