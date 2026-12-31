# TASK-268: Companion Grade Visual Differentiation (Graded Workout Gear, Pumping Heat VFX, 0.40–0.75 Scale & Graded `+Gold/s` Border)

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High` *(pure-Luau visual spec rules, Excel scale table sync, client workout prop skinning, pumping VFX, and BillboardGui border styling)*
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (CompanionGradeVisual 7/7, full verification 1268/1268 across 127 files, exit 0)
- **Pillar**: Idle

## 1. Goal (1-2 sentences)
Make tamed Gymnimals' 1–5 Grade (`Common` → `Mythic`) immediately recognizable inside the 1F Gym by combining Direction 1 (**grade-skinned workout equipment + body pumping heat/steam VFX**) and Direction 3 (**wider `0.40–0.75` scale curve + grade-colored border frame on the overhead `+Gold/s` display**).

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Table/GradeDataSheet.xlsx` *(update `PenBossScale` column to `0.40, 0.48, 0.56, 0.65, 0.75`, then run `scripts/sync-content.ps1 -TablesOnly`)*
- `src/ReplicatedStorage/Shared/Rules/CompanionGradeVisualRules.luau` *(new pure-Luau module)*
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/VfxManager.luau` *(add `attachCompanionGradeAura` / `detachCompanionGradeAura`)*
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/PenWorkoutDriver.luau` *(apply grade equipment skin to held `DualDumbbell`, `Barbell`, `Kettlebell`)*
- `src/StarterPlayer/StarterPlayerScripts/Client/PenWorldController.client.luau` *(attach/cleanup companion grade pumping aura + apply grade-colored border/frame to `+Gold/s` overhead label)*
- `tests/unit/CompanionGradeVisualRules.spec.luau` *(new Lune unit test)*
- `tests/unit/BossScaleRules.spec.luau` *(verify monotonic `0.40..0.75` scale curve)*

### Out of Scope (Do NOT touch)
- `PenWorkoutRules.luau` station layout, yellow-track routing, or pull-up kinematics (`TASK-267`)
- `PenWorkoutAdapter.luau` server reservation logic (`TASK-267`)
- `PenFence_Lv11..15` Studio prefabs or `PullUpBar` 3D model (`TASK-269`)
- Never hand-edit generated `.txt` table files directly (`GradeDataSheet.txt`); edit `GradeDataSheet.xlsx` and run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`.
- Do NOT use Roblox `Highlight` instances on companions (Roblox has a global 31-Highlight cap across all players' pens); use particles + prop materials + overhead border instead.

## 3. Reference (Optional — KDS Reuse)
- Existing 5-grade color palette in `src/ReplicatedStorage/Shared/Config/UIThemeTokens.luau` and `src/ReplicatedStorage/Shared/Table/GradeDataSheet.txt`:
  - `1 Common`: `#B8C0CC`
  - `2 Rare`: `#3B82F6`
  - `3 Epic`: `#A855F7`
  - `4 Legendary`: `#F59E0B`
  - `5 Mythic`: `#EF4444`
- Existing aura attachment pattern in `VfxManager.attachCageAura` / `VfxManager.setCharacterAura`.

## 4. Specification & Data Contracts

### A. Grade Scale Table (`GradeDataSheet.xlsx`)
Update `PenBossScale` strictly to:
- Grade `1` (Common): `0.4`
- Grade `2` (Rare): `0.48`
- Grade `3` (Epic): `0.56`
- Grade `4` (Legendary): `0.65`
- Grade `5` (Mythic): `0.75`
Run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` to regenerate `GradeDataSheet.txt`.

### B. Pure Visual Spec Module (`src/ReplicatedStorage/Shared/Rules/CompanionGradeVisualRules.luau`)
100% pure Luau (`--!strict`, zero Roblox engine globals):
```luau
export type RgbColor = { r: number, g: number, b: number }

export type EquipmentSkinSpec = {
	gradeId: number,
	handleColor: RgbColor,
	plateColor: RgbColor,
	accentColor: RgbColor,
	handleMaterial: string, -- "Metal" | "Slate"
	plateMaterial: string,  -- "Slate" | "Metal" | "Foil"
	accentMaterial: string, -- "Metal" | "Neon"
	hasAccentGlow: boolean,
	plateScaleBonus: number, -- 1.00 .. 1.14 (higher grades look heavier)
}

export type PumpingAuraSpec = {
	gradeId: number,
	enabled: boolean,
	steamRate: number,
	sparkRate: number,
	primaryColor: RgbColor,
	accentColor: RgbColor,
	lightEmission: number,
	sizeScale: number,
}

