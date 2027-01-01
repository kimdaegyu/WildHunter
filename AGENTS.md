# WildHunter — AI Agent Constitution (SSOT)

## Project Identity
- **Game Title**: `HUNT & TAME: Wild Beasts` (Internal codebase: `WildHunter`)
- **Repository**: `https://github.com/kimdaegyu/WildHunter` (default branch: `main`; never push without explicit user instruction)
- **Three Pillars** (Roblox global action-idle RPG — **`Gymnimals` Worldview**):
  - **Core Lore & Motifs**: Animals discovered dumbbells, got obsessed with muscles, and grew arrogant — their **tails grew huge in proportion to their arrogance**. Break their tail to shatter their arrogance and recruit them as talkative, balanced-fitness 1F Pen partners! Core visual motifs for icons & 2D art: **Dumbbell (`덤벨`)** & **Protein Powder (`단백질 파우더`)**.
  1. **Hunt, Capture & Tame Idle Growth**: Capture wild beasts in tiered Capture Cages (Wood → Iron → Beast Bone & Rune with grade aura/smoke through the bars), tame & raise 5-Grade companions in 1F Pen for continuous idle Gold (up to `10^200`) + Training Dummy weapon mastery.
  2. **Hack-and-Slash Field**: Fast Diablo-style mob-clearing across vertical B1F–B15F flat-walk-plane dungeons (4 players/floor) + Tutorial `Buff Chick` (`근육 병아리`) arena; B15F final boss = `Cute Pomeranian` (`귀여운 포메라니안`).
  3. **Skill-Based Boss Hunting**: Monster Hunter-style boss combat (telegraphs, i-frame dodges, weak points, 4 damage axes & **Tail-Only part break**).

## Role Split & File Handoff
- **Orchestrator (`Codex`)**: Owns `docs/GDD.md`, `docs/ARCHITECTURE.md`, `docs/ASSET_SPEC.md`, `docs/DUNGEON_ART_BIBLE.md`, `docs/Dungeon_Art_Production_Master.xlsx`, data sheet schemas, issues compact, formula-explicit tickets in `docs/tasks/TASK-XXX.md`, reviews diffs, and handles complex code, art, or Studio MCP work. *(Active dev workflow: **Codex + Cursor only** — Antigravity is paused due to token exhaustion; do not assign or escalate tickets to Antigravity.)*
- **Active Art / 3D / 2D Routing (`Codex / GPT-6.3 Astra` + `Tripo3D` + `Blender MCP` + `RigWrap`)**:
  - **Use `Codex (GPT-6.3 Astra)` actively** for tasks where Astra 6.3 excels: 2D art/icons/585×559 Classic Clothing templates/background mockups, `Blender MCP` procedural 3D environment generation & Tripo `.glb` normalization (developer NEVER edits Blender manually), and 3D lighting/visual quality polish.
  - **Character & Mob Asset Contract**:
    - **Bosses**: Generate watertight **tailless** A-pose Front/Right/Back renders → model **without tail** in `Tripo3D` → attach breakable `Tail` inside Roblox Studio (`RigidConstraint` to `Hips` bone).
    - **Field Mobs (`Normal1..3`)**: Create R15 rigs via Roblox Studio plugin **`RigWrap`**, dress with official **585×559 px Classic Clothing (`Shirts.png` / `Pants.png`)**, and build mob weapons via **Roblox Studio MCP**.
    - **Animation Rig Contract (CRITICAL — Prevents Frozen Bosses)**:
      - **Player Characters & Field Normal Mobs**: Standard **R15** rigs (Players = `Humanoid` R15; Field Mobs = Humanoid-less `Motor6D` R15 + `AnimationController(Animator)`). Standard R15 `AnimationId`s play directly.
      - **Dungeon Bosses**: **Skinned `MeshPart` + `Bone` (`mixamorig:*`) + `HumanoidRigDescription` + `AnimationController(Animator)`** — NOT standard `Motor6D` R15.
      - **Boss Publish Rule**: Published Boss R15 animations MUST include **`AnimationRigData`** (`HasARD = true`, like `Boss_Gym_Intro_Flex`) so Roblox natively retargets R15 poses onto `HumanoidRigDescription` bones on **Live servers & Studio**. Plain R15 clips without `AnimationRigData` (`HasARD = false`) leave skinned bosses **completely frozen** unless their `KeyframeSequence` is also registered in `ReplicatedStorage.LocalMonsterKFS` (Studio-only `AnimationDriver` retargeting). Always verify new boss clips on an actual `HumanoidRigDescription` boss rig (e.g. `Stage2/Boss`), never only on an R15 dummy.
    - **Prefab Format**: Strictly preserve `ServerStorage.Prefabs.Stage1` hierarchy for all stages (`Tutorial`, `Stage1`..`Stage15`).
  - **Master Art Workbook**: Track all stage lineups, prompts, common/dedicated 3D & 2D assets in `docs/Dungeon_Art_Production_Master.xlsx` (visual refs in `docs/references/`).
