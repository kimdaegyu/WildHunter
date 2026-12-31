# TASK-273: Companion Grade Fitness Gear System (Wristbands & Powerlifting/Champion Belts Attached to Boss Bones)

- **Owner**: Antigravity (`Gemini Neon`)
- **Recommended Model**: Antigravity `Gemini Neon` *(cross-system `BossVisual` bone-attachment rigging, `PrefabRegistry` `GymGear` mirroring, pure geometry/grade gear rules, and client sync)*
- **Fallback Escalation**: Owned directly by Antigravity (`Gemini Neon`).
- **Status**: DONE (full verification 1268/1268 across 127 files, exit 0)
- **Pillar**: Idle

## 1. Goal (1-2 sentences)
Implement the end-to-end **Direction 2: Grade-Based Fitness Gear** attachment system for 1F Gym companions: `Common` wears nothing, `Rare` wears blue sports wristbands, `Epic` wears purple wristbands + purple powerlifting belt (`Hips`), `Legendary` wears gold wristbands + gold champion belt, and `Mythic` wears crimson-gold wristbands + sovereign champion belt — using `Bone` + `RigidConstraint` so gear follows every walk, workout, and pull-up animation with zero lag.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/CompanionGradeVisualRules.luau` *(add pure `GearSpec`, `getGearSpec`, and proportional wrist/belt sizing helpers)*
- `src/ServerScriptService/Server/Core/PrefabRegistry.luau` *(mirror `ServerStorage.Prefabs.GymGear` -> `ReplicatedStorage.Prefabs.GymGear` alongside `GymProps`)*
- `src/ReplicatedStorage/Core/BossVisual.luau` *(add `BossVisual.applyPenGear(model, gradeId)` with `ReplicatedStorage.Prefabs.GymGear` prefab hook + clean procedural fallback; invoke inside `BossVisual.applyPen`)*
- `src/StarterPlayer/StarterPlayerScripts/Client/PenWorldController.client.luau` *(re-apply `BossVisual.applyPenGear` when `GradeId` attribute changes)*
- `tests/unit/CompanionGradeVisualRules.spec.luau` *(verify 5-grade gear progression, colors, belt styles, sizing math, and pure-Luau check)*

### Out of Scope (Do NOT touch)
- High-craft Studio 3D prefabs under `ServerStorage.Prefabs.GymGear` (`TASK-274`, owned by Codex `GPT-6.3 Astra`)
- Per-species fit override table tuning in `MonsterDataSheet.xlsx` (`TASK-275`, owned by Cursor `Grok 4.7 High`)
- Pull-up animations (`TASK-270`/`TASK-272`) or Barbell mesh fixes

## 3. Reference (Optional — KDS Reuse)
- Mirrors the proven `Bone` + `Attachment` + `RigidConstraint` attachment pattern in `src/ReplicatedStorage/Core/BossVisual.luau` (`applyArena` tail attachment) and `GymProps` mirroring in `src/ServerScriptService/Server/Core/PrefabRegistry.luau`.

## 4. Specification & Data Contracts

### A. Pure Gear Rules (`CompanionGradeVisualRules.luau`)
```luau
export type BeltStyle = "None" | "Powerlifting" | "Champion"

export type GearSpec = {
	gradeId: number,
	hasWristbands: boolean,
	hasBelt: boolean,
	beltStyle: BeltStyle,
	wristbandPrefabName: string, -- "Wristband"
	beltPrefabName: string,      -- "" | "PowerliftingBelt" | "ChampionBelt"
	wristbandColor: RgbColor,
	wristbandStripeColor: RgbColor,
	beltStrapColor: RgbColor,
	beltBuckleColor: RgbColor,
	beltGemColor: RgbColor,
	hasMythicTrim: boolean,
}