export type OverheadBorderSpec = {
	gradeId: number,
	strokeColor: RgbColor,
	strokeThickness: number,
	bgColor: RgbColor,
	bgTransparency: number,
	cornerRadiusScale: number,
}

function CompanionGradeVisualRules.sanitizeGradeId(gradeId: any): number
function CompanionGradeVisualRules.getEquipmentSkin(gradeId: any): EquipmentSkinSpec
function CompanionGradeVisualRules.getPumpingAura(gradeId: any, reducedVfx: boolean?): PumpingAuraSpec
function CompanionGradeVisualRules.getOverheadBorder(gradeId: any): OverheadBorderSpec
```
- **5-Grade Progression Rules**:
  1. `1 Common`:
     - Equipment: matte iron slate (`handleColor = (92, 98, 110)`, `plateColor = (74, 80, 92)`, `plateMaterial = "Slate"`, `hasAccentGlow = false`, `plateScaleBonus = 1.00`).
     - Pumping Aura: `enabled = false` (`steamRate = 0`, `sparkRate = 0`).
     - Overhead Border: subtle cool silver border (`#B8C0CC`, `strokeThickness = 2.0`, `bgTransparency = 0.42`).
  2. `2 Rare`:
     - Equipment: bright chrome handle (`(185, 200, 220)`) + blue bumper plates (`#3B82F6`, `Metal`, `hasAccentGlow = false`, `plateScaleBonus = 1.03`).
     - Pumping Aura: `enabled = true`, subtle cool-blue sweat/heat mist (`steamRate = 3`, `sparkRate = 0`).
     - Overhead Border: `#3B82F6`, `strokeThickness = 2.5`.
  3. `3 Epic`:
     - Equipment: forged dark-iron handle (`(58, 64, 78)`) + violet olympic plates (`#A855F7`, `Metal`, `accentMaterial = "Neon"`, `hasAccentGlow = true`, `plateScaleBonus = 1.06`).
     - Pumping Aura: `enabled = true`, violet pumping steam + light sparks (`steamRate = 6`, `sparkRate = 2`).
     - Overhead Border: `#A855F7`, `strokeThickness = 3.0`.
  4. `4 Legendary`:
     - Equipment: brushed champion-gold plates & handle (`#F59E0B` / `(235, 190, 75)`, `Metal`, warm gold accent glow, `plateScaleBonus = 1.10`).
     - Pumping Aura: `enabled = true`, golden rising heat steam + golden sparks (`steamRate = 9`, `sparkRate = 5`).
     - Overhead Border: `#F59E0B`, `strokeThickness = 3.5`.
  5. `5 Mythic`:
     - Equipment: obsidian-gold frame (`(32, 26, 36)` plates + `(240, 195, 80)` trim + `#EF4444` crimson neon core, `plateScaleBonus = 1.14`).
     - Pumping Aura: `enabled = true`, intense crimson-gold pumping steam + rising embers (`steamRate = 13`, `sparkRate = 8`, `sizeScale = 1.25`).
     - Overhead Border: `#EF4444`, `strokeThickness = 4.0`, dark crimson-tinted pill background.
- **Edge cases**:
  - `sanitizeGradeId(nil / NaN / Inf / -1 / 0 / 99 / "3")` clamps cleanly into `1..5` (default `1`).
  - When `reducedVfx == true`: `steamRate` scales to `math.floor(rate * 0.35 + 0.5)` (min 1 if originally > 0) and `sparkRate` drops to `0` for Grade <= 3 and `math.max(1, math.floor(rate * 0.35))` for Grade 4–5.

### C. Equipment Skin Application (`PenWorkoutDriver.luau`)
- Add helper `applyGradeEquipmentSkin(prop: Model, gradeId: number)` using `CompanionGradeVisualRules.getEquipmentSkin(gradeId)`.
- Apply **only to the monster's held workout props** (`DualDumbbell`, `Barbell`, `Kettlebell` inside `Gym.animate` when `part:GetAttribute("GradeId")` is read), leaving stationary ground props neutral so any grade monster picking them up transforms them into its grade-tier gear!
- Classify parts cleanly by name/geometry:
  - Name containing `"Handle"`, `"Bar"`, `"Grip"`, `"Shaft"` -> `handleColor` / `handleMaterial`.
  - Name containing `"Accent"`, `"Core"`, `"Ring"`, `"Trim"`, `"Band"` -> `accentColor` / `accentMaterial`.
  - Other parts (plates, bells, weights) -> `plateColor` / `plateMaterial`.
  - If `skin.hasAccentGlow` is true and no explicit accent part exists, add a thin subtle `SelectionBox`-free accent ring part or light `PointLight`? **No PointLight** (keep per-plot light budget clean!); instead tint the smallest collar/cap part or attach a thin non-colliding `Neon` band part around the handle center.
  - Multiply held prop scale gently by `skin.plateScaleBonus`.

