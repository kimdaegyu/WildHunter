# WildHunter — Lightweight Agent Handoff (`Antigravity ↔ Codex ↔ Cursor`)

> **갱신 규칙 (토큰 절약)**: 매 티켓마다 갱신하지 않습니다. **오케스트레이터 전환(`Antigravity ↔ Codex`) 시**, 또는 **SSOT 문서 미반영 사항 / Studio 미해결 이슈가 생겼을 때만** 이 문서를 55줄 이내로 유지하며 덮어씁니다.
> 과거 상세 원장(`TASK-050`~`TASK-128`): `docs/archive/CURSOR_SOLO_LEDGER_050_128.md`

---

## 1. Current Snapshot
- **Last Updated**: `2026-12-21` (Orchestrator Switched: **Antigravity → Codex**)
- **Active Orchestrator**: **Codex (`GPT-6.3 Astra`)** — handles 1→2→3 roadmap end-to-end (Blender MCP + 2D art + Luau/Studio MCP; optionally delegates routine Luau tickets to Cursor `Grok 4.7 High`).
- **Latest Completed Tickets**: `TASK-129` ~ `TASK-132` (`DONE`, `PASS 758/758 tests`, `VERIFY OK`) — TASK-132 committed locally as `b4d2153`.
- **Active Ticket**: `TASK-133` — Batch 4/5 GLBs ready, local code passes 760/760. Studio import pending.
- **Roblox Studio Cloud Place**: `와일드 헌터 (placeId: 94325734099221)` — **Cloud version 95** (Edit synced with Rojo).

---

## 2. Completed Art & Studio Baseline (Cloud v95)
- **Zone Concept Mockups**: `assets/ZoneImage/TutorialZone.png`, `Zone1.png`~`Zone5.png` (`DONE`).
- **Batch 1–3 Normalized 3D Env Prefabs** (`ServerStorage.Prefabs.Environment`, `scripts/studio/normalize_env_prefabs.luau` synced):
  - Common Hero (5): `Env_GymRack_Props`, `Env_EliteTotem_Dumbbell`, `Env_BuffShrine_Protein`, `Env_GymBannerPost`, `Env_BrazierPillar`, `Env_DungeonWarpGate`
  - Biome Bridges (5): `Env_Bridge_Zone1_Timber`, `Env_Bridge_Zone2_MossStone`, `Env_Bridge_Zone3_RopeSandstone`, `Env_Bridge_Zone4_IronChain`, `Env_Bridge_Zone5_CrystalArch`
  - Biome Boss Gates (5): `Env_BossColosseumGate` (Z1), `Env_BossGate_Zone2_Mire`, `Env_BossGate_Zone3_Canyon`, `Env_BossGate_Zone4_Volcanic`, `Env_BossGate_Zone5_Frost`
- **Custom Cartoon PBR Floor MaterialVariants (14/14 `WH_*` DONE)**:
  - `assets/textures/materials/` (`build_floor_materials.py`) → 21 Cloud PBR maps registered via `scripts/studio/register_floor_materials.luau` into `MaterialService` (`WH_LobbyGrass/Plaza/Path/Dirt`, `WH_ForestGrass/DeepForest`, `WH_MireMoss/JungleRuins`, `WH_CanyonSand/GoldSandstone`, `WH_BasaltTile/VolcanicCracks`, `WH_SnowStuds/RoyalIceTile`).
  - `WildHunterLobbyMap` rebuilt (`build_lego_lobby.luau`) with zero checkerboard moiré.
- **Unpacked Staging Note**: `assets/meshes/StageTutorial/TutorialBoss.zip` is already staged in workspace for Track 3 (`Buff Chick`).

---

## 3. Codex Roadmap (Execute Sequentially: Track 1 → 2 → 3)
1. **Track 1 — Biome Vegetation/Decor 3D Props & Lobby/B15F Hero Landmarks (`Blender MCP` → Studio Import `Upload ON / Single Mesh OFF` → `normalize_env_prefabs.luau` → `TASK-133`)**:
   - **Batch 4 (Zone 2–5 Vegetation/Decor)**: `Env_Mire_Props` (giant glow mushroom + willow stump), `Env_Canyon_Props` (cactus + carved obelisk), `Env_Volcanic_Props` (obsidian spire + forge anvil), `Env_Frost_Props` (ice spire + snow pine).
   - **Batch 5 (Hero Landmarks)**: `Env_Lobby_BluePortalFountain`, `Env_Lobby_GuildPavilion`, `Env_B15_PomeranianCrownMonument`.
   - **`TASK-133`**: Wire per-biome vegetation/decor in `LegoTerrainRules.computeDungeonPropPlacements` + `DungeonRuntimeAdapter`, plus Lobby/B15F landmarks in `build_lego_lobby.luau` / `DungeonRuntimeAdapter`.
2. **Track 2 — Arena Floor Runes (5× `1024×1024` Low-Contrast Transparent PNG) & Core 2D Motif Icons (`CMN_07..10`)**:
   - Generate `assets/textures/runes/arena_rune_zone1~5.png` → upload to Roblox Cloud → **`TASK-134`** (flat Decal at `originY + 0.01`, low contrast so red telegraphs stay 100% readable).
   - Generate Dumbbell/Protein icons (`CMN_07..10` in `docs/Dungeon_Art_Production_Master.xlsx`) → pack via `scripts/sync-content.ps1 -AtlasesOnly`.
3. **Track 3 — Characters & Monsters (`Tutorial Buff Chick` + `Stage 2~15`)**:
   - Inspect/import `assets/meshes/StageTutorial/TutorialBoss.zip` → `ServerStorage.Prefabs.Tutorial/Boss` (attach Studio `RigidConstraint` tail) + verify Tutorial arena.
   - Stage 2–15 Bosses (watertight tailless A-pose 3-views → Tripo3D → Studio tail) & Mobs (`RigWrap` R15 + 1 shared bare animal head/stage via `Head(T=1)+WeldConstraint` + `585×559` Classic Shirt/Pants + Studio MCP weapons), strictly matching `ServerStorage.Prefabs.Stage1`.

---

## 4. Open Watchlist & Guardrails
- **Track 1 Studio blocker**: Approve `D:\WildHunter\assets\meshes\env` in Studio MCP upload directories. Resume Batch 4 then 5 (7 GLBs, 51 meshes). Normalize, rebuild lobby, inspect, clean previews and save before Track 2.
- **Studio MCP**: Built-in `generate_material` currently fails with `MaterialGenTool:232` plugin bug; use `scripts/build_floor_materials.py` + `upload_image` instead. Always remove temp preview folders before `save_place`.
- **Verification**: Always pass `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` (exit 0) and sync `docs/Dungeon_Art_Production_Master.xlsx` via `python -B scripts/build_dungeon_art_master.py`. Never `git push` without user instruction.
- **Pending Doc Sync**: `docs/DATA_SCHEMA.md` (Schema v5 optional fields, `WeaponItemDataSheet`, `DungeonDataSheet` biome cols) — batch update later.
- **SFX**: `stable-audio-open-1.0` on hold (low quality; scripts kept).
