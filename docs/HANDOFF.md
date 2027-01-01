# WildHunter — Lightweight Agent Handoff (`Codex ↔ Cursor`)

> **갱신 규칙 (토큰 절약)**: 매 티켓마다 갱신하지 않습니다. **오케스트레이터 전환(`Antigravity ↔ Codex`) 시**, 또는 **SSOT 문서 미반영 사항 / Studio 미해결 이슈가 생겼을 때만** 이 문서를 55줄 이내로 유지하며 덮어씁니다.
> 과거 상세 원장(`TASK-050`~`TASK-128`): `docs/archive/CURSOR_SOLO_LEDGER_050_128.md` · Gymnimals 상세 기록(`TASK-155`~`160`): `docs/tasks/GYM-STATUS.md`

---

## 1. Current Snapshot
- **Last Updated**: `2027-01-02` (Orchestrator Switched: **Antigravity → Codex**, **Codex + Cursor only** mode)
- **Active Orchestrator**: **Codex** (sole orchestrator; Antigravity paused due to token exhaustion. Routes routine Luau via copy-paste handoff to Cursor `Grok 4.7 High`, and handles complex cross-system code, retries, and 2D/3D art/Studio MCP directly per `AGENTS.md`).
- **Latest Completed Tickets**: `TASK-133` ~ `TASK-162` (`DONE`, `scripts/verify.ps1` exit `0`, 95 files / **862/862 PASS**) — `TASK-160` on `main` (`cbe7590`), `TASK-161`~`162` local uncommitted.
- **Active Ticket**: None (Next ticket: `TASK-163`).
- **Roblox Studio Cloud Place**: `와일드 헌터 (placeId: 94325734099221)` — `GymTails` 4종 + `Stage2..13/Boss` 12종 Edit 정규화 완료 (별도 클라우드 저장/게시 미실행).

---

## 2. Completed Milestones (`TASK-133` ~ `TASK-160`)
- **Landmarks, Runes & Motifs (`TASK-133`~`134`, `8cfef80`)**: Batch 4–5 env GLBs (Zone 2–5 props, Lobby Fountain/Pavilion, B15F Pomeranian Crown), Arena Floor Runes (`arena_rune_zone1~5.png`), `GymMotifs` atlas (`CMN_07..10`).
- **Stage 2–15 Prep & Environment Overhaul (`TASK-135`~`149`, `e95adae`~`709dcab`)**: Studio F7 `SetHunterLevel` cheat, Stage 2–15 mob rows (`201`~`1511`) & 2D refs (`assets/MonsterImage/Stage1..15`), biome shores/bridges/ground details/scenery boxes/lobby garden, visible water/lava flow (`WaterFlowController`), 15-floor review (`docs/ENVIRONMENT_REVIEW.md`).
- **Dungeon Follow-ups (`TASK-150`~`154`, `cbe7590`)**: Portal return cleanup + persistent dungeon Shrine Buff, continuous mob chase around cover, bridge/boss-gate dedup, volcanic lighting & water contrast, B1F–B15F rear bypass bridge (`RearBridge`).
- **Gymnimals Pen & Boss Presentation (`TASK-155`~`160`, `cbe7590`)**:
  - `PenCollisionRules` (75% radius-sum soft XZ separation, 10 tests); Pen extended `100→130` studs (width 50, fixed entrance/dummy/slots) with `PenWorkout_Dumbbell1..4` & `PenWorkout_Squat1..3`.
  - Floor/grade/species boss scaling + hit radius, `GymTails` 4 profiles (`Round`/`Straight`/`CurlUp`/`Droop`, stripped on tame), species-locked boss cages (`504`/`505`, `503` odds preserved).
  - Benchpress removed → dual-dumbbell intro cutscene & server encounter/reset sync (`BossCutsceneDataSheet`, `BossAnimationDataSheet`).
  - Cosmetic Pen workouts from Lv1 (1 dumbbell + 1 squat concurrent, 16s approach, 5–10 / 10–20 reps, 30–60s rest, local SFX, full cleanup on retrieve/dismantle/upgrade/rejoin).
