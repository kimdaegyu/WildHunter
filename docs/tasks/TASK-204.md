# TASK-204: High-Impact Hunter Level-Up Presentation (Fullscreen VFX/SFX, Non-Blocking Banner & Milestone Popup)

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High`
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (1073/1073 tests passing)
- **Pillar**: Idle | HackAndSlash | BossAction

## 1. Goal (1-2 sentences)
Deliver high-visibility Hunter Level-Up feedback that maximizes player dopamine without interrupting fast early combat: non-blocking fullscreen gold vignette flash, 3D vertical light-pillar VFX, fanfare SFX, and top-center animated banner on every level-up, plus an impactful celebration popup for milestone levels (`Lv.5 / 10 / 15 / 30 / 50 / 75 / 99`) and new equipment slot unlocks.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/LevelUpFeedbackRules.luau` *(new 100% pure presentation queue & milestone classifier)*
- `src/StarterPlayer/StarterPlayerScripts/Client/LevelUpFeedbackController.client.luau` *(new client VFX/SFX/UI presentation controller)*
- `tests/unit/LevelUpFeedbackRules.spec.luau` *(new unit test)*

### Out of Scope (Do NOT touch)
- Do NOT modify server EXP award logic (`TASK-201`) or persistent HUD rails (`TASK-203`).
- Do NOT use raw pixel offsets on 3D `BillboardGui`s or bypass `ResponsiveCanvas` for 2D UI.
- Do NOT hardcode Roblox audio AssetIds — always play `LevelUp` / `LevelUpMilestone` cues through `SoundManager.playCue`.

## 3. Reference
- `docs/UI_GUIDELINES.md` (Style 1 Deep Slate Action Pop, `UIThemeTokens`, `ResponsiveCanvas`)
- `docs/DATA_SCHEMA.md` (§16 `SoundDataSheet.xlsx` cues: `LevelUp`, `LevelUpMilestone`)

## 4. Specification & Data Contracts
1. **Pure `LevelUpFeedbackRules.luau`**:
   ```luau
   export type LevelUpEventPayload = {
       oldLevel: number,
       newLevel: number,
       skillPointsGained: number,
       milestones: { number },
       newlyUnlockedSlot: string?,
       inBossCombat: boolean,
   }

   export type FeedbackAction = {
       bannerTitleKey: string,
       oldLevel: number,
       newLevel: number,
       soundCue: "LevelUp" | "LevelUpMilestone",
       showMilestonePopupNow: boolean,
       deferMilestonePopup: boolean,
       popupHighlights: { { kind: string, value: string | number } },
   }

   function LevelUpFeedbackRules.planFeedback(payload: LevelUpEventPayload): FeedbackAction
   function LevelUpFeedbackRules.mergePendingMilestone(existing: FeedbackAction?, incoming: FeedbackAction): FeedbackAction
   function LevelUpFeedbackRules.coalesceRapidBanner(activeUntilSec: number, nowSec: number, newLevel: number): { extendUntilSec: number, displayLevel: number }
   ```
   - **Two-Tier Rule**:
     - **Standard Level-Up** (`#milestones == 0` and `newlyUnlockedSlot == nil`): plays `LevelUp` SFX + non-blocking fullscreen gold vignette flash + 3D pillar VFX + top-center banner (`1.8s`). Never shows a blocking modal!
     - **Milestone / Slot-Unlock Level-Up** (`#milestones > 0` or `newlyUnlockedSlot ~= nil`): plays `LevelUpMilestone` SFX + stronger gold burst VFX + celebration popup listing unlocked Skills (`Lv.5 Skill 1`, `Lv.10 Skill 2`), Skill Hubs (`Lv.15/35/50/75`), Max Cap (`Lv.99`), or Unlocked Equipment Slot (`B2..B12`).
     - **Combat Safety Queue**: If `inBossCombat == true` when a milestone triggers, show the non-blocking banner + VFX/SFX immediately and set `deferMilestonePopup = true` so the celebration popup appears cleanly once Boss combat ends or on return to 1F Lobby (coalescing multiple deferred milestones into one summary popup via `mergePendingMilestone`).
     - **Rapid Multi-Level Coalescing**: When early Dummy/Dungeon EXP triggers multiple levels within `1.8s`, smoothly update the live banner level (`Lv.1 -> Lv.4`) and refresh duration instead of stacking overlapping banners.
2. **Client `LevelUpFeedbackController.client.luau`**:
   - Mounts under `ResponsiveCanvas` (`IgnoreGuiInset = false`, `DeviceSafeInsets`, `DisplayOrder` above HUD, `Active = false` on fullscreen flash overlay so touch/mouse combat inputs NEVER block).
   - **Fullscreen VFX**: Radial/edge golden vignette frame tweened (`0.12s` peak alpha `0.42` -> `0.65s` smooth fade out) + radial sunburst rays behind the top banner. Under `ReducedVfx == true`, cap flash alpha at `0.18` and skip extra burst particles.
   - **3D Character VFX**: Spawns a short-lived (`1.2s`) golden translucent vertical light-pillar + rising sparkle `ParticleEmitter` anchored to `HumanoidRootPart` and explicitly cleaned up (`Debris` / tracked destroy on `CharacterRemoving` or expiry).
   - **SFX**: Calls `SoundManager.playCue("LevelUp")` or `SoundManager.playCue("LevelUpMilestone")`.
   - **Milestone Popup**: Deep Slate Action Pop card (`UITheme`) with golden ribbon, big `Lv.X` crest, unlocked feature pills, and crisp Emerald `Confirm` button (`Space`/`Enter` or click to close). Explicit cleanup of all `RBXScriptConnection`s and tweens.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/LevelUpFeedbackRules.spec.luau` covers standard non-blocking level-up, milestone popup trigger (`Lv.5/10/15/30/50/75/99`), new equipment slot popup trigger, Boss-combat deferral + multi-milestone merge, and rapid banner coalescing.
- [x] All text labels use `Localization` / `LocalizationKeys` (`AutoLocalize = false`, `ResponsiveCanvas.fitText`).
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content check + all `lune` tests).

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-204.md and docs/UI_GUIDELINES.md and implement strictly within Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope. Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter LevelUpFeedback -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-204.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
