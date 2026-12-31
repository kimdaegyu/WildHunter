# TASK-265: Keep Gym Modal Open on Claim, Scale Offline Gold Flights by Dumbbell Pile, Hide Dummy EXP/s Sub-Label

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High` *(pure-Luau feedback rules, client HUD/UI wiring, and Lune unit tests)*
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (CurrencyFeedback 15/15, full verification 1254/1254 across 125 files, exit 0)
- **Pillar**: Idle

## 1. Goal (1-2 sentences)
Deliver three idle-loop UX/feedback improvements: (1) keep the Gym Pen modal open when clicking `Claim` on ready cages so players can claim multiple cages consecutively; (2) scale the number and duration of flying offline-gold icons to match how many dumbbells are stacked in the offline gold pile; (3) hide the small `+{amount}/s` (`expRateLabel`) text below the bottom-left EXP readout during Training Dummy training.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/CurrencyFeedbackRules.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/PenRosterController.client.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/PenWorldController.client.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/CageHatchCutsceneDriver.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/IdleHudController.client.luau`
- `tests/unit/CurrencyFeedbackRules.spec.luau`

### Out of Scope (Do NOT touch)
- Server-side `IdleLoopAdapter.luau` or `IdleSessionDomain.luau`
- `LobbySignboardController.client.luau` (the overhead `BaseExpRate` badge above `DummyUpgradeSign` MUST remain intact, and `LocalizationKeys.Hud_HunterExpRate` MUST NOT be removed)
- Boss arena bounds (`TASK-264`) or Cage placement cutscene (`TASK-266`)
- `OfflineGoldPileRules.luau` pile geometry

## 3. Reference (Optional — KDS Reuse)
- Existing pile computation in `src/ReplicatedStorage/Shared/Rules/OfflineGoldPileRules.luau` (`pile.dumbbellCount` in `1..73`, `pile.fillRatio` in `0.02..1.0`).

## 4. Specification & Data Contracts

### A. Keep Gym Pen Modal Open on Cage `Claim` (Consecutive Claims)
1. **`PenRosterController.client.luau`** (`onClaimEgg`, ~line 1355):
   - Remove `setOpen(false)` so the Gym Pen modal remains open after clicking `Claim`.
   - Keep `player:SetAttribute("NoCameraHatchUntil", os.clock() + 5)` and `fire("HatchEgg", { eggUid = uid })`.
2. **`PenWorldController.client.luau`** (`startHatchCutscene`, ~line 2529):
   - Compute `skipCameraMove` as:
     ```luau
     local noCamUntil = player:GetAttribute("NoCameraHatchUntil")
     local penModalOpen = player:GetAttribute("FullSafeModalOwner") == "Pen"
     local skipCameraMove = penModalOpen
         or (type(noCamUntil) == "number" and noCamUntil == noCamUntil and noCamUntil >= os.clock())
     ```
   - **Do NOT clear `NoCameraHatchUntil` to `nil`** inside `startHatchCutscene`! Clearing it caused the 2nd rapid consecutive `Claim` response to run with `skipCameraMove = false`, which hijacked `FullSafeModalOwner = "Cutscene"` and closed the Pen modal.
3. **`CageHatchCutsceneDriver.luau`** (`buildLetterbox`, ~line 575):
   - Ensure `banner` (`CanvasGroup`) and `panel` (`RevealPanel`) explicitly set `Active = false` so the reveal banner at `displayOrder = 100` never blocks mouse/touch clicks on the still-open Pen modal underneath when `skipCameraMove == true`.

