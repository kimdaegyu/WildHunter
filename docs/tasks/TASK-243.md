# TASK-243: Compact Bottom-Left Loot & Beast Drop Slide Toast Stack (`LootToastRules` + `LootToastStack`)

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High`
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (1153/1153 tests, verify.ps1 exit 0)
- **Pillar**: HackAndSlash
- **Depends On**: `TASK-237`, `TASK-238`

## 1. Goal (1-2 sentences)
Build a non-intrusive bottom-left slide-in drop toast stack (inspired by `SampleUI.mp4` `00:28`) anchored cleanly above the bottom-left currency readout so equipment drops, captured cages, and tamed beasts deliver crisp grade-colored visual dopamine without blocking center-screen combat or lobby movement.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/LootToastRules.luau` (new 100% pure-Luau queue/TTL/dedup/grade-priority rules)
- `src/StarterPlayer/StarterPlayerScripts/Client/UI/Components/LootToastStack.luau` (new thin Roblox component)
- `src/StarterPlayer/StarterPlayerScripts/Client/IdleHudController.client.luau` (mount `LootToastStack` above bottom-left stats and push toasts on newly tamed beasts / cage acquisitions)
- `src/StarterPlayer/StarterPlayerScripts/Client/EquipmentHudController.client.luau` (push toast on newly acquired equipment items detected in `EquipmentStateSync` diff or craft result)
- `tests/unit/LootToastRules.spec.luau` (new Lune unit test spec)

### Out of Scope (Do NOT touch)
- Existing offline gold coin flight / rolling counter in `IdleHudController`
- Existing full-screen Cage Hatch cutscene (`CageHatchCutsceneDriver`) or Boss Clear banner
- Server Remote schemas (detect new items/beasts/cages purely from existing `EquipmentStateSync` / `IdleStateSync` diffs or existing `crafted` payload — zero server changes required!)
- `ResponsiveUiRules.luau` Bottom-Right touch zone (`Y >= 0.66` on right side)

## 3. Reference (Optional — KDS Reuse)
- From `docs/kds-index.md`: `src\ReplicatedStorage\Shared\NotificationRules.luau` (optional inspiration only — write clean pure `LootToastRules` tailored to WildHunter).

## 4. Specification & Data Contracts

### 4.1 Pure `LootToastRules.luau`
100% pure Luau (NO Roblox globals).
```luau
export type ToastKind = "Equipment" | "Beast" | "Cage" | "Reward"

export type ToastInput = {
	kind: ToastKind,
	title: string,
	subtitle: string?,
	gradeId: number,
	iconKind: "Equip" | "Monster" | "Hud",
	iconId: number,
}

export type ActiveToast = {
	id: number,
	kind: ToastKind,
	title: string,
	subtitle: string,
	gradeId: number,
	iconKind: "Equip" | "Monster" | "Hud",
	iconId: number,
	createdAt: number,
	expiresAt: number,
}

export type ToastQueueState = {
	nextId: number,
	items: { ActiveToast },
}

LootToastRules.DEFAULT_MAX_VISIBLE = 3
LootToastRules.REDUCED_VFX_MAX_VISIBLE = 2
LootToastRules.DEFAULT_TTL_SEC = 3.2
LootToastRules.HIGH_GRADE_TTL_SEC = 4.2 -- Grade 4 (Legendary) & Grade 5 (Mythic)

function LootToastRules.createState(): ToastQueueState
function LootToastRules.push(
	state: ToastQueueState,
	input: ToastInput,
	nowSec: number,
	reducedVfx: boolean?
): ActiveToast?
function LootToastRules.step(state: ToastQueueState, nowSec: number): { number } -- returns expired toast IDs removed
function LootToastRules.clear(state: ToastQueueState): ()
```
- **Rules & Edge Cases**:
  1. Reject empty `title` or non-finite `nowSec` (return `nil`).
  2. Clamp `gradeId` to `1..5` (integer); Grade `>= 4` uses `HIGH_GRADE_TTL_SEC` (`4.2s`), others `DEFAULT_TTL_SEC` (`3.2s`).
  3. Cap visible items at `maxVisible` (`3`, or `2` when `reducedVfx == true`). When full, evict the **lowest-grade oldest** item first (never evict a newly pushed Mythic/Legendary drop for a Common drop; if all existing items have higher grade than the incoming low-grade item, evict the oldest existing item only if incoming `gradeId >= minExistingGrade`, else drop incoming gracefully and return `nil`).
  4. `step(state, nowSec)` removes all items with `nowSec >= item.expiresAt` and returns their IDs; handles non-finite `nowSec` safely (no-op returning `{}`).

### 4.2 Client Component `LootToastStack.luau`
- Anchored bottom-left right above the bottom-left stats cluster (`AnchorPoint = Vector2.new(0, 1)`, `Position = UDim2.new(0, 24, 1, -214)` on PC; on Mobile `Touch`, shifts cleanly to `X = 236` matching `ResponsiveUiRules.LOBBY_HUD.touchStatsMarginX` so it NEVER touches the left thumbstick!).
- `Active = false` on all frames (100% click/touch passthrough!).
- Each card (`310 × 68` design px):
  - Dark translucent slate glass (`#0F172A`, `BackgroundTransparency = 0.14`, corner `12px`) + crisp **grade-colored `UIStroke`** (`2.5px` from `UIThemeTokens.getGradeStyle(gradeId).borderHex`) + subtle left grade accent bar (`5px`).
  - Left `52×52` icon slot using `EquipIconUtil` / `MonsterIconUtil` / `HudIconUtil` according to `iconKind`.
  - Right text stack: Top row = `title` (bold display font, white + dark stroke) + compact grade tint; Bottom row = `subtitle` (muted or gold stat summary, e.g. `+1.2K/s`, `Lv.14`).
  - **Slide-In Animation**: Enters from `X = -48` -> `0` (`0.22s`, `EasingStyle.Back, Out`) + fades/slides out on expiry (`0.18s`, `Quad, In`). Respects `ReducedVfx` (simple fade).
  - Hides cleanly while `FullSafeModalOpen == true` (or keeps visible cleanly without blocking).
- **Wiring (Diff-Based, Zero Initial Spam)**:
  - In `EquipmentHudController` & `IdleHudController`, seed known UID sets on the **first** snapshot without pushing toasts (never spam toasts on join/reconnect!).
  - On subsequent snapshots, push a toast for each newly appearing weapon/armor/accessory UID, newly added `cageInventory` UID, or newly added `inventoryMonsters` / `deployedMonsters` UID (cap burst per sync to `3` highest-grade items).

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `tests/unit/LootToastRules.spec.luau` verifies FIFO insertion, grade-aware eviction cap (`3` normal / `2` reducedVfx), TTL expiry (`3.2s` vs `4.2s` for Grade 4–5), empty title / NaN `nowSec` rejection, and `clear()`.
- [ ] Zero Roblox engine globals inside `LootToastRules.luau`.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + `lune`).

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-243.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope. Do NOT update docs/HANDOFF.md.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter LootToast -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-243.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
