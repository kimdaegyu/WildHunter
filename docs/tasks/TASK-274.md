# TASK-274: Author 3D Gym Gear Prefabs (`Wristband`, `PowerliftingBelt`, `ChampionBelt`) & Verify Fit Across Skinned Boss Rigs

- **Owner**: Codex (`GPT-6.3 Astra`)
- **Recommended Model**: Codex `GPT-6.3 Astra` *(3D accessory modeling in Roblox Studio MCP, material craft, proportion fitting on `Tutorial`..`Stage15` bosses, and visual polish)*
- **Fallback Escalation**: Report blockers to Antigravity (`Gemini Neon`) for attachment offset/scale adjustments.
- **Status**: DONE *(prefabs saved and fit trials completed. Runtime clipping remains open for TASK-275.)*
- **Pillar**: Idle / Art

## 1. Goal (1-2 sentences)
Author three high-craft, reusable 3D fitness gear prefabs under `ServerStorage.Prefabs.GymGear/` (`Wristband`, `PowerliftingBelt`, `ChampionBelt`) matching `TASK-273`'s bone-attachment & color-retargeting contract, and visually verify clean non-clipping fit on representative skinned bosses (`Tutorial/Boss`, `Stage1/Boss`, `Stage2/Boss`, `Stage6/Boss`, `Stage14/Boss`, `Stage15/Boss`).

## 2. Scope & Files
### Create / Modify (Roblox Studio Cloud Place + Delivery Record)
- **Roblox Studio Cloud Place** (`ServerStorage.Prefabs.GymGear/` — NEVER map into `default.project.json`):
  1. `ServerStorage.Prefabs.GymGear.Wristband`
  2. `ServerStorage.Prefabs.GymGear.PowerliftingBelt`
  3. `ServerStorage.Prefabs.GymGear.ChampionBelt`
- **Ticket Delivery Record**:
  - Record any per-species waist/wrist fit multipliers (if any boss species needs custom belt width/Y-offset tweaks beyond the default formula) in `## Delivery Record` of `docs/tasks/TASK-274.md` so Cursor (`TASK-275`) can add them cleanly to `MonsterDataSheet.xlsx`.

### Out of Scope (Do NOT touch)
- `BossVisual.luau`, `CompanionGradeVisualRules.luau`, `PrefabRegistry.luau` (already implemented in `TASK-273`)
- `MonsterDataSheet.xlsx` (`TASK-275`, owned by Cursor `Grok 4.7 High`)
- `default.project.json`

## 3. Reference (Optional — KDS Reuse)
- Attachment & part-naming contract defined in `TASK-273` (`src/ReplicatedStorage/Core/BossVisual.luau` -> `applyPenGear`).

## 4. Specification & 3D Asset Contracts

### A. Naming & Color-Retargeting Contract (CRITICAL)
`BossVisual.applyPenGear` clones each prefab from `ReplicatedStorage.Prefabs.GymGear` (mirrored automatically by `PrefabRegistry`), scales it to the monster's bone dimensions, and tints parts by `GearRole` attribute (or part name fallback):
- **`GearRole` Attribute (String on each visible `BasePart`)**:
  - `"Strap"`: Main fabric/leather band (tinted to `wristbandColor` or `beltStrapColor`)
  - `"Stripe"`: Sporty wrist trim stripes (tinted to `wristbandStripeColor`)
  - `"Buckle"`: Main metal buckle / central championship plate (tinted to `beltBuckleColor`)
  - `"SidePlate"`: Side metallic medallions on Champion Belt (tinted to `beltBuckleColor`)
  - `"Gem"`: Center gem / dumbbell emblem / Mythic core (tinted to `beltGemColor`; `Neon` or glossy `Metal` on Grade 5)
  - `"Trim"`: Optional secondary metallic bevel/studs (tinted to `beltBuckleColor`)
- **All Parts MUST have**: `CanCollide = false`, `CanTouch = false`, `CanQuery = false`, `CastShadow = false`, `PrimaryPart` invisible `MountOrigin` at local `(0, 0, 0)` facing local `-Z` forward.