### B. Offline Gold Coin Flight Count & Duration Scaled by Dumbbell Pile
1. **`CurrencyFeedbackRules.luau`** (100% pure Luau, backward-compatible signatures):
   - Keep existing constants `MIN_COIN_FLIGHT_COUNT = 12`, `MAX_COIN_FLIGHT_COUNT = 18`, `REDUCED_VFX_COIN_COUNT = 5` unchanged for legacy callers without pile args.
   - Add new constants:
     ```luau
     CurrencyFeedbackRules.PILE_MIN_COIN_FLIGHT_COUNT = 6
     CurrencyFeedbackRules.PILE_MAX_COIN_FLIGHT_COUNT = 48
     CurrencyFeedbackRules.REDUCED_VFX_MAX_COIN_COUNT = 10
     CurrencyFeedbackRules.COIN_STAGGER_MIN_SEC = 0.16
     CurrencyFeedbackRules.COIN_STAGGER_MAX_SEC = 1.45
     ```
   - Extend `computeCoinFlightCount`:
     ```luau
     function CurrencyFeedbackRules.computeCoinFlightCount(
         gainedGold: number,
         reducedVfx: boolean,
         pileFillRatio: number?,
         dumbbellCount: number?
     ): number
     ```
     - If `not isPositiveFinite(gainedGold)`, return `0`.
     - Resolve normalized pile ratio `ratio: number?` when either `pileFillRatio` or `dumbbellCount` is provided as a positive finite number:
       - If `isPositiveFinite(pileFillRatio)`: `ratio = math.clamp(pileFillRatio, 0, 1)`.
       - Else if `isPositiveFinite(dumbbellCount)`: `ratio = math.clamp((dumbbellCount - 1) / 72, 0, 1)` (matching `OfflineGoldPileRules.MAX_DUMBBELLS = 73`).
     - If `ratio ~= nil`:
       - If `reducedVfx == true`: return `math.clamp(math.floor(3 + ratio * (REDUCED_VFX_MAX_COIN_COUNT - 3) + 0.5), 3, REDUCED_VFX_MAX_COIN_COUNT)` (scales 3..10).
       - Normal VFX: smooth monotonic curve from `PILE_MIN_COIN_FLIGHT_COUNT` (6) at tiny pile up to `PILE_MAX_COIN_FLIGHT_COUNT` (48) at full pile:
         `math.clamp(math.floor(PILE_MIN_COIN_FLIGHT_COUNT + (ratio ^ 0.85) * (PILE_MAX_COIN_FLIGHT_COUNT - PILE_MIN_COIN_FLIGHT_COUNT) + 0.5), PILE_MIN_COIN_FLIGHT_COUNT, PILE_MAX_COIN_FLIGHT_COUNT)`.
     - If `ratio == nil` (legacy callers): preserve exact existing behavior (`REDUCED_VFX_COIN_COUNT` if `reducedVfx`, else `math.clamp(12 + math.floor(math.log10(math.max(1, gainedGold)) * 0.65), 12, 18)`).
   - Add helper `CurrencyFeedbackRules.computeCoinFlightStaggerSec(count: number, pileFillRatio: number?): number`:
     - Uses `ratio = if isPositiveFinite(pileFillRatio) then math.clamp(pileFillRatio, 0, 1) else math.clamp((math.max(1, count) - PILE_MIN_COIN_FLIGHT_COUNT) / math.max(1, PILE_MAX_COIN_FLIGHT_COUNT - PILE_MIN_COIN_FLIGHT_COUNT), 0, 1)`.
     - Returns `COIN_STAGGER_MIN_SEC + (COIN_STAGGER_MAX_SEC - COIN_STAGGER_MIN_SEC) * ratio` (0.16s for small pile -> 1.45s sustained shower for full dumbbell tower).
   - Extend `computeCoinFlightSpecs`:
     ```luau
     function CurrencyFeedbackRules.computeCoinFlightSpecs(
         startX: number,
         startY: number,
         targetX: number,
         targetY: number,
         count: number,
         rngNext: (() -> number)?,
         pileFillRatio: number?
     ): { CoinFlightSpec }
     ```
     - Raise `total` clamp from `32` to `PILE_MAX_COIN_FLIGHT_COUNT` (`48`).
     - Compute `staggerSpan`: when `pileFillRatio ~= nil` or `total > MAX_COIN_FLIGHT_COUNT`, use `CurrencyFeedbackRules.computeCoinFlightStaggerSec(total, pileFillRatio)`; otherwise preserve `0.28` for legacy callers so small/legacy bursts stay snappy.
     - Scale `durationSec` gently with pile size: `0.48 + (if isPositiveFinite(pileFillRatio) then math.clamp(pileFillRatio, 0, 1) * 0.24 else 0) + uDur * 0.22` so tall piles feel grander and last longer in flight.
     - Keep `delaySec = ((i - 1) / math.max(1, total - 1)) * staggerSpan + uDelay * 0.05`.
