# TASK-255: Top-Down 3-Color Hybrid Telegraphs (Melee, Leap-Slam, Jump-Ring Windup) and Boss Neon Blowout Removal

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High`
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (Telegraph 34/34, full verification 1207/1207 across 125 files, exit 0)
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Restore crisp, immediately readable top-down boss telegraphs across all combat patterns—3-color ground fill-in telegraphs for melee/heavy/charge attacks, explicit crimson fill-in & lock-flash rings for leap slams (`N07`/`P006`/`P059`), a `0.90s` converging cyan pre-launch warning ring + smooth 3D energy wave for jump rings (`N09`/`P010`/`P047`/`P006`/`P035`)—and eliminate full-body solid neon red/yellow/white boss highlights that obscure pose silhouettes.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/TelegraphVisualRules.luau` *(add pure 3-color tier palette, restore ground fill-in visual mode for `N01~N05, N08`, add pure `computeLeapSlamTelegraphSpec`, `computeJumpRingPreLaunchSpec`, and `resolveBossHighlightSpec` capping fill opacity)*
- `src/ReplicatedStorage/Shared/Rules/BossMultiStageRules.luau` *(remove `hideTelegraph = true` on `N01~N05, N08` neutral stages so server broadcasts telegraph geometry for melee/heavy attacks)*
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/BossTelegraphController.luau` *(render 3-color ground Fill-in telegraphs with lock-snap white rim flash, upgraded `LandingShadow` crimson rim + fill-in + `0.25s` lock flash + `BossLeapWhoosh`/`BossTelegraphPeak`, and upgraded `WaveWall3D` `0.90s` contracting cyan pre-launch ring + continuous smooth 3D ring wall instead of spaced neon blocks)*
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/VfxManager.luau` *(soften `WildHunterHitFlash` on bosses to subtle rim/outline flash `FillTransparency >= 0.85` instead of opaque solid white/red fill)*
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau` *(cap `applyBossTint`, `BossDamageReductionHighlight`, and `buildBossCloneModel` fill transparency via `TelegraphVisualRules.resolveBossHighlightSpec` so B6/B7/B8 bosses never turn into solid white/red/yellow glowing blobs)*
- `tests/unit/TelegraphVisualRules.spec.luau` *(and update any `BossMultiStageRules.spec.luau` assertions expecting `hideTelegraph == true` on `N01~N05, N08`)*

### Out of Scope (Do NOT touch)
- Do NOT modify boss turn rates, tail hitboxes, knockdown wiggle pose, or stun dizzy stars (`TASK-254`).
- Do NOT modify `P056`, `P058`, `P046` gimmick timers/triggers, `N08` knockback, or timeout HUD banners (`TASK-256`).
- Do NOT modify `Q/E/R` skill multipliers, damage number popup tiers, or KO/level-up modal ordering (`TASK-257`).
- Do NOT modify any `.xlsx` data sheets or `Boss.model.json`.

## 3. Reference
- `docs/B6_B8_BOSS_COMBAT_EVALUATION.md` (§4.1 B6 contrast, §4.3 B8 yellow afterimage & hit-flash blowout, §5.2/§5.5 telegraph readability & gapped neon jump wave blocks).
- `src/ReplicatedStorage/Shared/Rules/TelegraphVisualRules.luau` (`resolveTelegraphVisualMode`, lines 526–573).
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/VfxManager.luau` (`WildHunterHitFlash`, lines 1295–1340).
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau` (`BossDamageReductionHighlight`, `buildBossCloneModel`, `applyBossTint`, lines 3765–3990, 8910–8912).

## 4. Specification & Data Contracts
- **Pure `TelegraphVisualRules.luau` Additions & Updates**:
  ```luau
  export type TelegraphThreatTier = "NormalMelee" | "HeavyDanger" | "JumpRing" | "SafeZone"

  export type ThreatPaletteSpec = {
      tier: TelegraphThreatTier,
      fillRgb: ColorRgb,
      rimRgb: ColorRgb,
      lockFlashRgb: ColorRgb,
  }

  export type LeapSlamTelegraphSpec = {
      outerRadiusStuds: number,
      fillRadiusStuds: number,
      fillTransparency: number,
      rimThicknessStuds: number,
      isLockFlash: boolean,
  }

  export type JumpRingPreLaunchSpec = {
      isWindup: boolean,
      convergingRadiusStuds: number,
      ringTransparency: number,
      pulseAlpha: number,
      smoothSegmentCount: number, -- >= 48 on PC, >= 32 on Mobile so segments form a seamless ring
      gapFillOverlap: number,     -- >= 1.18 overlap factor so no gaps appear between segments
  }

  export type BossHighlightSpec = {
      fillTransparency: number,    -- ALWAYS >= 0.84 so boss pose silhouette is never washed out
      outlineTransparency: number, -- 0.05..0.35 crisp silhouette rim
      durationSec: number,
  }

  function TelegraphVisualRules.resolveThreatPalette(patternCode: string, isSafeArea: boolean?): ThreatPaletteSpec
  -- SafeZone -> emerald rgb(52, 211, 153)
  -- JumpRing (N09, P010, P047, P006/P035 ring) -> cyan rgb(56, 210, 255)
  -- NormalMelee (N01, N04, BasicAttack, P065) -> amber/orange rgb(251, 168, 36)
  -- HeavyDanger (N02, N03, N05, N06, N07, N08, N10, signatures) -> crimson rgb(239, 48, 48)

  function TelegraphVisualRules.computeLeapSlamTelegraphSpec(
      radiusStuds: number,
      progress: number,
      timeToHitSec: number
  ): LeapSlamTelegraphSpec

  function TelegraphVisualRules.computeJumpRingPreLaunchSpec(
      startRadiusStuds: number,
      progress: number,
      timeToHitSec: number,
      isMobile: boolean?
  ): JumpRingPreLaunchSpec

  function TelegraphVisualRules.resolveBossHighlightSpec(
      kind: "HitFlash" | "StatusTint" | "DamageReduction" | "Afterimage",
      reducedVfx: boolean?
  ): BossHighlightSpec
  ```
- **Visual Mode Routing (`resolveTelegraphVisualMode`)**:
  - Change `N01`, `N02`, `N03`, `N04`, `N05`, `N08`, `BasicAttack`, `P065` from `"LimbFlashOnly"` to `"GroundFillTelegraph"` (keep `"LimbFlashOnly"` in the union type for backward compatibility with any tests/callers, and keep limb flash cues active *in addition* to the ground fill-in).
  - Keep `N07`, `P006`, `P066_LeapSlam`, `P062` routed to `"LandingShadow"` (now rendered with exact-radius crimson rim + rising fill-in circle + `0.25s` white lock flash).
  - Keep `N09`, `P010`, `P047` (and `P006`/`P035` ring stages) routed to `"WaveWall3D"` (now rendering the `0.90s` contracting cyan pre-launch ring at boss feet before launch, then a seamless continuous 3D energy wave ring).
- **Rules & Edge Cases**:
  1. `BossHighlightSpec.fillTransparency` MUST strictly satisfy `>= 0.84` for all kinds (`HitFlash`, `StatusTint`, `DamageReduction`, `Afterimage`) so boss limbs and animations remain clearly visible even under rapid multi-hits or B8 `N08` dashes.
  2. `P059` (`DonutFissureBurst`): display inner safe circle border (emerald) + outer danger donut fill (crimson) clearly during windup before impact.
  3. All client telegraph parts and windup rings MUST clean up cleanly on `Cancel`, `Reset`, `Expire`, and controller teardown (zero leaked Workspace instances).
  4. `reducedVfx == true` keeps threat color boundaries, lock-flash timing, leap-slam radius, and jump-ring pre-launch ring 100% visible (only reduces decorative sparks/aftermath).
  5. Handle `NaN`, `Inf`, `radius <= 0`, and `progress` outside `[0, 1]` defensively in all pure rule helpers.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `TelegraphVisualRules.spec.luau` verifies: 3-color palette mapping across `NormalMelee`/`HeavyDanger`/`JumpRing`/`SafeZone`; `N01~N05, N08` resolve to `"GroundFillTelegraph"`; `computeLeapSlamTelegraphSpec` & `computeJumpRingPreLaunchSpec` clamp progress/radius and enforce `gapFillOverlap >= 1.18`; `resolveBossHighlightSpec` enforces `fillTransparency >= 0.84` for all kinds.
- [ ] `BossMultiStageRules.spec.luau` passes with `N01~N05, N08` stages broadcasting telegraphs (`hideTelegraph ~= true`).
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content checks + all `lune` tests).
- [ ] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-255.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope. Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Telegraph -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-255.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
