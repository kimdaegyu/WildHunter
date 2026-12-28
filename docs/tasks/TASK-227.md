# TASK-227: Cage Selling (Bag & Carried) + Offline Gold Dumbbell Pile Collision Claim

- **Owner**: Antigravity (`Gemini Neon`)
- **Recommended Model**: Antigravity `Gemini Neon`
- **Depends On**: `TASK-224` (and `TASK-223` for final `OfflineGoldDumbbell` prop & `OfflineGoldPileAnchor`, with clean fallback geometry until Studio prop is ready)
- **Status**: DONE (1106/1106 PASS)
- **Pillar**: Idle

## 1. Goal (1-2 sentences)
Wire server-authoritative Capture Cage selling (single, batch-by-grade, lock toggle, and direct sell when carrying a cage with a full bag) and replace the offline gold modal with a stacked gold dumbbell pile outside the Gym entrance that awards all accumulated `pendingOfflineGold` on character touch.

## 2. Scope & Files
### Create / Modify
- `src/ServerScriptService/Server/Core/DataConfig.luau` (add backward-compatible optional `pendingOfflineGold: number?`, `pendingOfflineElapsedSec: number?`; validate `cageInventory[i].locked`)
- `src/ServerScriptService/Server/Domain/IdleSessionDomain.luau` (accumulate offline gold into `pendingOfflineGold` instead of instant grant on join; add `claimOfflineGold`, `setCageLocked`, `sellCages`, `sellCagesByGrade`, `sellCarriedCage`)
- `src/ServerScriptService/Server/Adapters/IdleLoopAdapter.luau` (Remotes + rate limits for `SellCages`, `SellCagesByGrade`, `SetCageLocked`, `SellCarriedCage`, `ClaimOfflineGold`; server-side distance/touch validation for offline gold pile)
- `src/ServerScriptService/Server/Adapters/LobbyWhiteboxAdapter.luau` (expose `OfflineGoldPileAnchor` per plot, falling back to front-right grass beside Pen Upgrade board per `docs/references/offline_gold_dumbbell_spot.jpg`)
- `src/StarterPlayer/StarterPlayerScripts/Client/IdleHudController.client.luau` (remove `Offline_Modal` popup; show toast/VFX on offline gold dumbbell claim; show `Sell` button on carry bar when bag is full)
- `src/StarterPlayer/StarterPlayerScripts/Client/PenWorldController.client.luau` (render stacked `OfflineGoldDumbbell` pile from `OfflineGoldPileRules.computePile`, overhead label, and touch/proximity trigger sending `ClaimOfflineGold` + coin/burst VFX/SFX)
- `src/StarterPlayer/StarterPlayerScripts/Client/UI/PenModalView.luau` & `PenRosterController.client.luau` (add Lock toggle, Sell button, and Batch Sell popup on `Cages` tab)
- `tests/unit/IdleSessionDomain.spec.luau`, `tests/unit/DataConfig.spec.luau`

### Out of Scope (Do NOT touch)
- Pure rule definitions already delivered by `TASK-224` (`DismantleRules`, `OfflineGoldPileRules`).
- Workout / Boss cutscene systems (`TASK-225`, `TASK-228`).

## 3. Specification & Edge Cases
1. **Offline Gold Pile (A — One-Touch Full Claim)**:
   - On join, `IdleSessionDomain.onJoin` computes offline earnings and adds them to `profile.pendingOfflineGold` (capped safely via `BigNumberRules`, never overwriting uncollected prior offline gold if the player leaves and rejoins before collecting).
   - Remove `Offline_Modal` auto-open from `IdleHudController`.
   - When `pendingOfflineGold > 0`, `PenWorldController` renders the stacked gold dumbbells (`OfflineGoldPileRules.computePile`) at the plot's front-right grass anchor (`OfflineGoldPileAnchor`, `docs/references/offline_gold_dumbbell_spot.jpg`).
   - Touching / entering the pickup radius fires `ClaimOfflineGold` (debounced); server validates player owns the plot and is within valid range of their plot's offline pile anchor, grants full `pendingOfflineGold` atomically, resets `pendingOfflineGold = 0`, and pushes updated state; client plays absorption VFX + gold SFX + toast (`Offline.Dumbbell.ToastClaimed`).
2. **Cage Selling & Lock**:
   - `Cages` tab inspector shows Lock button (`SetCageLocked`), `Place in Gym` button, and `Sell (+XG)` button (`SellCages`).
   - `Cages` tab bag header includes `Batch Sell` button (`SellCagesByGrade`, grades 1..4, skipping locked cages).
   - Carry bar shows a `Sell (+XG)` action (`SellCarriedCage`) when carrying a cage and bag is full (`#cageInventory >= cageInventoryMaxSlots`), or always as a safe fallback option.
   - Server validates finite payload, UID ownership, lock state, and rate limits.

## 4. Acceptance Criteria
- [ ] Unit tests cover `pendingOfflineGold` accumulation across multiple joins, atomic claim, and single/batch/locked/carried cage sell.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0.