2. **`PenWorldController.client.luau`** (`syncOfflineGoldPile` & `checkOfflinePilePickup`, ~lines 2690–2890):
   - Track `offlinePileCount = 0` and `offlinePileFillRatio = 0` alongside `offlinePileGold` / `offlinePileTopY` (reset to `0` in `clearOfflineGoldPile()`, assign `pile.dumbbellCount` and `pile.fillRatio` in `syncOfflineGoldPile()`).
   - In `checkOfflinePilePickup`, right alongside `player:SetAttribute("OfflineClaimOrigin", ...)`, set:
     ```luau
     player:SetAttribute("OfflineClaimDumbbellCount", offlinePileCount)
     player:SetAttribute("OfflineClaimFillRatio", offlinePileFillRatio)
     ```
3. **`IdleHudController.client.luau`** (`startOfflineGoldFlight`, ~line 712):
   - Read `OfflineClaimDumbbellCount` and `OfflineClaimFillRatio` attributes from `player` (and clear them after reading so stale values aren't reused).
   - Fallback if attributes are nil: derive `fillRatio` from `PendingOfflineElapsedSec` / `OfflineGoldCapSec` if positive finite.
   - Pass `fillRatio` and `dumbbellCount` into `CurrencyFeedbackRules.computeCoinFlightCount(gainedGold, reducedVfx, fillRatio, dumbbellCount)` and `fillRatio` into `CurrencyFeedbackRules.computeCoinFlightSpecs(startX, startY, targetX, targetY, count, math.random, fillRatio)`.
   - Also throttle coin-arrival `SoundManager.playCue("UiClick")` slightly (e.g. min interval `0.045s`) so 48 coins arriving over ~1.5s produce a crisp rapid coin-clink cascade without saturating audio channels.

### C. Hide Bottom-Left Dummy EXP/s Sub-Label (`+4.16T/s`)
1. **`IdleHudController.client.luau`** (~lines 472–485, 1226–1257):
   - Do NOT display `expRateLabel` (`+{amount}/s`) under `expReadout` in the bottom-left HUD during Training Dummy training.
   - Keep `expRateLabel.Visible = false` permanently (or remove the unused label cleanly) and keep `expReadout.Size = UDim2.new(1, -(STAT_ICON + 8), 1, 0)` at all times so the EXP number uses the full row height cleanly without shifting up/down.
   - Keep `HunterExpRate` attribute untouched (other systems like `LobbySignboardController` read it for floating dummy popups).

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `tests/unit/CurrencyFeedbackRules.spec.luau` verifies:
  - Legacy `computeCoinFlightCount(1e6, false)` and `computeCoinFlightCount(1e6, true)` remain backward-compatible.
  - Pile-scaled `computeCoinFlightCount` increases strictly monotonically from small pile (`fillRatio = 0.02` / `dumbbellCount = 1` -> `6`) to medium (`fillRatio = 0.5`) to full tower (`fillRatio = 1.0` / `dumbbellCount = 73` -> `48`), and scales `3..10` under `reducedVfx = true`.
  - `computeCoinFlightSpecs` with high `pileFillRatio` generates up to 48 specs and has strictly longer total flight span (`max(delaySec + durationSec)`) than a small pile.
  - Invalid/NaN/Inf/negative `pileFillRatio` and `dumbbellCount` degrade gracefully without NaN outputs.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + `lune`).
- [ ] Zero Roblox engine globals inside `Shared/Rules/`.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`** *(in Cursor)*
```text
Read docs/tasks/TASK-265.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope. Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter CurrencyFeedback -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-265.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