### B. Prefab 1 — `Wristband` (Used by Grade 2 Rare, 3 Epic, 4 Legendary, 5 Mythic)
- **Canonical Orientation & Unit Size**:
  - Axis along local **X** (arm bone runs along local X; `Length = 1.0`, `OuterDiameter = 1.0`).
  - `MountOrigin` at `(0, 0, 0)` centered on the wrist cuff.
- **Visual Craft**:
  - Thick contoured athletic sweatband / wrist wrap (`Fabric` or `SmoothPlastic`, `GearRole = "Strap"`).
  - Dual clean recessed/raised sporty trim stripes (`GearRole = "Stripe"`) near both edges + compact stitched/metallic badge tab (`GearRole = "Buckle"` on the outer wrist side).

### C. Prefab 2 — `PowerliftingBelt` (Used by Grade 3 Epic)
- **Canonical Orientation & Unit Size**:
  - Waist loop in local **XZ** plane, front buckle centered on **`-Z`**, `MountOrigin` at `(0, 0, 0)`.
  - Normalized reference footprint: `Width (X) = 4.0`, `Depth (Z) = 3.2`, `Height (Y) = 1.0` (so `BossVisual` scales cleanly by `targetWidth / 4.0`).
- **Visual Craft**:
  - Authentic gym powerlifting belt silhouette: **wider lumbar support pad in the back (`+Z`)** tapering smoothly toward a sturdy front strap (`-Z`) (`Leather`/`SmoothPlastic`, `GearRole = "Strap"`).
  - Chunky double-prong steel buckle frame + loop keeper on the front (`-Z`, `Metal`, `GearRole = "Buckle"`), plus clean top/bottom accent stitch rim (`GearRole = "Trim"`).

### D. Prefab 3 — `ChampionBelt` (Used by Grade 4 Legendary & Grade 5 Mythic)
- **Canonical Orientation & Unit Size**:
  - Same normalized reference footprint as `PowerliftingBelt`: `Width (X) = 4.0`, `Depth (Z) = 3.2`, `Height (Y) = 1.0`, front championship plate facing **`-Z`**, `MountOrigin` at `(0, 0, 0)`.
- **Visual Craft**:
  - Wide contoured dark championship leather strap (`GearRole = "Strap"`).
  - **Oversized sculpted center championship shield/plate** on `-Z` (`Metal`, `GearRole = "Buckle"`) with embossed dumbbell/crown silhouette framing a recessed **central gem/emblem** (`GearRole = "Gem"` — glows/pops crimson on Mythic, amber gold on Legendary!).
  - **Left & right side medallions** flanking the main plate (`Metal`, `GearRole = "SidePlate"`) + metallic border trim (`GearRole = "Trim"`).

### E. Fit Verification on Skinned Boss Rigs
- In Studio, temporarily clone & test-fit `Grade 2, 3, 4, 5` gear on `Tutorial/Boss`, `Stage1/Boss`, `Stage2/Boss`, `Stage6/Boss`, `Stage14/Boss`, `Stage15/Boss` (confirm belts wrap cleanly around the waist without deep torso clipping and wristbands sit snugly on both wrists).
- Delete all temporary test clones from `Workspace`, call `save_place`, and fill out `## Delivery Record` below.

## 5. Acceptance Criteria
- [x] `ServerStorage.Prefabs.GymGear` contains `Wristband`, `PowerliftingBelt`, and `ChampionBelt` with `MountOrigin`, exact `GearRole` attributes, and normalized unit dimensions.
- [ ] Verified clean visual fit across representative bosses (zero floating/disconnected parts, clear grade silhouettes).
- [x] Studio Cloud Place saved (`save_place`) with all temporary workspace clones removed.
- [x] Delivery Record filled with any recommended per-species fit scale/offset tweaks (or `"None needed"`).

## Delivery Record

