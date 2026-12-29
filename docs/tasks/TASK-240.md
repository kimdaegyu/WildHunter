# TASK-240: 2D UI Art Remaster — 3D Glossy `HudIcons`, 9-Slice Skins v2 & Pattern/Stripe/Aura Overlays

- **Owner**: Codex (`GPT-6.3 Astra`)
- **Recommended Model**: Codex `GPT-6.3 Astra` *(2D art, icons, 9-Slice skins, pattern/glow overlays, atlas rebuild)*
- **Fallback Escalation**: Review visual output in Studio/PNG preview before uploading to Roblox Creator Hub.
- **Status**: DONE
- **Pillar**: Infra

## 1. Goal (1-2 sentences)
Upgrade WildHunter's 2D UI artwork to match the crisp, tactile 3D-illustrated quality of `SampleMovie/SampleUI.mp4` under our **Deep Slate Action Pop v2** palette: remaster flat `HudIcons` (`9001..9015`) into 3D glossy illustrations, sharpen `assets/ui/skins/*_9Slice.png` bevels/inner glows, and produce 3 reusable overlay textures (diagonal header sheen stripe, subtle dark-slate modal pattern, rotating radial sunburst aura).

## 2. Scope & Files
### Create / Modify
- `assets/atlases/HudIcons/source/9001.png` ~ `9015.png` (remaster flat 2D icons to 3D glossy style)
- `assets/atlases/HudIcons/pages/HudIconsAtlas_1.png` (rebuilt via `scripts/build_atlases.py`)
- `assets/ui/skins/Panel_Modal_9Slice.png`, `Panel_Card_9Slice.png`, `Panel_Inset_9Slice.png` (sharper dark contour + bright inner specular bevel rim + subtle depth)
- `assets/ui/skins/Btn_Primary_9Slice.png`, `Btn_Action_9Slice.png`, `Btn_Reward_9Slice.png`, `Btn_Danger_9Slice.png`, `Btn_Neutral_9Slice.png` (tactile top gloss + bright inner rim + 3D bottom lip + crisp `#090D16` outline)
- `assets/ui/skins/Slot_Empty_9Slice.png`, `Slot_Grade_1_9Slice.png` ~ `Slot_Grade_5_9Slice.png`, `Slot_Selected_9Slice.png` (richer inner grade radial glow + crisp corner bevel)
- `assets/ui/overlays/HeaderStripe_Tile.png` (new: 128×128 seamlessly tileable white 45° diagonal glossy stripes on transparent background)
- `assets/ui/overlays/ModalPattern_Tile.png` (new: 128×128 seamlessly tileable subtle geometric/diagonal dark-slate texture on transparent background)
- `assets/ui/overlays/RadialAura_Glow.png` (new: 256×256 soft radial sunburst rays in pure white on transparent background for tinting & slow rotation)
- `src/ReplicatedStorage/Core/UiSkinAssets.luau` (add `HeaderStripe`, `ModalPattern`, `RadialAura` entries to `SkinKey` / `SKINS` — set `assetId = 0` until Roblox upload completes, or fill uploaded IDs directly if uploaded)

### Out of Scope (Do NOT touch)
- Existing Orb icons (`9016..9021`), Empty Slot silhouettes (`9022..9034`), Cage icons (`9051..9056`) — already match high-quality style
- Client layout controllers (`EquipmentHudController`, `PenModalView`, `DungeonHudController`) — wired in `TASK-241` & `TASK-242`
- `ServerStorage/Prefabs/*`, `default.project.json`, `SoundDataSheet.xlsx`

## 3. Visual Art Direction Spec (Option A — Deep Slate Action Pop v2)
1. **3D Glossy `HudIcons` (`9001..9015`, 128×128 RGBA PNG, transparent background)**:
   - Match the rich volume, specular rim lighting, and saturated color depth of `SampleUI.mp4` (`00:08–00:28`) and existing WildHunter orbs (`9016..9020`).
   - Bold dark cartoon-action contour (`~5-6px` at 128px), warm/cool 3D cel+soft shading, bright upper-left specular highlight, zero blurry drop shadows outside the icon silhouette, centered with `~8%` safe margin:
     - `9001 Settings`: Metallic brushed-steel 3D gear with glossy rim
     - `9002 Equipment`: Heroic glowing cyan/steel crossed greatsword + breastplate/shield emblem (reads clearly at 64–96px)
     - `9003 Craft`: Molten-gold anvil & glowing forging hammer
     - `9004 Skills`: Radiant golden-amber open grimoire with bursting cyan/gold arcane star sparks
     - `9005 Beasts`: Chunky warm-gold 3D beast paw emblem with emerald/amber gym-motif luster
     - `9006 FriendBonus`: Twin vibrant green/cyan glossy hunter silhouettes with warm highlight
     - `9007 Mastery` (Hunter EXP): Glowing magenta-violet dumbbell/star energy emblem (Gymnimals motif!)
     - `9008 Gold`: Stacked gleaming 3D gold coins with crisp star relief & specular glint
     - `9009..9015` (Combat Skills / PVP / Attack / Jump): High-contrast 3D glossy icons with vivid color accents (`Special` gold-flame burst, `Skill1` orange-gold slash, `Skill2` cyan whirlwind, `Dodge` winged cyan boot, `Pvp` crimson-steel crossed blades, `Attack` glowing blade, `Jump` crisp upward kinetic arrow).
