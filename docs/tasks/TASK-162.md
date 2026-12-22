# TASK-162 — Stage 2–13 Dedicated Boss Normalization & Table Registration

- **Owner**: Antigravity
- **Status**: DONE (`scripts/verify.ps1` exit 0, 95 files / 862/862 PASS)
- **Pillar**: BossHunting / IdleGrowth

## 1. Goal
Normalize `Workspace.boss2`..`Workspace.boss13` in Roblox Studio Edit into `ServerStorage.Prefabs.Stage2`..`Stage13/Boss` (height 20 studs, `HumanoidRigDescription`, `Animator`, rear `Tail` socket + `RigidConstraint`), and register Boss IDs `102`–`113` across all gameplay Excel sheets, localization, and art master while keeping B14F/B15F safely on `101` until `boss14`/`boss15` are imported.

## 2. Scope & Files
- `scripts/studio/normalize_stage_bosses.luau`
- `src/ReplicatedStorage/Shared/Table/{MonsterDataSheet,BossPartDataSheet,BossPatternDataSheet,EggDataSheet,AccessoryDataSheet,DungeonDataSheet}.xlsx` + synced `.txt`
- `src/localization/WildHunter.csv` + synced `WildHunter.rojo.csv` & `LocalizationKeys.luau`
- `docs/Dungeon_Art_Production_Master.xlsx` (update `02_Boss_Monsters` status for `Stage2`..`Stage13`)
- `tests/unit/DungeonTableLoader.spec.luau` (update floor `2..13` boss ID assertions + add B2–B13 coverage)
- Studio Edit: `ServerStorage.Prefabs.Stage2..13/Boss`

### Out of Scope
- `Stage14`/`Stage15` boss ID switch (remain `101` until `boss14`/`boss15` are imported).
- Save schema changes, Studio cloud publish, git commit/push.

## 3. Acceptance Criteria
- All 12 `ServerStorage.Prefabs.Stage2..13/Boss` models pass height (`~20` studs), 52 Mixamo bones, 19 `HumanoidRigDescription` bone refs, `Animator`, `Tail` socket + `RigidConstraint`, and test `GymTails` attachment / Pen tail stripping.
- `scripts/sync-content.ps1 -TablesOnly` and `-LocalizationOnly` succeed cleanly.
- `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0`.