Roblox Studio saved cloud place `94325734099221` as **version 193**. Removed all 24 Workspace clones and the temporary ReplicatedStorage mirror and restored the camera before saving.

Under `ServerStorage.Prefabs.GymGear`, `Wristband` measures 1 × 1 × 1 stud along XYZ. `PowerliftingBelt` and `ChampionBelt` each measure 4 × 1 × 3.2 studs. Studio assertions passed for identity pivots, invisible primary `MountOrigin`, roles on all 128 visible parts and all four disabled flags. Overlap checks found one connected group of visible parts per prefab.

### Fit trials and TASK-275 handoff

Ran `BossVisual.applyPenGear` on six skinned boss clones × Grades 2–5 in Edit mode. Used the body MeshPart as PrimaryPart with identity PivotOffset on the clones, including Stage1 whose source lacks a PrimaryPart. Default uniform sizing buried cuffs and several buckles. The following **preview-only** adjustments exposed the stripes, buckles and grade emblems. Checked bone constraints on 48 cuffs and 18 belts. No runtime or sheet changes were made.

| PrefabName | beltScaleMult | beltYOffsetRatio | Wrist diameter multiplier | Forward offset / base belt width |
|---|---:|---:|---:|---:|
| Tutorial/Boss | 1.35 | 0.14 | 1.59 | 0.034 |
| Stage1/Boss | 1.22 | 0.46 | 1.88 | 0.012 |
| Stage2/Boss | 1.025 | 0.36 | 1.63 | 0.034 |
| Stage6/Boss | 1.18 | 0.22 | 1.94 | 0.023 |
| Stage14/Boss | 1.19 | 0.21 | 2.24 | 0.031 |
| Stage15/Boss | 1.19 | 0.35 | 1.79 | 0.052 |

- Use the unmodified TASK-273 width W. The preview used belt scale W × beltScaleMult / 4 and Hips→Spine interpolation at beltYOffsetRatio, then moved forward along local −Z by W × the last column.
- For base wrist diameter D, the preview used local X length 0.72D and Y/Z diameter D × the wrist column, centered at 72% from ForeArm to Hand. Apply sizing before binding constraints.
- **Escalate to Antigravity before implementing these values.** TASK-275's current uniform wrist multiplier capped at 1.45 cannot reproduce these dimensions. It also lacks a forward offset. Revisit the fit contract before entering values in the sheet.
- **Clean fit remains open.** Even with adjustments the Tutorial upper back intersects the Grade 3 lumbar rim. Recheck rear clearance, side gaps and both wrists in the animated Pen after runtime fitting. Static previews do not establish zero clipping.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`GPT-6.3 Astra`** (Codex with Roblox Studio MCP)
```text
Read docs/tasks/TASK-274.md and execute strictly within its Scope & Files and 3D Asset Contracts.
Use Roblox Studio MCP (`list_roblox_studios`, `execute_luau`, `screen_capture`, `save_place`) to:
1. Build 3 high-craft normalized prefabs under `ServerStorage.Prefabs.GymGear`: `Wristband`, `PowerliftingBelt`, and `ChampionBelt`, following the exact `MountOrigin`, canonical dimensions, and `GearRole` ("Strap", "Stripe", "Buckle", "SidePlate", "Gem", "Trim") contracts so `BossVisual.applyPenGear` recolors and scales them cleanly across Grades 2..5.
2. Temporarily test-fit Grades 2..5 onto representative skinned bosses (`Tutorial/Boss`, `Stage1/Boss`, `Stage2/Boss`, `Stage6/Boss`, `Stage14/Boss`, `Stage15/Boss`) to verify waist/wrist proportions and zero clipping, then clean up all temporary test objects from Workspace.
3. Call `save_place`, fill in the Delivery Record in `docs/tasks/TASK-274.md` (including any species-specific belt/wrist fit overrides for TASK-275), and update `Status` to `DONE`.
Do NOT edit files under `src/` (handled by TASK-273 and TASK-275).
```
