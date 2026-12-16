# Cursor + Roblox Studio MCP Prompt: 케이지 중단 평면 이펙트 제거 & Lv.5 목각인형 무표정 원목 머리·A-Pose 교정

이 문서는 스크린샷 검증에서 발견된 2가지 3D 프리팹 문제를 **Roblox Studio MCP**로 즉시 수정·검증·저장하기 위한 실행 프롬프트입니다.
> 참고: **케이지 손 높이(`케이지높이.png`)**는 코드 측([CageCarryRules.luau](file:///d:/WildHunter/src/ReplicatedStorage/Shared/Rules/CageCarryRules.luau), [IdleLoopAdapter.luau](file:///d:/WildHunter/src/ServerScriptService/Server/Adapters/IdleLoopAdapter.luau))에서 이미 `UpperTorso` 머리 꼭대기 `+0.12` 스터드(`~2.02` 스터드, 기존 `3.3` 대비 약 `1.28` 스터드 하향)로 수정 완료되었습니다. 아래 스크립트에서 `CaptureCage_G1..G5`의 `CarryGrip` 위치가 바닥 최하단(`boxMinY`) 정중앙에 정확히 있는지도 함께 검증합니다.

## 수정 대상 2건

1. **`CaptureCage_G1..G5` 중단 평면 이펙트 제거 (`의문의이펙트면.png`)**:
   - 현재 `CaptureCage_G4` (및 다른 등급 케이지) 안쪽 중간 높이에 시안색으로 가로지르는 **납작한 사각형 평면 파트**(내부를 가로막는 Neon 판/MidBand/EnergyPlane 등)가 들어 있어 둥근 발광 구체 외에 어색한 수평 면이 보입니다.
   - `CaptureCage_G1..G5` 5종 전체를 전수 검사하여 **케이지 내부를 가로지르는 납작한 수평 면 파트를 모두 제거**하고, 케이지 내부에는 **작은 둥근 발광 구체(`Shape = Enum.PartType.Ball`) + `Smoke`/`Aura` `ParticleEmitter` + `PointLight`**만 남깁니다. (바깥쪽 테두리 장식 프레임이 있다면 속이 100% 뚫린 얇은 외곽 막대만 유지)
   - 동시에 5종 모두 `CarryGrip` Attachment가 케이지 바운딩박스 최하단(`boxMinY`) 정중앙에 정확히 위치하는지 확인·교정합니다.

2. **`TrainingDummy_Lv5` 눈·코·입 완전 제거 & 양팔 내린 A-Pose (`Level5.png`)**:
   - `generate_avatar` (`pipelineName = "npc"`)가 NPC 얼굴을 강제 생성해 Lv.5 목각인형 머리에 눈·코·입이 들어가 있고, 양팔이 거의 T-Pose에 가깝게 넓게 벌어져 있습니다.
   - **현재 Lv.5의 몸통·어깨 보호대·가슴 과녁·나무 관절·다리는 유지**한 채:
     - **얼굴(눈·코·입) 100% 물리적 제거**: 기존 사람 얼굴 `Head` 메시를 제거하고, `ServerStorage.Prefabs.TrainingDummy_Lv1`의 **얼굴 없는 매끈한 원목 머리(`Head`)**를 복제해 `Lv5` 머리 위치/크기/따뜻한 원목 톤에 맞춰 `Neck` `Motor6D`로 연결합니다 (`FaceFrontAttachment`·`UI_Overhead` 유지, `Decal`/`SurfaceAppearance`에 눈·코·입이 없음을 보장).
     - **양팔을 더 내린 자연스러운 A-Pose**: `LeftShoulder`와 `RightShoulder` `Motor6D.C0`의 Z축 roll 각도를 몸통 쪽으로 `28°` 안쪽으로 회전시켜 팔이 차분하게 내려온 A-Pose로 저장합니다 (`Lv1`/`Lv2` 목각인형과 나란히 `screen_capture`로 비교 검증).

---

## Cursor 복붙용 실행 프롬프트 (Roblox Studio MCP)

> 권장 모델: **`Grok 4.7 High`** (Roblox Studio가 프로젝트 열린 상태여야 합니다)

```text
You are running Roblox Studio MCP tools to fix two prefab visual issues defined in `docs/prompts/CURSOR_MCP_FIX_CAGE_PLANE_AND_DUMMY_LV5.md`:
(1) Remove the flat glowing horizontal plane/plate sitting across the middle interior of `ServerStorage.Prefabs.CaptureCage_G1..G5` (keep only a clean small spherical glowing core `Ball` + `Smoke`/`Aura` particles + `PointLight`, and verify `CarryGrip` sits flush at exact bottom-center `boxMinY`).
(2) Remove the human face (eyes/nose/mouth) from `ServerStorage.Prefabs.TrainingDummy_Lv5` by replacing its `Head` with a completely faceless carved oak wooden head (cloned from `TrainingDummy_Lv1.Head` or clean smooth wooden MeshPart/Part matching Lv5's wood color, zero face texture/decal) and lower both arms (`LeftShoulder` / `RightShoulder` `Motor6D.C0`) inward by ~28 degrees into a relaxed downward A-pose matching `TrainingDummy_Lv1..Lv4`.

Execution steps:
1. Call `list_roblox_studios` to get the active `studio_id`.

2. **Fix 1 — Audit & Clean `CaptureCage_G1`..`CaptureCage_G5` (`execute_luau`)**:
   - Inspect every `BasePart` inside `ServerStorage.Prefabs.CaptureCage_G1`..`CaptureCage_G5` and log each part's `Name`, `ClassName`, `Shape`, `Material`, `Size`, `Transparency`, and local Y relative to `CageCore`.
   - Destroy any interior horizontal flat plane/plate/slab part that spans across the inside of the cage (for example: any `Neon`/`ForceField`/`Glass`/translucent `Block` or flat `Cylinder` part inside the cage whose X and Z size are both `>= 1.0` studs while `Size.Y <= 0.6` studs and is NOT the bottom pedestal/base plate near `boxMinY`, or any part named like `EnergyPlane`, `MidPlate`, `AuraPlane`, `RunePlane`, `CorePlate`, `GlowPlane`, `EnergyDisk`, `MidBand` that fills the interior rather than hugging the outer perimeter).
   - Ensure each cage `G1..G5` has ONLY a clean small glowing sphere (`Part` with `Shape = Enum.PartType.Ball`, `Material = Enum.Material.Neon`, diameter `0.65..0.95` studs, `Transparency = 0.15..0.25`, `CanCollide = false`, `CanTouch = false`, `CanQuery = false`, `CastShadow = false`) at the interior center, plus `VFX_Origin` (`Smoke` + `Aura` `ParticleEmitter` + `PointLight(Shadows = false)`).
   - Recompute each cage's bounding box (`GetBoundingBox()`) and place `CarryGrip` Attachment under `PrimaryPart` (`CageCore`) at the exact bottom-center (`WorldPosition = Vector3.new(boxCf.Position.X, boxCf.Position.Y - boxSize.Y * 0.5, boxCf.Position.Z)`, `CFrame` rotation = identity) so `IdleLoopAdapter` seats the cage base flush directly on top of the player's hands!
   - Also place `UI_Overhead` at `boxMaxY + 0.55`.

3. **Fix 2 — Faceless Wooden Head & Relaxed Downward A-Pose on `TrainingDummy_Lv5` (`execute_luau`)**:
   - Keep `TrainingDummy_Lv5`'s existing wooden torso, leather/bronze armor pad, bullseye chest target, wooden joints, arms, legs, and `Post`.
   - Inspect `TrainingDummy_Lv5.Head` and `TrainingDummy_Lv1.Head`:
     * Clone `TrainingDummy_Lv1`'s faceless wooden `Head` (stripping any `Decal`, `Face`, or facial texture) and size/tint it to match `TrainingDummy_Lv5`'s warm oak wood color and head scale, OR if `Lv1.Head` has any facial features, build a clean smooth rounded-block/beveled faceless oak `Part`/`SpecialMesh` wooden mannequin head (`Material = Enum.Material.Wood`, warm oak color matching `Lv5.UpperTorso`, zero eyes/nose/mouth).
     * Preserve `Neck` `Motor6D` (`Part0 = UpperTorso`, `Part1 = newHead`), `Head.FaceFrontAttachment` (with local `Position.Z < 0` for `-Z` front), and all non-colliding physics flags (`Anchored = false`, `CanCollide = false`, `CanTouch = false`, `CanQuery = false`, `Massless = true`).
     * Destroy the old human-faced `Head`.
   - Lower both arms from wide T-pose into a relaxed downward A-pose:
     * Inspect `LeftShoulder` and `RightShoulder` `Motor6D.C0` in `TrainingDummy_Lv5` and compare arm hang angles against `TrainingDummy_Lv1` / `TrainingDummy_Lv4`.
     * Rotate `LeftShoulder.C0` and `RightShoulder.C0` downward toward the torso by ~25–32° (verify sign in world space so BOTH `LeftHand` and `RightHand` move LOWER in Y and CLOSER to the hips in X — confirm `LeftHand.Position.Y` and `RightHand.Position.Y` actually drop toward mid-thigh/hip height, NOT upward!).
     * Keep `FrontYawDeg` valid so `TrainingDummy_Lv5` faces straight `-Z` (chest bullseye toward camera).

4. **Visual Verification (`screen_capture`)**:
   - Temporarily clone `CaptureCage_G4` (plus `G1..G5`) and `TrainingDummy_Lv5` alongside `TrainingDummy_Lv1` in Workspace facing the camera.
   - Capture screenshots with `screen_capture` verifying:
     * Zero horizontal glowing plane inside `CaptureCage_G4` (and all `G1..G5`) — only clean hollow bars + small spherical core + particles.
     * `TrainingDummy_Lv5` has a 100% smooth faceless wooden head (no eyes/nose/mouth) and relaxed downward A-pose arms matching `Lv1`.
   - Remove the temporary preview clones.

5. Call `save_place` and report:
   - List of removed interior plane parts per `CaptureCage_G1..G5` and confirmed `CarryGrip` bottom-center Y,
   - Confirmation of `TrainingDummy_Lv5` faceless head swap and before/after hand Y drop for the downward A-pose,
   - Confirmation that `save_place` succeeded.
```
