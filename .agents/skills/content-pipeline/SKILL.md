---
name: content-pipeline
description: >-
  Manage WildHunter's Excel (.xlsx) data sheet serialization, global EN+KO
  localization CSV sync, CoreTemplate persistence, and multi-category 1024x1024
  sprite atlas pipeline (items, monsters, capture cages, companions, weapons).
---

# Content, Localization & Atlas Pipeline

Use this skill whenever adding or updating Excel data tables, localization strings, or high-volume image categories (icons, monster portraits, capture cages, companions, weapons).

## 1. Excel Data Sheet Workflow (`.xlsx` -> `.txt`)
1. Place or edit `.xlsx` files in `src/ReplicatedStorage/Shared/Table/` (Row 1 = unique non-empty column headers, positive integer `Id` column recommended).
2. Name translation-key columns with suffix `Key` (e.g., `NameKey`, `DescKey`) so localization sync discovers them automatically.
3. Run:
   ```powershell
   powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly
   ```
4. Read in game code via `ReplicatedStorage.Core.TableData.rows("<SheetName>")`, and test parsing purely via `ReplicatedStorage.Core.CsvParser` in Lune.

## 2. Global Localization Workflow (English Default + EN/KO Dev)
1. Edit `src/localization/WildHunter.csv` (UTF-8 BOM — opens cleanly in Excel on Korean Windows).
   - Required columns: `Key,Source,Context,Example,ko` (append `ja`, `es`, `pt`, etc. later when expanding languages).
   - Keep `{arg}` placeholder names identical across `Source` and all locale columns.
2. Run:
   ```powershell
   powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly
   ```
   This updates `WildHunter.rojo.csv` (UTF-8 without BOM for Rojo `LocalizationTable`) and regenerates `src/ReplicatedStorage/Core/LocalizationKeys.luau`.
3. Verify zero missing translations or placeholder mismatches:
   ```powershell
   python scripts/sync_localization.py --check
   ```

## 3. High-Volume Image Atlas Workflow (No Individual Image Loading)
1. For any image set expected to grow beyond ~10 assets (items, monsters, bosses, capture cages, companions, weapons), add an entry in `assets/atlases/atlas-config.json`:
   - 64×64 icons: `cellSize = 64, grid = 16, padding = 2` (256 sprites/page)
   - 128×128 monster/pet portraits: `cellSize = 128, grid = 8, padding = 4` (64 sprites/page)
   - 256×256 boss banners: `cellSize = 256, grid = 4, padding = 4` (16 sprites/page)
2. Put source images at `assets/atlases/<Category>/source/{Id}.png`.
3. Run:
   ```powershell
   powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -AtlasesOnly
   ```
4. Upload generated `assets/atlases/<Category>/pages/<Category>Atlas_<n>.png` to Roblox Studio and paste the AssetId into `src/ReplicatedStorage/Core/Atlases/<Category>Pages.luau` (preserved across rebuilds).
5. Create a thin wrapper like `src/ReplicatedStorage/Core/ItemIconUtil.luau` using `AtlasUtil.createRegistry(Slots, Pages)`.