- **Implementation ownership**: Assign one owner per `docs/tasks/TASK-XXX.md` using the routing rules below. Split mixed work into sequential tickets. Enforce **1 ticket = 1 active agent** and never allow two agents to edit the same working tree concurrently.
- **Lightweight Handoff (`docs/HANDOFF.md`)**: Update `docs/HANDOFF.md` **ONLY** when switching orchestrators or when recording an unresolved SSOT doc drift / Studio watchlist item — never update it on routine tickets (`git log` + `docs/tasks/` are the history).
- **Mandatory implementation routing** (takes precedence over older model recommendations in ticket templates and skills):
  - **Direct Copy-Paste Handoff to Cursor (No Cursor CLI)**: Do NOT auto-invoke `cursor-agent` CLI. All Cursor implementation tickets use **`Grok 4.7 High`** exclusively (Claude tokens in Cursor are exhausted); the orchestrator writes `docs/tasks/TASK-XXX.md` and provides a copy-pasteable `Handoff Prompt` in chat so the user can paste it directly into Cursor:
    - **Routine & pure-logic code — Cursor (`Grok 4.7 High`)**: Standard pure-Luau rules, UI code, VFX/SFX wiring, content plumbing, well-scoped adapter changes, and unit/sim tests.
  - **Complex cross-system code — `Codex`**: Cross-system server/client sync, concurrency, save migrations, multiplayer desync, combat authority refactors, difficult debugging, or retries after Cursor (`Grok 4.7 High`) fails verification are implemented directly in `Codex`.
  - **2D/3D Art & Visual work — `Codex` (`GPT-6.3 Astra`)**: Codex handles 2D/3D asset creation and edits, textures, lighting, scene layout, Blender MCP, and Studio prefab placement (assign these tickets to Codex even when placement is implemented in code).
- **Standardized Handoff Prompt**: Every `docs/tasks/TASK-XXX.md` MUST include a copy-pasteable `Handoff Prompt` block (following `docs/tasks/TASK-TEMPLATE.md`) naming the ticket path, recommended model, verification command, and `Out of Scope` guard.
- **Keep sessions short**: Hand off via task files and test outputs, never by pasting long chat logs.

## Architecture Non-Negotiables
- **Pure Logic Core + Thin Roblox Adapter**:
  - `src/ReplicatedStorage/Shared/Rules/`, `src/ReplicatedStorage/Core/CsvParser.luau`, `AtlasLayoutRules.luau`, `src/ServerScriptService/Server/Domain/`: 100% pure Luau (**NO** `game`, `workspace`, `RunService`, `Players`, `os.time()`, `math.random()`, `task.wait()`, or Instance calls). Inject RNG/clock/state as arguments.
  - **Sibling Module Dual-Import (Roblox + Lune — Critical)**: When a pure rule/domain module imports a sibling pure module, NEVER call `require("./Sibling")` unconditionally (passes Lune tests but crashes Roblox Studio). ALWAYS use:
    ```luau
    local loadModule = require :: any
    local Sibling = if script then require((script.Parent :: any).Sibling) else loadModule("./Sibling")
    ```
  - `src/ServerScriptService/Server/Adapters/`, `src/StarterPlayer/StarterPlayerScripts/Client/`: Thin Roblox glue. Validate Remote payload types, finite numbers (`val == val and math.abs(val) ~= math.huge`), and rate limits at the Remote boundary. Every `RBXScriptConnection`, spawned task, or temporary `Instance` MUST have explicit cleanup on `PlayerRemoving` / despawn.
