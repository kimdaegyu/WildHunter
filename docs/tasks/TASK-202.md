# TASK-202: Dual Monetization — Step-Up EXP Pass (3..599 R$) & 30-Day Personal Monthly Boost (299 R$)

- **Owner**: Antigravity (`Gemini Neon`)
- **Recommended Model**: Antigravity `Gemini Neon` *(Robux `MarketplaceService.ProcessReceipt` idempotency, DataStore persistence, and security validation)*
- **Fallback Escalation**: Already assigned to Antigravity (`Gemini Neon`).
- **Status**: DONE (1073/1073 tests passing)
- **Pillar**: Infra | Idle | HackAndSlash

## 1. Goal (1-2 sentences)
Build the pure monetization rules (`MonetizationRules.luau`) and authoritative Roblox `MarketplaceService` server adapter (`MonetizationAdapter.luau`) supporting the 5-tier Permanent Step-Up EXP Gamepass (`3 -> 19 -> 79 -> 249 -> 599 R$`, `2x..32x`) and the 30-Day Personal Monthly Boost DevProduct (`299 R$`, `2x EXP` + `2x` Elite/Boss gear & material drops, wall-clock 30-day stackable renewal).

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Config/MonetizationConfig.luau` *(new: placeholder/tunable Gamepass & DevProduct IDs + prices/tiers)*
- `src/ReplicatedStorage/Shared/Rules/MonetizationRules.luau` *(new 100% pure module)*
- `src/ServerScriptService/Server/Adapters/MonetizationAdapter.luau` *(new thin `MarketplaceService` adapter)*
- `src/ServerScriptService/Server/ServerMain.server.luau` *(boot `MonetizationAdapter`)*
- `tests/unit/MonetizationRules.spec.luau` *(new comprehensive unit test)*

### Out of Scope (Do NOT touch)
- Do NOT implement client HUD buttons in this ticket (handled in `TASK-203`, which reads replicated `ExpPassTier` and `MonthlyBoostExpiresAt` attributes and calls the purchase RemoteEvent).
- Do NOT alter combat or drop formulas outside `MonetizationRules` helpers (already wired in `TASK-201`).

## 3. Reference (KDS Reuse)
- From `docs/kds-index.md`:
  - `D:\KDefenceSimulator\src\ReplicatedStorage\Shared\ReceiptLedger.luau` (bounded idempotent receipt ledger preventing duplicate/lost `ProcessReceipt` grants)
  - `D:\KDefenceSimulator\src\ServerScriptService\Services\ReceiptService.luau` (safe `MarketplaceService.ProcessReceipt` retry/commit pattern with `DocumentService`)

## 4. Specification & Data Contracts
1. **Pure `MonetizationRules.luau`**:
   ```luau
   export type StepUpTier = {
       tier: number,          -- 1..5
       totalMult: number,     -- 2, 4, 8, 16, 32
       priceRobux: number,    -- 3, 19, 79, 249, 599
       gamePassId: number,    -- 0 when placeholder
   }

   function MonetizationRules.getStepUpTiers(): { StepUpTier }
   function MonetizationRules.getNextStepUpTier(currentTier: number): StepUpTier?
   function MonetizationRules.getStepUpMultiplier(currentTier: number): number
   function MonetizationRules.isMonthlyBoostActive(expiresAt: number, nowSec: number): boolean
   function MonetizationRules.getMonthlyBoostRemainingDays(expiresAt: number, nowSec: number): number
   function MonetizationRules.extendMonthlyBoost(currentExpiresAt: number, nowSec: number, durationDays: number?): number
   function MonetizationRules.getTotalExpMultiplier(expPassTier: number, monthlyExpiresAt: number, nowSec: number): number
   function MonetizationRules.getEliteBossDropMultiplier(monthlyExpiresAt: number, nowSec: number): number
   function MonetizationRules.recordReceiptIdempotent(ledger: { [string]: number }, purchaseId: string, nowSec: number, maxEntries: number?): (boolean, { [string]: number })
   ```
   - **Step-Up Tiers**:
     - Tier 1: `2x` (`3 R$`)
     - Tier 2: `4x` (`19 R$`)
     - Tier 3: `8x` (`79 R$`)
     - Tier 4: `16x` (`249 R$`)
     - Tier 5: `32x` (`599 R$`)
   - **Monthly Boost (`299 R$`, Personal DevProduct)**:
     - Wall-clock 30 days (`30 * 86400 = 2,592,000s`).
     - `extendMonthlyBoost`: `math.max(nowSec, currentExpiresAt) + 30 * 86400` (repurchasing while active stacks `+30 days`).
     - `getTotalExpMultiplier`: `2^clamp(expPassTier, 0, 5) * (isMonthlyBoostActive and 2 or 1)` (`1x .. 64x`).
     - `getEliteBossDropMultiplier`: `2` while active, `1` otherwise (never affects Capture Cage count).
   - **Idempotent Receipt Ledger**: Rejects duplicate `purchaseId`, prunes oldest entries past `maxEntries` (default `100`) to keep DataStore payload bounded.
2. **Server `MonetizationAdapter.luau`**:
   - On `PlayerAdded` (after `PlayerStore` opens profile): check `MarketplaceService:UserOwnsGamePassAsync` inside `pcall` for configured `gamePassId > 0`, reconcile `profile.expPassTier = math.max(profile.expPassTier, highestOwnedTier)`, and sync `ExpPassTier` + `MonthlyBoostExpiresAt` player attributes.
   - `PromptGamePassPurchaseFinished`: verify `wasPurchased == true` and matching tier, enforce sequential Step-Up (`requestedTier == profile.expPassTier + 1` or reconcile highest owned), grant immediately & persist.
   - `MarketplaceService.ProcessReceipt`: validate player session loaded, check `recordReceiptIdempotent`, extend `monthlyBoostExpiresAt`, force save (`DocumentService` flush) BEFORE returning `Enum.ProductPurchaseDecision.PurchaseGranted` (return `NotProcessedYet` on transient save failure so Roblox retries safely).
   - Rate-limit client purchase-prompt RemoteEvent (`RequestGate` `1.0s`), validate finite/string payload, gracefully return `"ProductNotConfigured"` when placeholder ID is `0`.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/MonetizationRules.spec.luau` verifies all 5 Step-Up tiers, sequential `getNextStepUpTier`, `1x..64x` multiplicative stacking, 30-day renewal stacking & expiration boundaries, `D-XX` remaining days, duplicate `purchaseId` rejection, and ledger cap pruning.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content check + all `lune` tests).
- [x] Zero Roblox engine globals inside `Shared/Rules/MonetizationRules.luau`.

## 6. Handoff Prompt (Copy & Paste)
> Executed directly in **Antigravity (`Gemini Neon`)**
```text
Implement docs/tasks/TASK-202.md directly in Antigravity (Gemini Neon), referencing ReceiptLedger/ReceiptService from D:\KDefenceSimulator as listed in docs/kds-index.md.
Verify with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then update Status in docs/tasks/TASK-202.md to DONE.
```
