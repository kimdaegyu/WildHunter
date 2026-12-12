# WildHunter — AI Agent Constitution (SSOT)

## Project Identity
- **Game Title**: `HUNT & TAME: Wild Beasts` (Internal codebase: `WildHunter`)
- **Repository**: `https://github.com/kimdaegyu/WildHunter` (default branch: `main`; never push without explicit user instruction)
- **Three Pillars** (Roblox global action-idle RPG):
  1. **Hunt, Capture & Tame Idle Growth**: Capture wild beasts in tiered Capture Cages (Wood → Iron → Beast Bone & Rune with grade aura/smoke through the bars), tame & raise 5-Grade companions in 1F Pen for continuous idle Gold (up to `10^200`) + Training Dummy weapon mastery.
  2. **Hack-and-Slash Field**: Fast Diablo-style mob-clearing across vertical B1F–B15F dungeons (4 players/floor).
  3. **Skill-Based Boss Hunting**: Monster Hunter-style boss combat (telegraphs, i-frame dodges, weak points, 4 damage axes & part breaks).

## Role Split & File Handoff
- **Antigravity (Orchestration / Design / Harness / Review)**: Owns `docs/GDD.md`, `docs/ARCHITECTURE.md`, `docs/ASSET_SPEC.md`, data sheet schemas, and issues compact, formula-explicit tickets in `docs/tasks/TASK-XXX.md` so Cursor can execute cleanly with minimal tokens.
- **Cursor (Coding / Implementation)**: Reads a single `docs/tasks/TASK-XXX.md`, implements `src/` + `tests/`, and passes `scripts/verify.ps1` before handoff.
- **Cursor Model Tier Policy (Token Conservation — Mandatory)**:
  - **Default (`Grok 4.7 High`)**: Use for all standard tickets — pure-Luau rules/domain, UI, VFX/SFX, Excel/content plumbing, and single-ticket server/client adapter changes whose contracts and formulas are explicitly specified in `docs/tasks/TASK-XXX.md`.
  - **Escalation Only (`Claude Sonnet 5.5`)**: Reserve strictly for genuinely high-risk work: (1) DataStore session-lock / save-migration concurrency bugs, (2) complex multi-actor server-client desync or race-condition debugging, or (3) cross-system architecture refactors / retries where `Grok 4.7 High` already failed verification. Never recommend `Claude Sonnet 5.5` out of caution when a tighter spec lets `Grok 4.7 High` finish cleanly.
- **Standardized Cursor Handoff**: Every `docs/tasks/TASK-XXX.md` MUST include a copy-pasteable `Cursor Handoff Prompt` block (following `docs/tasks/TASK-TEMPLATE.md`) naming the ticket path, recommended model, verification command, and `Out of Scope` guard.
- **Keep sessions short**: Hand off via task files and test outputs, never by pasting long chat logs.

## Architecture Non-Negotiables
- **Pure Logic Core + Thin Roblox Adapter**:
  - `src/ReplicatedStorage/Shared/Rules/`, `src/ReplicatedStorage/Core/CsvParser.luau`, `AtlasLayoutRules.luau`, `src/ServerScriptService/Server/Domain/`: 100% pure Luau (**NO** `game`, `workspace`, `RunService`, `Players`, or Instance calls). Inject RNG/clock/state as arguments.
  - `src/ServerScriptService/Server/Adapters/`, `src/StarterPlayer/StarterPlayerScripts/Client/`: Thin Roblox glue.
- **Core Foundation (Ported from `CoreTemplate`)**:
  - Save: `ServerScriptService.Server.Core.PlayerStore` (`DocumentService v1.2.2` in `ServerStorage.Packages.DocumentService`).
  - Localization: `ReplicatedStorage.Core.Localization` + `LocalizationKeys` (`WildHunterStrings`).
  - Data Tables: `ReplicatedStorage.Core.TableData` reads Excel-serialized `.txt` under `Shared/Table/`.
  - Atlases: `ReplicatedStorage.Core.AtlasUtil` (`ItemIconUtil`, `MonsterIconUtil`, etc.).
- **Global Content Pipeline Rules**:
  - **Localization**: Default English (`Source` / `en-us`), authored in English + Korean (`ko`) during dev (extensible to more locales later). Never hardcode player-facing UI strings; use `LocalizationKeys` + `src/localization/WildHunter.csv`.
  - **Excel-Driven Data**: Manage gameplay data sheets in `src/ReplicatedStorage/Shared/Table/*.xlsx`; run `scripts/sync-content.ps1` to serialize `.txt` and sync keys.
  - **Atlas Mandatory for Scaling Images**: Any image set that grows to dozens+ assets (items, monsters, capture cages, companions, weapons) MUST be packed into 1024×1024 atlases via `assets/atlases/atlas-config.json` + `scripts/build_atlases.py` — never load individually.
  - **Capture Cage Naming Policy**: All player-facing UI, localization (`WildHunter.csv`), 3D visuals, and new design specs use **Capture Cage / Tame** (`포획 케이지 / 테이밍`) terminology — never "Steal" or "patterned eggs". Internal legacy identifiers (`EggDataSheet.xlsx`, `penEggs`, `EggSlot_1..4`, `PlaceStarterEgg`, `HatchEgg`) remain unchanged to preserve DataStore v2 save compatibility.
- **Cross-Platform Responsive UI (Mobile Phone, Tablet/Pad, PC High-Res & Windowed Mode)**:
  - Every `ScreenGui` MUST use `ReplicatedStorage.Core.ResponsiveCanvas` (`ScreenInsets = DeviceSafeInsets`, virtual `1920×1080` canvas driven by pure `Shared.Rules.ResponsiveUiRules`) so UI proportions stay identical across Mobile, Tablet, 1080p/1440p/4K PC, and resizable Windows without clipping or overlapping.
  - Reserve Bottom-Right (`Y >= 0.66`) for Mobile Jump/Combat Touch buttons; never place non-combat HUD buttons there.
  - Every 3D `BillboardGui` MUST use stud-based `UDim2.fromScale(studsW, studsH)` — NEVER pixel `UDim2.fromOffset`.
  - Follow `docs/UI_GUIDELINES.md` and skill `responsive-roblox-ui` for all UI work.
- Always use `--!strict` at the top of Luau files. Never hardcode animation timings; bind to Keyframe Markers in `docs/ASSET_SPEC.md`.

## Testing & Verification Policy (AI Agent)
- AI agents verify **ONLY via automated tests & static/content checks** — never launch/automate Roblox Studio.
- Content sync (after editing `.xlsx`, `.csv`, or atlas PNGs):
  ```powershell
  powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1
  ```
- Single verification command (`stylua` + `selene` + Excel/Localization checks + `lune` tests):
  ```powershell
  powershell -ExecutionPolicy Bypass -File scripts/verify.ps1
  ```
- Fast targeted test: `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter <keyword>`

## Reference Reuse Policy (`D:\KDefenceSimulator`)
- **NEVER scan `D:\KDefenceSimulator` blindly**. Read `docs/kds-index.md` first and open only exact paths needed.

## Key Docs & On-Demand Skills
- Docs: `docs/GDD.md`, `docs/DATA_SCHEMA.md`, `docs/ARCHITECTURE.md`, `docs/UI_GUIDELINES.md`, `docs/ASSET_SPEC.md`, `docs/kds-index.md`, `docs/tasks/TASK-TEMPLATE.md`
- Skills (`.agents/skills/`): `task-spec-writer`, `kds-harvester`, `luau-tdd-runner`, `asset-integration-spec`, `content-pipeline`, `game-balance-sim`, `responsive-roblox-ui`