- **Rojo, Studio & Save Compatibility Guardrails**:
  - Never remove `"$ignoreUnknownInstances": true` in `default.project.json` (`ServerStorage`, `ReplicatedStorage.Animations`), and never re-map `ServerStorage.Prefabs` in Rojo (`ServerStorage.Prefabs` is managed exclusively in Roblox Studio Cloud Place so Rojo reconnects cannot delete or overwrite Studio 3D prefabs).
  - Place Studio Command Bar / MCP utility scripts strictly under `scripts/studio/` (never under `src/`).
  - Never delete or rename existing DataStore fields in `PlayerStore` / `DataConfig`; only add backward-compatible optional fields.
  - Never hand-edit generated files (`src/localization/WildHunter.rojo.csv`, `src/ReplicatedStorage/Core/LocalizationKeys.luau`, `src/ReplicatedStorage/Shared/Table/*.txt`); edit `WildHunter.csv` or `*.xlsx` and run `scripts/sync-content.ps1`.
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

## Testing, Studio MCP & Verification Policy (AI Agent)
- **Token-efficient review**: Both implementers perform code-level verification, including focused diff review, deterministic tests and the full automated gate below. Keep output concise. Reuse a successful full run on the same code and content, and rerun it after further changes.
- **Ask the user to perform high-token checks**: Leave extensive Studio playthroughs, repeated screenshots or video comparisons, multi-device visual sweeps and multiplayer playtests to the user unless they explicitly ask the agent to run them. Give the user a short checklist with locations, actions and expected results. Record these checks as pending, separately from automated results. This applies to verification and does not prevent requested Studio implementation work.
- **Automated Verification Gate**: Code changes are verified via `scripts/verify.ps1` (exit code `0` required before finishing a ticket). Use `Roblox_Studio` MCP (`execute_luau`, `screen_capture`, `save_place`, etc.) only when the user or ticket explicitly requests Studio prefab/scene/visual work; do not launch Studio for routine pure-Luau or script-only tickets.
- **Content sync** (after editing `.xlsx`, `.csv`, or atlas PNGs — use `-TablesOnly` / `-LocalizationOnly` / `-AtlasesOnly` when only one changed):
  ```powershell
  powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1
  ```
- **Fast iteration loop** (skip Excel/CSV re-checks while iterating on code):
  ```powershell
  powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter <keyword> -SkipContentCheck
  ```
- **Final full gate** (run once before handoff — `stylua` + `selene` + Excel/Localization checks + all `lune` tests):
  ```powershell
  powershell -ExecutionPolicy Bypass -File scripts/verify.ps1
  ```
- **Lune Test Convention**: Place unit tests in `tests/unit/<Module>.spec.luau` and simulations in `tests/sim/<Topic>.spec.luau`, returning `function(t)` with `t.test` / `t.assert` and deterministic injected clocks/RNG. When extending large spec files (30KB+), read only the relevant section/tail instead of loading the entire file.

## Reference Reuse Policy (`D:\KDefenceSimulator`)
- **NEVER scan `D:\KDefenceSimulator` blindly**. Read `docs/kds-index.md` first and open only exact paths needed.

## Key Docs & On-Demand Skills
- Docs: `docs/HANDOFF.md`, `docs/GDD.md`, `docs/DATA_SCHEMA.md`, `docs/ARCHITECTURE.md`, `docs/UI_GUIDELINES.md`, `docs/ASSET_SPEC.md`, `docs/DUNGEON_ART_BIBLE.md`, `docs/Dungeon_Art_Production_Master.xlsx`, `docs/kds-index.md`, `docs/tasks/TASK-TEMPLATE.md`
- Skills (`.agents/skills/`): `task-spec-writer`, `kds-harvester`, `luau-tdd-runner`, `asset-integration-spec`, `content-pipeline`, `game-balance-sim`, `responsive-roblox-ui`