2. **9-Slice Skins v2 (`assets/ui/skins/*.png`)**:
   - Preserve EXACT pixel dimensions (`128×128` for panels/slots, `128×96` for buttons) and `SliceCenter` insets defined in `UiSkinAssets.luau` so zero code breakage occurs!
   - Enhance visual punch: crisper `#090D16` outer contour (`3–4px`), bright top-edge inner specular highlight line (`1.5–2px`), subtle vertical surface sheen, and for `Slot_Grade_2..5` a stronger translucent inner grade glow along the frame rim.
3. **3 Reusable Overlay Textures (`assets/ui/overlays/*.png`)**:
   - Pure white (`#FFFFFF`) artwork with controlled alpha so Roblox `ImageColor3` + `ImageTransparency` can tint them dynamically for any modal theme or rarity grade.
   - `HeaderStripe_Tile.png`: exact seamless `128×128` tile (works with `ScaleType = Enum.ScaleType.Tile`, `TileSize = UDim2.fromOffset(64, 64)`).
   - `ModalPattern_Tile.png`: subtle seamless `128×128` geometric chevron/diamond micro-pattern (clean at `ImageTransparency = 0.92..0.95`).
   - `RadialAura_Glow.png`: centered `256×256` 12-ray sunburst fading smoothly to `0` alpha before the outer edge (no square box clipping when rotated `0..360°`).
4. **Rebuild Atlases**:
   - Run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -AtlasesOnly` (or `python scripts/build_atlases.py`) and verify `HudIconsAtlas_1.png` renders cleanly with zero bleeding across cell boundaries.

## 5. Acceptance Criteria
- [x] All remastered `9001..9015` PNGs are `128×128` RGBA with transparent background and packed cleanly into `assets/atlases/HudIcons/pages/HudIconsAtlas_1.png`.
- [x] All 9-Slice PNGs preserve exact `128×128` / `128×96` dimensions and `SliceCenter` compatibility with `UiSkinAssets.luau`.
- [x] `HeaderStripe_Tile.png`, `ModalPattern_Tile.png`, `RadialAura_Glow.png` exist and are registered cleanly in `UiSkinAssets.luau` (safe fallback when `assetId == 0`).
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0.
- [x] Provide a short list of PNGs that need Roblox Creator Hub upload to replace `assetId` values in `HudIconsPages.luau` / `UiSkinAssets.luau`.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`GPT-6.3 Astra`** (Codex)
```text
Read docs/tasks/TASK-240.md and produce/remaster all listed 2D UI assets strictly following its Art Direction Spec (Option A — Deep Slate Action Pop v2, referencing SampleMovie/SampleUI.mp4 visual sheen & 3D icon volume).
Keep exact pixel dimensions and SliceCenter compatibility with src/ReplicatedStorage/Core/UiSkinAssets.luau.
Rebuild HudIconsAtlas_1.png via scripts/build_atlases.py, register the 3 new overlay keys in UiSkinAssets.luau (assetId = 0 if not yet uploaded to Roblox), and run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0.
On exit 0, update `Status` in docs/tasks/TASK-240.md to `DONE` and list the generated PNG paths ready for Roblox asset upload.
```

## 7. Verification and Roblox upload

The full gate exited 0 with 1,143/1,143 tests passing. PNG checks confirmed RGBA dimensions, clear atlas gutters, unchanged cells after 9015, periodic tiles and a 12-ray aura with transparent edges. Existing slice rectangles and scales are unchanged.

Upload these 19 files. Set page 1 in `src/ReplicatedStorage/Core/Atlases/HudIconsPages.luau` and the corresponding skin and overlay IDs in `src/ReplicatedStorage/Core/UiSkinAssets.luau`. Existing IDs remain active until replacement. The three overlay IDs are 0 pending upload. The 15 individual HUD sources are already packed.

- `assets/atlases/HudIcons/pages/HudIconsAtlas_1.png`
- `assets/ui/skins/Btn_Action_9Slice.png`
- `assets/ui/skins/Btn_Danger_9Slice.png`
- `assets/ui/skins/Btn_Neutral_9Slice.png`
- `assets/ui/skins/Btn_Primary_9Slice.png`
- `assets/ui/skins/Btn_Reward_9Slice.png`
- `assets/ui/skins/Panel_Card_9Slice.png`
- `assets/ui/skins/Panel_Inset_9Slice.png`
- `assets/ui/skins/Panel_Modal_9Slice.png`
- `assets/ui/skins/Slot_Empty_9Slice.png`
- `assets/ui/skins/Slot_Grade_1_9Slice.png`
- `assets/ui/skins/Slot_Grade_2_9Slice.png`
- `assets/ui/skins/Slot_Grade_3_9Slice.png`
- `assets/ui/skins/Slot_Grade_4_9Slice.png`
- `assets/ui/skins/Slot_Grade_5_9Slice.png`
- `assets/ui/skins/Slot_Selected_9Slice.png`
- `assets/ui/overlays/HeaderStripe_Tile.png`
- `assets/ui/overlays/ModalPattern_Tile.png`
- `assets/ui/overlays/RadialAura_Glow.png`

Pending Studio check after upload and wiring — inspect HUD icons at 64–96 px, stretch modal panels and buttons, check grade rims and the selection ring, then tile both patterns and rotate the aura against a dark background.
