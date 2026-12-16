# TASK-084: 10-Tier R15 Training Dummy Prefab Integration (`TrainingDummy_Lv1..10`)

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: Idle

## 1. Goal (1-2 sentences)
Extend Training Dummy prefab resolution from 5 tiers to all 10 levels (`TrainingDummy_Lv1..10`), preserve unanchored R15 `Motor6D` articulation when mounting authored dummy prefabs in `LobbyWhiteboxAdapter.setPlotDummyTier`, and drive the mounted prefab's `Motor6D` joints during 3-stage hit-spin reactions in `LobbySignboardController`.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/PrefabContractRules.luau`
- `src/ServerScriptService/Server/Adapters/LobbyWhiteboxAdapter.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/LobbySignboardController.client.luau`
- `tests/unit/PrefabContractRules.spec.luau`

### Out of Scope (Do NOT touch)
- `ConstDataSheet.xlsx`, `FacilityUpgradeDataSheet.xlsx`, `DataConfig.luau`, or Pen fence 5-tier prefabs (`PenFence_Lv1..5`).
- Running Roblox Studio MCP generation inside this code-only ticket (asset creation is handled separately via `docs/prompts/CURSOR_MCP_DUMMY_10TIERS.md`).
- Orbit math, camera focus, or cage systems.

## 3. Reference (Optional — KDS Reuse)
- Follow existing R15 rig handling in `src/StarterPlayer/StarterPlayerScripts/Client/PenWorldController.client.luau` (only `HumanoidRootPart`/pedestal anchored; limbs `Anchored = false`, `Massless = true`, `CanCollide = false`).

## 4. Specification & Data Contracts

### 4.1 10-Level Prefab Contract (`PrefabContractRules.luau`)
1. In `PrefabContractRules.expectedManifest()`:
   - Register `TrainingDummy_Lv1` through `TrainingDummy_Lv10` (`for level = 1, 10 do add("TrainingDummy_Lv" .. level, "TrainingDummy") end`).
   - Keep `PenFence_Lv1..5` and `CaptureCage_G1..5` unchanged.
2. In `PrefabContractRules.resolveDummyPrefabName(dummyLevel: number): string`:
   - Map `dummyLevel` 1:1 clamped to `1..10`:
     ```luau
     local level = if isFinite(dummyLevel) and dummyLevel >= 1 then math.clamp(math.floor(dummyLevel), 1, 10) else 1
     return "TrainingDummy_Lv" .. level
     ```
   - Handle `0`, negative, `NaN`, `Inf` safely (fallback to `"TrainingDummy_Lv1"`), and `> 10` clamped to `"TrainingDummy_Lv10"`.

### 4.2 Articulated R15 Prefab Mounting (`LobbyWhiteboxAdapter.luau`)
**Root Cause Being Fixed**: Currently `setPlotDummyTier` calls `PrefabRegistry.clone(desired, "TrainingDummy", { anchored = true })`, which anchors every R15 limb `MeshPart` inside the prefab and freezes all `Motor6D` hit-spin animations!
1. In `LobbyWhiteboxAdapter.setPlotDummyTier(slotIndex: number, dummyLevel: number)`:
   - Always update `plot:SetAttribute("DummyLevel", dummyLevel)`.
   - Resolve `prefabName = PrefabContractRules.resolveDummyPrefabName(dummyLevel)`.
   - When `PrefabRegistry.has(prefabName)` is true:
     - Clone with `{ anchored = false }` (NOT `{ anchored = true }`).
     - Strip any stray `Humanoid` or `LuaSourceContainer` inside the cloned visual (safety guard).
     - Ensure an `AnimationController` + `Animator` exists on `visual` if any `Motor6D` is present.
     - Determine if `visual` is rigged (`visual:FindFirstChildWhichIsA("Motor6D", true) ~= nil`) and find its root (`visual.PrimaryPart` or `visual:FindFirstChild("HumanoidRootPart", true)`).
     - For every `BasePart` descendant of `visual`:
       - `part.CanCollide = false`
       - `part.CanTouch = false`
       - `part.CanQuery = false`
       - If `rigged and root ~= nil`:
         - Anchor ONLY `part == root` or `part.Name == "Post"` (pedestal); set all other limb/armor parts `Anchored = false`, `Massless = true`.
       - Else (unrigged static fallback prefab):
         - `part.Anchored = true`.
     - Align `visual` cleanly onto the dummy's floor/mount frame:
       - Compute `mountFrame = getDummyMountFrame(plot, dummy)` (which uses the ground-snapped `DummyAnchor` or `Post` surface Y from `TASK-083`).
       - Position `visual` so its lowest visual bounding box point (feet/pedestal bottom) sits flush at `mountFrame.Position.Y` and faces the same forward direction (`mountFrame - mountFrame.Position`).
     - Hide whitebox R15 dummy parts (`setDummyWhiteboxVisible(dummy, false)`) while keeping the whitebox `TrainingDummy.HumanoidRootPart` (with `DummyAnchor` & `DummyUpgradeAnchor`) untouched so auto-train radius, camera subject, and overhead upgrade `BillboardGui` continue working seamlessly across tier swaps!
   - When `PrefabRegistry.has(prefabName)` is false:
     - Fall back gracefully to the whitebox R15 dummy (`setDummyWhiteboxVisible(dummy, true)`).

### 4.3 Drive Mounted Prefab `Motor6D` Joints (`LobbySignboardController.client.luau`)
1. In `applyDummyPose(dummy: Model, pose: DummyReactionRules.DummyPoseSample)` and `stepDummyReaction`:
   - Check if `dummy:FindFirstChild("DummyPrefabVisual")` exists and is a `Model`.
   - Set `animTarget = if prefabVisual ~= nil and prefabVisual:IsA("Model") then prefabVisual else dummy`.
   - Play optional `Dummy_HitSpin_01..03` clip via `AnimationDriver.playClip(animTarget, ...)` and apply `Motor6D.Transform` (`Root`, `Waist`, `Neck`, `LeftShoulder`, `RightShoulder`) onto `animTarget`!
   - When `DummyPrefabVisual` is swapped (e.g. player upgrades dummy Lv.1 -> Lv.2 while standing next to it), `applyDummyPose` automatically targets the new model on the next frame with zero errors.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/PrefabContractRules.spec.luau` verifies `TrainingDummy_Lv1..10` are all present in `expectedManifest()` and `resolveDummyPrefabName` maps `1..10` 1:1 (plus clamps `0`, `-5`, `NaN`, `99`).
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + `lune`).
- [x] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.

## 7. Result
`verify.ps1` PASS 582/582 (74 files). `expectedManifest()` lists `TrainingDummy_Lv1..10` (32 prefabs). Levels map 1:1 and clamp to that range. Mounted dummy prefabs keep only the root and `Post` anchored so `Motor6D` hit-spins play on `DummyPrefabVisual`. Pen fences stay 5 tiers.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-084.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope.
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files and test summary concisely.
```