- **Pen Collision & Squat Polish (`TASK-161`, local)**: Smooth per-frame priority yielding (`resolveSmooth` + `steerTarget`: `fixed` > larger size > earlier `SpawnOrder`, lateral sidestep instead of 10 Hz push-back jitter) + rest-pose-cached `PenWorkoutRules.squatPose` fixing squat foot-sinking (`deltaY ≈ 0.0001`).
- **Stage 2–13 Dedicated Bosses (`TASK-162`, local)**: Normalized `Workspace.boss2..13` → `ServerStorage.Prefabs.Stage2..13/Boss` (`scripts/studio/normalize_stage_bosses.luau`: 20-stud height, 19-bone `HumanoidRigDescription`, `Animator`, raycast-fitted `Tail` socket) + registered `102`–`113` across all 6 Excel sheets, 60 EN/KO loc keys, and `PrefabContractRules` manifest (`92` entries).

---

## 3. Next Work Candidates (`TASK-163+`)
1. **B14~B15 Dedicated Boss Registration (`boss14` Mammoth, `boss15` Pomeranian)**: Currently B14F/B15F safely stay on `101`. Once `Workspace.boss14`~`15` are imported, run `scripts/studio/normalize_stage_bosses.luau` for `14..15` and register `114`–`115` (`Egg 518–519`, `Acc 3137–3142`, `Stage14..15/Boss` manifest).
2. **Pen Gym Theme Visual Overhaul**: Replace `PenFence_Lv1..10` design (refs: `울타리크기증가.png`, `울타리덤벨.png`) while preserving entrance, cage slots, `130`-stud depth, and `PenWorkout_*` anchors.
3. **Optional Asset Polish**: Upload dedicated `Boss_Gym_Idle_Squat` clip (auto-overrides current Mixamo articulated squat); track remaining `TODO` art entries in `docs/Dungeon_Art_Production_Master.xlsx` (`03_Field_Mobs`, `Env_BossGate_Zone1_Forest`).

---

## 4. Open Watchlist & Pending User Playtests
- **Art workbook drift** — The checked-in `docs/Dungeon_Art_Production_Master.xlsx` is authoritative. A full rebuild with `scripts/build_dungeon_art_master.py` differs in 113 existing `02_Boss_Monsters` cells and omits `06_Field_Armory`. Reconcile both before regenerating.
- **Studio field attacks** — Cloud save 213 contains five local R15 attack sequences in `LocalMonsterKFS` and eight `MonsterWeapon` models. Live animation IDs are pending. Verify hand poses and touchdown visuals after sheet binding. No live publish.
- **SSOT Drift (`TASK-268`)**: `docs/DATA_SCHEMA.md` still lists `PenBossScale` = `0.50, 0.55, 0.60, 0.675, 0.75`; `GradeDataSheet` now uses `0.40, 0.48, 0.56, 0.65, 0.75`.
- **SSOT Drift (`TASK-287`)**: Ticket lists G01 SFX Ids `99..103`, but `SoundDataSheet` Id `99` is already `Common`. Live rows are `BossProteinSpot/Gulp/Spit/Toss/Rage` at Ids `100..104`.
- **Studio watchlist (`TASK-274`/`TASK-275`)**: Per-species belt scale/Y-offset from TASK-274 are live. Measured wrist diameters `1.59`–`2.24` clamp to TASK-275's `1.45` cap, and the preview forward belt offset is not in the fit contract. Recheck wrist clearance, rear lumbar clipping, and buckle visibility on animated Pen companions.
- **Pending User Playtests (`docs/tasks/GYM-STATUS.md`)**:
  1. Tutorial → B1 → fresh instance (once per encounter/reset, no duplicate on re-entry) + B14/B15 framing, dual dumbbells & tail hitboxes.
  2. Tame cages `504`/`505` in Pen & Inventory (same species, grade scaling, grounding, tail stripped).
  3. Lv1 & Lv10 with 13 bosses (extended back/dummy/entrance/cages + 2-client workout sync, facing, hand/foot contact).
  4. Retrieve, dismantle, Pen upgrade & rejoin mid-workout (dumbbell restore & reservation release).
  *(Env review remaining in `docs/ENVIRONMENT_REVIEW.md`: 4P simultaneous traversal, real low-end mobile frame time.)*
- **Studio Prefabs & Rojo Policy**: `ServerStorage.Prefabs` is decoupled from `default.project.json` (`ServerStorage` has `"$ignoreUnknownInstances": true`) so Studio Cloud Place is the sole SSOT for 3D prefabs and Rojo reconnects never delete/overwrite `Stage2..15/Boss` or `GymTails`. Always remove temp previews before `save_place`.
- **Verification / Git**: Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` (exit `0`). If Selene API dump download fails offline, temporarily copy user `Local/selene/roblox.yml` cache to repo root without overwriting existing files. Never `git push` or publish without user instruction.
