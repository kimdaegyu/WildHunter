# TASK-251: Studio-Only Boss Debug Telegraph Overlay & Timing HUD (Live Forced Off)

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High` *(well-scoped pure rules, cheat panel entry, localization, and isolated client debug overlay reusing proven legacy ground-telegraph geometry from git `f5f6487`)*
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (verify.ps1 exit 0; 1188/1188 tests, 125 files)
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Restore the proven ground telegraph shape renderer (from git commit `f5f6487`) as an isolated **Studio-only debug overlay** (`BossDebugTelegraphOverlay`) toggled from the F7 Cheat Panel so developers can inspect exact 1:1 server hitbox footprints, cast countdown progress, lock state, active hit flash, and animation-vs-server timing readouts during boss tuning. **Live servers (`not RunService:IsStudio()`) MUST keep this overlay 100% disabled with zero instances and zero per-frame work.**

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/CheatRules.luau` *(add `"BossDebugTelegraph"` to `CheatId` / `catalog()` + `BossDebugTelegraphSpec` + `parseBossDebugTelegraph`)*
- `src/ReplicatedStorage/Shared/Rules/TelegraphVisualRules.luau` *(add pure debug overlay state/color/label helpers: `resolveDebugTelegraphState`, `formatDebugTelegraphLine` — zero Roblox globals)*
- `src/ServerScriptService/Server/Adapters/CheatRuntimeAdapter.luau` *(handle `"BossDebugTelegraph"` in Studio only: set Player attributes `CheatBossDebugTelegraph` and `CheatBossDebugTiming`, clear on `PlayerRemoving`, add rate limit action entry)*
- `src/StarterPlayer/StarterPlayerScripts/Client/CheatController.client.luau` *(map `"DebugTelegraphSet"` result code to localized status message)*
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/BossDebugTelegraphOverlay.luau` *(new Studio-only client debug renderer reusing legacy ground-shape geometry from `f5f6487` + compact ResponsiveCanvas timing readout)*
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/BossTelegraphController.luau` *(minimal 5-point delegation hook into `BossDebugTelegraphOverlay`: `init`, `syncStage`, `removeStage`, `step`, `clearAll`/`destroy` — guarded by `RunService:IsStudio()`)*
- `src/localization/WildHunter.csv` *(add EN+KO keys for `Cheat.DebugTelegraph.*` and `Cheat.Result.DebugTelegraphSet`, then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly`)*
- `tests/unit/CheatRules.spec.luau` *(test `BossDebugTelegraph` catalog entry & `parseBossDebugTelegraph` happy/edge cases)*
- `tests/unit/TelegraphVisualRules.spec.luau` *(test `resolveDebugTelegraphState` and `formatDebugTelegraphLine`)*

### Out of Scope (Do NOT touch)
- Do NOT modify any server combat rules, timings, or hitboxes (`BossCombatFSM.luau`, `BossMultiStageRules.luau`, `BossPatternStageRules.luau`, `BossPoseRules.luau`, `DungeonRuntimeDomain.luau`, `DungeonRuntimeAdapter.luau`, `BossPatternDataSheet.xlsx`).
- Do NOT modify or remove existing 3D diegetic VFX in `BossTelegraphController.luau` (`LimbFlashOnly`, `ChargeFissure`, `FissurePillar`, `BossDashTrail`, etc. — those belong to `TASK-253`).
- Do NOT hand-edit generated files (`WildHunter.rojo.csv`, `LocalizationKeys.luau`, `*.txt`).

## 3. Reference (Git Reuse — Low Implementation Cost)
- Run `git show f5f6487:src/StarterPlayer/StarterPlayerScripts/Client/Systems/BossTelegraphController.luau` to reuse the already-proven ground shape geometry helpers (`sectorPiece`, `rectPiece`, `buildPieces`, `outline`, `createFill`, `layoutFill`, `placeBar`, `createLeadingEdges`, `layoutLeadingEdges`, `surfaceY`, `fillProgress`, `ExpandingJumpRing` ring arc) and existing `ReplicatedStorage.Core.TelegraphVfxAssets` meshes/textures (`Disc`, `Donut`, `Cone`, `FillGridNoise`, `DiscRadial`, `DonutRing`).
- Keep `BossDebugTelegraphOverlay.luau` **lean and focused**: do NOT port Layer 4 burst pools, aftermaths, blind overlays, chill auras, clone interpolation, or sound cues — ONLY ground hitbox footprint + rim + countdown fill + active-hit flash + compact Studio timing HUD.

## 4. Specification & Data Contracts

### 4.1 Pure Cheat Rules (`CheatRules.luau`)
```luau
export type CheatId =
	"ResetAccountData"
	| "ZeroDamage"
	| "SetGold"
	| "GrantBossCage"
	| "SetHunterLevel"
	| "DamageMult"
	| "BossDebugTelegraph"

export type BossDebugTelegraphSpec = {
	enabled: boolean,
	showTiming: boolean,
}

-- Param 1: enable ground overlay ("1"/"on"/"true" -> true, "0"/"off"/"false" -> false; default "" -> true)
-- Param 2: show timing readout ("1"/"on"/"true" -> true, "0"/"off"/"false" -> false; default "" -> true)
function CheatRules.parseBossDebugTelegraph(
	param1: unknown,
	param2: unknown
): (boolean, string?, BossDebugTelegraphSpec?)
```
- Add `"BossDebugTelegraph"` to `CheatRules.catalog()` with `param1Default = "1"`, `param2Default = "1"`, and keys:
  - `Cheat.DebugTelegraph.Name` / `Cheat.DebugTelegraph.Desc` / `Cheat.DebugTelegraph.P1` / `Cheat.DebugTelegraph.P2`
  - Result key: `Cheat.Result.DebugTelegraphSet` (e.g., EN: `Debug telegraphs: {enabled} / timing HUD: {timing} (1 = on)` · KO: `디버그 장판: {enabled} / 타이밍 HUD: {timing} (1 = 켜짐)`).
- Reject non-string/non-number, `NaN`/`Inf`, length > `MAX_PARAM_LENGTH`, or unknown tokens with `false, "InvalidParam", nil`.

### 4.2 Pure Debug Visual State & Timing Formatter (`TelegraphVisualRules.luau`)
```luau
export type DebugTelegraphPhase = "Pending" | "Aiming" | "Locked" | "ActiveHit" | "Expired"

export type DebugTelegraphStyle = {
	phase: DebugTelegraphPhase,
	progress: number, -- clamped [0, 1] from start -> hitStart
	rimRgb: ColorRgb,
	fillRgb: ColorRgb,
	fillTransparency: number,
	rimTransparency: number,
}

export type DebugTimingInput = {
	patternCode: string,
	stageId: number,
	shape: string,
	radius: number?,
	innerRadius: number?,
	outerRadius: number?,
	length: number?,
	width: number?,
	halfAngleDeg: number?,
	elapsedFromStartSec: number,
	castDurationSec: number,
	hitWindowSec: number,
	phase: DebugTelegraphPhase,
	bossPhase: string?,
	bossAnimClip: string?,
	bossLastMarker: string?,
}

function TelegraphVisualRules.resolveDebugTelegraphState(
	now: number,
	startServerTime: number,
	hitStartServerTime: number,
	hitEndServerTime: number,
	isLocked: boolean,
	defenseTag: string?,
	isSafeArea: boolean?
): DebugTelegraphStyle

function TelegraphVisualRules.formatDebugTelegraphLine(input: DebugTimingInput): string
```
- **Color & Phase Contract**:
  1. `now < startServerTime` → `"Pending"`, `progress = 0`.
  2. `now > hitEndServerTime` → `"Expired"`, `progress = 1`.
  3. `now >= hitStartServerTime and now <= hitEndServerTime` → `"ActiveHit"`, `progress = 1`: high-contrast bright flash (`rimRgb = {255, 255, 255}`, `fillRgb = {0, 235, 255}` for normal / `{255, 64, 210}` for `Jump`, `fillTransparency = 0.25`, `rimTransparency = 0.05`) so the exact server hit frame is unmistakable.
  4. `startServerTime <= now < hitStartServerTime`:
     - `progress = clamp((now - startServerTime) / max(0.001, hitStartServerTime - startServerTime), 0, 1)`.
     - `isSafeArea == true`: green safe tint (`rimRgb = {64, 240, 140}`, `fillRgb = {40, 200, 110}`).
     - `defenseTag == "Jump"`: cyan/blue jump tint (`rimRgb = {70, 210, 255}`, `fillRgb = {40, 150, 235}`).
     - Otherwise: `isLocked == true` → `"Locked"` crimson (`rimRgb = {255, 55, 55}`, `fillRgb = {225, 35, 35}`); `isLocked == false` → `"Aiming"` amber (`rimRgb = {255, 190, 45}`, `fillRgb = {240, 140, 25}`).
     - `fillTransparency` ramps smoothly from `0.72` down to `0.38` via `progress` (non-finite inputs safely clamp to `0`).
- **Timing Line Format**: Compact single-line summary containing pattern code, stage id, shape + key dimensions, `cast` (`elapsed/castDur`), `hit` (`hitWindowSec`), phase, and optional `bossAnimClip` + `bossLastMarker` (never errors on nil/NaN fields).

### 4.3 Server Adapter (`CheatRuntimeAdapter.luau`)
- Add `BossDebugTelegraph = 0.15` to `RequestGate` actions.
- In `onCheatAction`, handle `def.id == "BossDebugTelegraph"`:
  - Re-validate with `CheatRules.parseBossDebugTelegraph(param1, param2)`.
  - Enforce `isAllowed(player)` (`RunService:IsStudio()`) as with all other cheats.
  - Set `player:SetAttribute("CheatBossDebugTelegraph", spec.enabled)` and `player:SetAttribute("CheatBossDebugTiming", spec.enabled and spec.showTiming)`.
  - Reply `{ cheatId = "BossDebugTelegraph", ok = true, code = "DebugTelegraphSet", enabled = if spec.enabled then 1 else 0, timing = if (spec.enabled and spec.showTiming) then 1 else 0 }`.
  - Clear attributes (`nil`) on `PlayerRemoving` / `stop()`.

### 4.4 Studio-Only Client Debug Overlay (`BossDebugTelegraphOverlay.luau` + `BossTelegraphController.luau`)
- **Hard Live Gate**: At top of `BossDebugTelegraphOverlay.luau`, `local IS_STUDIO = RunService:IsStudio()`. When `not IS_STUDIO`, every public function (`init`, `syncStage`, `removeStage`, `step`, `clearAll`, `destroy`) immediately returns without allocating folders, `ScreenGui`, connections, or parts.
- **Public API**:
  - `BossDebugTelegraphOverlay.init()` — watches `Players.LocalPlayer:GetAttributeChangedSignal("CheatBossDebugTelegraph")` and `"CheatBossDebugTiming"`; immediately calls `clearAll()` whenever toggled off.
  - `BossDebugTelegraphOverlay.syncStage(key: string, stageData: DebugStageSnapshot)` — creates or updates the debug footprint/rim/fill for `key` (supports `Circle`, `Cone`, `Rect`, `Line`, `Donut`, `Cross`, `Star`, `Pizza`, `ExpandingJumpRing`). When disabled (`CheatBossDebugTelegraph ~= true`), stores latest snapshot metadata lightly or skips creating any Workspace parts; when enabled, renders under `Workspace.WildHunterDebugTelegraphs` (`Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false`).
  - `BossDebugTelegraphOverlay.removeStage(key: string)` — destroys that stage's debug folder immediately.
  - `BossDebugTelegraphOverlay.step(now: number, bossModel: Model?)` — updates fill progress, active-hit flash, `ExpandingJumpRing` live radius, and refreshes the compact timing readout panel (using `ResponsiveCanvas` at Top-Left, `Y < 0.35`, strictly avoiding Bottom-Right `Y >= 0.66` and `BossCombatOverlay`).
  - `BossDebugTelegraphOverlay.clearAll()` / `BossDebugTelegraphOverlay.destroy()` — destroys all Workspace debug folders, HUD canvas, and disconnects all `RBXScriptConnection`s cleanly.
- **Minimal Hook in `BossTelegraphController.luau`**:
  - Forward live `records` stage state (`originX/Z`, `dirX/Z`, `floorY`, `geometry`, `startServerTime`, `hitStartServerTime`, `hitEndServerTime`, `locked`, `defenseTag`, `isSafeArea`, `ringStartR`, `ringSpeed`, `ringMaxR`, `patternCode`, `stageId`) to `BossDebugTelegraphOverlay` on create/update/remove/render/clear/destroy so debug overlays track the **exact same interpolated/locked coordinates** as the active telegraph records.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `tests/unit/CheatRules.spec.luau` verifies `"BossDebugTelegraph"` is present in `CheatRules.catalog()` / `find()`, tests `parseBossDebugTelegraph` valid inputs (`"1"/"0"`, `"on"/"off"`, `"true"/"false"`, `""` defaults), and rejects invalid/NaN/oversized inputs.
- [ ] `tests/unit/TelegraphVisualRules.spec.luau` verifies `resolveDebugTelegraphState` across `Pending`, `Aiming`, `Locked`, `ActiveHit`, `Expired`, `Jump`, `SafeArea`, and NaN/zero-duration edge cases, plus `formatDebugTelegraphLine` output with complete and partial inputs.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly` succeeds cleanly after editing `src/localization/WildHunter.csv`.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + Excel/Localization checks + all `lune` tests).
- [ ] Zero Roblox engine globals inside `Shared/Rules/`.

## 6. Handoff Prompt (Copy & Paste into Cursor)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-251.md and implement strictly within its Scope & Files and Data Contracts.
Inspect the legacy ground-telegraph geometry in git via `git show f5f6487:src/StarterPlayer/StarterPlayerScripts/Client/Systems/BossTelegraphController.luau` and reuse only the lean ground shape / rim / countdown-fill drawing helpers inside the new Studio-only BossDebugTelegraphOverlay.luau (guaranteed 100% no-op when not RunService:IsStudio()).
Do NOT modify anything listed under Out of Scope (no server combat rules/timings/FSM/Excel tables, no edits to existing 3D diegetic VFX). Do NOT hand-edit generated localization files; edit src/localization/WildHunter.csv and run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly`.
Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Cheat -SkipContentCheck` and `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Telegraph -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-251.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