### D. Pumping Heat Aura VFX (`VfxManager.luau` + `PenWorldController.client.luau`)
- Add `VfxManager.attachCompanionGradeAura(visual: Model, gradeId: number): () -> ()` and `VfxManager.detachCompanionGradeAura(visual: Model)`:
  - Uses `CompanionGradeVisualRules.getPumpingAura(gradeId, ClientSettingsStore.get().reducedVfx)`.
  - If `not spec.enabled`, detaches any existing aura and returns a no-op cleanup.
  - Hosts emitters on the visual's torso/root (`UpperTorso`, `PrimaryPart`, or first `BasePart`) via an `Attachment` (`CompanionGradeAuraAttachment`) positioned at mid-upper torso height so steam rises naturally off the shoulders/chest.
  - Spawns:
    1. `PumpingSteam` `ParticleEmitter`: soft rising heat/steam puffs (`EmissionDirection = Top`, `Speed = 1.2..2.8`, `Lifetime = 0.7..1.2`, `Transparency` 0.45 → 1, `Rate = spec.steamRate`).
    2. `PumpingSparks` `ParticleEmitter` (when `spec.sparkRate > 0`): crisp small upward embers/sparks (`LightEmission = 0.9`, `Rate = spec.sparkRate`).
  - Automatically responds to `VfxManager.refreshSettings()` (when player toggles `reducedVfx`) and cleans up automatically on `visual.Destroying` or explicit `detachCompanionGradeAura(visual)`.
- In `PenWorldController.client.luau`:
  - Call `VfxManager.attachCompanionGradeAura(visual, part:GetAttribute("GradeId") or 1)` in `refreshCompanionVisual` (for `companion.isBoss` and non-boss companions alike) and re-apply when `GradeId` attribute changes; call `VfxManager.detachCompanionGradeAura(visual)` inside `clearCompanionVisual`.
  - Disable companion aura emitters when the plot is outside `CULL_DISTANCE` (optional lightweight distance gate or rely on `refreshSettings`).

### E. Graded `+Gold/s` Overhead Border (`PenWorldController.client.luau`)
- Update `styleCompanionOverhead(part: BasePart)`:
  - Read `part:GetAttribute("GradeId")` and resolve `borderSpec = CompanionGradeVisualRules.getOverheadBorder(gradeId)`.
  - Wrap `IncomeLabel` inside a clean pill container `GradeFrame` (`Frame`, `Size = UDim2.fromScale(0.96, 0.86)`, `AnchorPoint = Vector2.new(0.5, 0.5)`, `Position = UDim2.fromScale(0.5, 0.5)`) inside `Nameplate` (`BillboardGui`, keeping existing stud-based `UDim2.fromScale` size — NEVER pixel offset!).
  - Attach `UICorner` (`CornerRadius = UDim.new(borderSpec.cornerRadiusScale, 0)`) and `UIStroke` (`Color = borderSpec.strokeColor`, `Thickness = borderSpec.strokeThickness`, `ApplyStrokeMode = Enum.ApplyStrokeMode.Border`, `Transparency = 0.05`) + subtle inner `UIPadding` so `+Gold/s` sits crisply inside the grade-colored border frame.
  - Keep `IncomeLabel` text formatted via `LocalizationKeys.Hud_GoldPerSec` + `BigNumberRules.format(amount)` with `"Gold"` gradient text so Gold readability stays high against the dark semi-transparent badge background.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `GradeDataSheet.txt` reflects `PenBossScale` = `0.4, 0.48, 0.56, 0.65, 0.75` synced from `GradeDataSheet.xlsx`.
- [ ] `tests/unit/CompanionGradeVisualRules.spec.luau` covers all 5 grades (equipment skins, pumping aura normal + `reducedVfx`, overhead borders), clamping/NaN/Inf/invalid inputs, and pure-Luau check (zero Roblox globals).
- [ ] `tests/unit/BossScaleRules.spec.luau` passes with the updated `0.40..0.75` grade scale table.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content check + all `lune` tests).

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-268.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope. Do NOT hand-edit GradeDataSheet.txt directly; update GradeDataSheet.xlsx and run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`. Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter CompanionGradeVisual -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-268.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
