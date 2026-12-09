# WildHunter Architecture Contract

## 1. Core Pillar Integration
WildHunter connects three gameplay loops through a single data-driven economy:

```text
[Idle Loop: Capture Cages, Tame & Raise Beasts]
        │  passive income + companion power multipliers
        ▼
[Field Loop: Hack-and-Slash Zone Farming]
        │  fast mob clears -> crafting mats, boss keys, rare capture cages
        ▼
[Boss Loop: Monster Hunter Skill Arena]
        │  part breaks & skill clear -> mythic capture cages, endgame weapons, next zone unlock
        └─────────────────────────────────────────────────────────────▲
```

## 2. Directory & Dependency Rules
| Layer | Path | Roblox API Allowed? | Tested By |
|---|---|---|---|
| **Core Foundation** | `src/ReplicatedStorage/Core/`, `src/ServerScriptService/Server/Core/`, `src/ServerStorage/Packages/DocumentService/` | Split (`CsvParser`, `AtlasLayoutRules`, `DataConfig` pure; `Localization`, `TableData`, `AtlasUtil`, `ResponsiveCanvas`, `InputMode`, `PlayerStore` thin adapters) | Lune unit tests + Studio smoke test |
| **Excel Data Sheets** | `src/ReplicatedStorage/Shared/Table/*.xlsx` -> `*.txt` | No (serialized via `scripts/sync_tables.py`) | `sync_tables.py --check` + Lune tests |
| **Localization** | `src/localization/WildHunter.csv` (BOM) -> `WildHunter.rojo.csv` (no BOM) | No (synced via `scripts/sync_localization.py`) | `sync_localization.py --check` |
| **Config** | `src/ReplicatedStorage/Shared/Config/` | No (pure tables / typed loaders over `TableData`) | Lune schema & balance tests |
| **Shared Rules** | `src/ReplicatedStorage/Shared/Rules/` | No (100% pure Luau) | Lune unit tests |
| **Shared Util** | `src/ReplicatedStorage/Shared/Util/` | Minimal / pure preferred | Lune unit tests |
| **Server Domain** | `src/ServerScriptService/Server/Domain/` | No (pure state machines/ledgers) | Lune unit & sim tests |
| **Server Adapters** | `src/ServerScriptService/Server/Adapters/` | Yes (DataStore, Remotes, Workspace) | Studio smoke test |
| **Client Adapters & UI** | `src/StarterPlayer/StarterPlayerScripts/Client/` | Yes (Input, VFX, Camera, HUD) | Studio smoke test |

### Dependency Direction
- `Adapters` -> may require `Domain`, `Rules`, `Config`, `Util`, `Core`
- `Domain` -> may require `Rules`, `Config`, `Util` (never `Adapters` or Roblox globals)
- `Rules` -> may require `Config`, `Util` (never `Domain` or `Adapters`)

## 3. Data-Driven Content & Global Localization Strategy
- **Excel First**: Tunable data (items, capture cages via `EggDataSheet.xlsx`, companions, zones, mob waves, boss patterns, weapons, and audio cues via `SoundDataSheet.xlsx`) is authored in `src/ReplicatedStorage/Shared/Table/*.xlsx` and serialized to `.txt` StringValues by `python scripts/sync_tables.py`.
- **Global Localization**: Primary source language is English (`en-us`), with English (`Source`) + Korean (`ko`) maintained during development and extra locale columns (`ja`, `es`, `pt`, ...) appendable later without code changes. All UI strings go through `ReplicatedStorage.Core.Localization` + `LocalizationKeys`.
- **Atlas Policy**: High-volume 2D assets (item icons, monster icons, capture cage/companion portraits) MUST use 1024×1024 sprite atlases built by `scripts/build_atlases.py` and loaded via `ReplicatedStorage.Core.AtlasUtil`.
- **Persistence**: Uses `DocumentService v1.2.2` (`ServerStorage.Packages.DocumentService`) + `Server.Core.PlayerStore` / `DataConfig` ported from `CoreTemplate`.

## 4. Network & Performance Boundaries
- **Field Mobs**: Batch spawn/state replication; never fire per-frame RemoteEvents per mob. Prefer compact motion/state buffers (see `UnitMotionCodec` in `docs/kds-index.md`).
- **Boss Combat**: Server owns boss FSM transitions, HP, part-break state, and authoritative hit validation; client predicts dodge feel, hitstop, telegraph VFX, and camera shake.
- **Persistence**: Reuse `DocumentService` session locking from `D:\KDefenceSimulator\CoreTemplate` when persistence task begins.

## 5. Cross-Platform Responsive UI Standard
- **Single Design Space (`1920 × 1080`)**: All client HUDs and modals mount under `ReplicatedStorage.Core.ResponsiveCanvas`, backed by pure `Shared.Rules.ResponsiveUiRules`. `ScreenGui.ScreenInsets = DeviceSafeInsets`, uniform `UIScale` (`min(safeW / 1920, safeH / 1080)`), and live resize listeners keep UI proportions consistent across Mobile Phones, Tablets/iPads, PC 1080p/1440p/4K, and PC Windowed mode.
- **Touch Safe Zones & Input Detection**: Bottom-right (`Y >= 0.66`) is reserved for Mobile Jump/Combat Touch buttons; `ReplicatedStorage.Core.InputMode` switches between `"Keyboard"`, `"Touch"`, and `"Gamepad"` dynamically.
- **3D World Labels**: All `BillboardGui`s use stud-based `UDim2.fromScale(studsW, studsH)` (never pixel offsets). Full spec in `docs/UI_GUIDELINES.md`.
