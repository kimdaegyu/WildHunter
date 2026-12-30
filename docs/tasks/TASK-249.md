# TASK-249: Boss Combat Redesign v3.2 Phase 4 — Studio In-Place KFS Baker, 3-Stage Casting Clip State Machine & 16-Boss Mixamo Clip Routing

- **Owner**: Antigravity (`Gemini Neon`)
- **Recommended Model**: Antigravity (`Gemini Neon`) — *pure pose/clip state-machine routing, Studio Command Bar KFS normalization tool, and server adapter animation integration*
- **Fallback Escalation**: N/A
- **Status**: DONE (1184/1184 tests, `scripts/verify.ps1` exit 0)
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Implement Phase 4 code & Studio tooling of [BOSS_COMBAT_REDESIGN_V3.md](../BOSS_COMBAT_REDESIGN_V3.md) (§5): create `scripts/studio/bake_inplace_kfs.luau` to strip XZ root motion (preserving Y height and 3D rotation) from Mixamo `KeyframeSequence`s before `HasARD = true` publishing, and wire the 3-stage casting state machine (`Windup/Cast_Charge_Loop -> Fire/Breath -> Exhausted_Tired`) plus 16-boss `Idle`/`Approach`/`N01`–`N10` clip routing with 100% safe fallbacks to currently published clips.

## 2. Scope & Files
### Create / Modify
- `scripts/studio/bake_inplace_kfs.luau` *(new Studio Command Bar utility)*
- `src/ReplicatedStorage/Shared/Rules/BossPoseRules.luau` *(3-stage cast routing, `N01`–`N10` + v3.2 signature Mixamo clip routing with safe fallbacks, `resolveBossIdleClip`, `resolveBossApproachClip`)*
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau` *(loop suffix coverage for `_Tired`/`_Heavy`/idle variants and boss-specific combat idle routing)*
- `tests/unit/BossPoseAndFeel.spec.luau` *(unit tests for 3-stage transitions, N01–N10 routing, tail-broken overrides, and 16-boss idle/approach routing with safe fallbacks)*

### Out of Scope (Do NOT touch)
- Do NOT edit `BossCombatFSM`, `BossMultiStageRules`, `BossGimmickRules`, `BossNeutralHabitRules`, or `BossTelegraphController` (completed in `TASK-246/247/248`).
- Do NOT replace `AssetId`s in `Boss.model.json` until the user imports & publishes the `.fbx` clips with `HasARD = true` on `Stage2/Boss` in Roblox Studio.

## 3. Acceptance Criteria (Automated Tests Only)
- [ ] `scripts/studio/bake_inplace_kfs.luau` cleanly strips XZ root translation on `LowerTorso`/`Hips`/`HumanoidRootPart` while preserving Y and rotation, with Undo support via `ChangeHistoryService`.
- [ ] `BossPoseAndFeel.spec.luau` verifies 3-stage casting transitions (`P046`, `P056`, `P014`, `P023`, `N06`, `N08`, `P002_Magma`, `P044_Hyper`), `N05` tail-broken hip-shove clip, and 16-boss `Idle`/`Approach` routing with non-empty published fallbacks.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + Excel/Localization checks + all `lune` tests).
- [ ] Zero Roblox engine globals inside `Shared/Rules/`.