function CompanionGradeVisualRules.getGearSpec(gradeId: any): GearSpec
function CompanionGradeVisualRules.computeWristbandSize(forearmLength: number): (number, number) -- (bandLength, bandDiameter)
function CompanionGradeVisualRules.computeBeltSize(hipToSpine: number, bodyWidth: number, bodyDepth: number): (number, number, number) -- (width, height, depth)
```
- **5-Grade Gear Table**:
  1. `1 Common`: `hasWristbands = false`, `hasBelt = false`, `beltStyle = "None"`.
  2. `2 Rare`: `hasWristbands = true` (**Blue `#3B82F6`** + white/ice-blue stripe), `hasBelt = false`, `beltStyle = "None"`.
  3. `3 Epic`: `hasWristbands = true` (**Purple `#A855F7`** + silver stripe), `hasBelt = true`, `beltStyle = "Powerlifting"` (`PowerliftingBelt`, purple leather strap + steel buckle + lilac trim).
  4. `4 Legendary`: `hasWristbands = true` (**Gold `#F59E0B`** + obsidian stripe), `hasBelt = true`, `beltStyle = "Champion"` (`ChampionBelt`, dark leather strap + brushed champion gold plate + amber gem).
  5. `5 Mythic`: `hasWristbands = true` (**Crimson `#EF4444`** + champion gold stripe), `hasBelt = true`, `beltStyle = "Champion"` (`ChampionBelt`, obsidian strap + champion gold plate + crimson `#EF4444` core gem, `hasMythicTrim = true`).

### B. `GymGear` Prefab Mirroring (`PrefabRegistry.luau`)
- In `PrefabRegistry.luau`, mirror `ServerStorage.Prefabs.GymGear` into `ReplicatedStorage.Prefabs.GymGear` using the exact same loop as `GymProps`.

### C. Bone-Attached Gear Loader (`BossVisual.luau`)
- `BossVisual.applyPenGear(model: Model, grade: number)`:
  1. Remove any existing `GymGradeGear` folder inside `model` (idempotent).
  2. Resolve `spec = CompanionGradeVisualRules.getGearSpec(grade)`. If neither `hasWristbands` nor `hasBelt`, return immediately.
  3. Create `Folder` named `"GymGradeGear"` under `model`.
  4. **Wristbands** (`mixamorig:LeftForeArm` → `LeftHand`, `mixamorig:RightForeArm` → `RightHand`):
     - Position at `foreArmPos:Lerp(handPos, 0.72)`, aligned with `(handPos - foreArmPos).Unit`.
     - Clone `ReplicatedStorage.Prefabs.GymGear.Wristband` if present (normalized 1×1×1 scale scaled to `(bandLength, bandDiameter, bandDiameter)` and recolored by `GearPartRole` / part name `"Strap"`/`"Stripe"`/`"Accent"`), else build clean multi-part procedural sports wristband (main cuff + 2 sporty trim stripes).
     - Rigidly bind every part to the forearm `Bone` via `Attachment` + `RigidConstraint` (`Anchored = false`, `Massless = true`, `CanCollide = false`, `CanTouch = false`, `CanQuery = false`, `CastShadow = false`).
  5. **Belt** (`mixamorig:Hips`, lifted 35% toward `mixamorig:Spine`):
     - Facing model forward (`-Z` / `pivot.LookVector`) so the buckle/champion plate sits cleanly centered on the front waist.
     - Clone `ReplicatedStorage.Prefabs.GymGear[spec.beltPrefabName]` if present (recolored by `"Strap"` / `"Buckle"` / `"SidePlate"` / `"Gem"` / `"Trim"`), else build clean multi-part procedural Powerlifting Belt (wide rear lumbar support + front metal buckle) or Champion Belt (obsidian/leather wrap + large central sculpted gold championship plate + left/right side medallions + center gem).
     - Rigidly bind every part to `mixamorig:Hips` via `Attachment` + `RigidConstraint`.
- Call `BossVisual.applyPenGear(model, grade)` inside `BossVisual.applyPen` right after `model:ScaleTo(...)`.

### D. Client Grade Update Hook (`PenWorldController.client.luau`)
- In `trackCompanion`, when `GradeId` changes on a companion token (`companion.isBoss and companion.visual ~= nil`), call `BossVisual.applyPenGear(visual, child:GetAttribute("GradeId") or 1)`.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `tests/unit/CompanionGradeVisualRules.spec.luau` verifies all 5 grades' gear flags, belt styles, colors, and wrist/belt proportion math + NaN/Inf safety.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content check + all `lune` tests).
- [ ] Zero Roblox engine globals in `CompanionGradeVisualRules.luau`.

## 6. Handoff Prompt (Copy & Paste)
> Executed directly by Antigravity (`Gemini Neon`) in this session.
