# Cursor + Roblox Studio MCP Prompt: 목각인형 Lv.1·Lv.2 시안 수정 & Lv.1..10 정면 방향 통일

이 문서는 **항목 8(목각인형 1·2단계를 시안 [목각인형1~10.png](file:///d:/WildHunter/Concept/목각인형1~10.png)과 동일하게 수정)**과 **항목 5(`TrainingDummy_Lv1..10` 전체 정면 방향 `-Z` 통일 및 `VFX_Origin`/`UI_Overhead` 점검)**를 Roblox Studio MCP로 일괄 실행하기 위한 프롬프트입니다.

> 코드 측 기본값(`LobbyLayoutRules.DEFAULT_DUMMY_FRONT_YAW_DEG = 0` + `FaceFrontAttachment` 자동 보정)은 이미 반영되어 있습니다. 아래 프롬프트를 Studio가 열린 상태에서 Cursor에 붙여넣어 실행하세요. (권장 모델: **`Grok 4.7 High`**)

## 시안 기준 핵심 디자인 체크포인트 (`Concept/목각인형1~10.png`)
- **`TrainingDummy_Lv1` (LV.01 — Basic Wood / 기본 목각)**:
  - 밝은 참나무(Light Oak) 각진 Roblox R15 블록형 목각 인형
  - **얼굴 없는 매끈한 둥근 사각 원목 머리**, 불필요한 갑옷·끈·장식 일체 없음
  - 가슴 정면 중앙에 **짙은 갈색 2중 원형 과녁(bullseye)** 도색
  - 따뜻한 원목 나뭇결 텍스처, 중립 A-포즈 (바닥 받침대는 스크립트로 별도 부착)
- **`TrainingDummy_Lv2` (LV.02 — Rope Reinforced / 로프 보강)**:
  - Lv.1과 동일한 각진 원목 R15 실루엣 기반 + **두꺼운 마 밧줄(Hemp Rope)**을 양 어깨·양 팔뚝·허리·양 허벅지/정강이에 단단히 감아 보강
  - 몸통 하단과 무릎에 **기워 붙인 삼베/황마 천 패치(burlap cloth patches)**와 못/바느질 자국
  - 가슴 정면에 **선명한 적갈색 십자 조준선 + 2중 원형 과녁** 도색, 얼굴 없는 원목 머리

---

## Cursor 복붙용 실행 프롬프트 (Roblox Studio MCP)

```text
You are running Roblox Studio MCP tools to remake `TrainingDummy_Lv1` and `TrainingDummy_Lv2` in WildHunter to closely match the concept art (`Concept/목각인형1~10.png`), and to audit/unify the front-facing axis (`-Z` LookVector) and required attachments across all `TrainingDummy_Lv1..10` prefabs in `ServerStorage.Prefabs`.

Execution steps:
1. Call `list_roblox_studios` to get the active `studio_id`.
2. Regenerate `TrainingDummy_Lv1` and `TrainingDummy_Lv2` in parallel using `generate_avatar` (`pipelineName = "npc"`, `dynamicHead = false`, `r15Plus = false`, `async = true`):
   - `TrainingDummy_Lv1`:
     `Stylized fantasy RPG basic wooden training dummy, minimalist carved light oak blocky Roblox R15 humanoid figure, completely smooth faceless rounded-block wooden head, simple dark brown painted concentric archery bullseye target centered on the flat wooden chest, clean warm light-oak wood grain texture with zero armor, zero rope, and zero clothing, standing upright in neutral A-pose facing straight forward, no pedestal or base stand under feet, clean game-ready asset`
   - `TrainingDummy_Lv2`:
     `Stylized fantasy RPG rope-reinforced wooden training dummy, carved warm oak blocky Roblox R15 humanoid figure wrapped tightly with thick braided hemp ropes around shoulders, forearms, waist, and shins, stitched burlap cloth patches nailed onto the lower torso and knee, bold reddish-brown painted bullseye target with crosshair lines centered on the wooden chest, completely smooth faceless wooden head, zero metal armor, standing upright in neutral A-pose facing straight forward, no pedestal or base stand under feet, clean game-ready asset`
   - Wait via `wait_job_finished` until both complete.
   - Fallback: If either fails or has broken blocky R15 proportions, retry that tier once with `generate_mesh` (`segmentation = "none"`, `size = { x = 3.5, y = 5.2, z = 2.0 }`, `async = true`) followed by `auto_setup_avatar` (`setup_type = "Development"`, `r15_plus = false`, `decal_to_dynamic_head = false`, `enable_additional_head_processing = false`, `async = true`).
3. Run a single `execute_luau` normalization & audit script in Roblox Studio that:
   - Normalizes the newly generated `TrainingDummy_Lv1` and `TrainingDummy_Lv2`:
     * Renames cleanly to `TrainingDummy_Lv1` and `TrainingDummy_Lv2`.
     * Destroys any `Humanoid`, `Script`, `LocalScript`, `ModuleScript`, `Sound`, or `ForceField` descendants.
     * Ensures `AnimationController` + `Animator` directly under each model.
     * Normalizes height to ~5.2 studs via `Model:ScaleTo(...)` and sets `Model.PrimaryPart = HumanoidRootPart` (`Transparency = 1`, `Anchored = true`, `CanCollide = false`).
     * Sets all other R15 parts to `Anchored = false`, `CanCollide = false`, `CanTouch = false`, `CanQuery = false`, `Massless = true`.
     * Creates a square wooden pedestal `Part` named `Post` (`Size = Vector3.new(2.2, 0.35, 2.2)`, `Material = Enum.Material.Wood`, `Color = Color3.fromRGB(168, 128, 78)`, `Anchored = true`, `CanCollide = false`) flush under the lowest foot Y centered on `HumanoidRootPart` XZ.
     * Moves both into `game:GetService("ServerStorage"):FindFirstChild("Prefabs")`, replacing the old `TrainingDummy_Lv1` and `TrainingDummy_Lv2`.
   - Audits ALL 10 prefabs (`TrainingDummy_Lv1` through `TrainingDummy_Lv10`) inside `ServerStorage.Prefabs`:
     * Ensures `VFX_Origin` (at `HumanoidRootPart` center) and `UI_Overhead` (at `HumanoidRootPart` `(0, 3.6, 0)`) `Attachment`s exist so `PrefabRegistry` logs zero missing-attachment warnings.
     * Inspects `Head.FaceFrontAttachment` local `Position.Z` (and `HumanoidRootPart.CFrame.LookVector`):
       - If standard `-Z` front (`FaceFrontAttachment.Position.Z < 0`), sets attribute `FrontYawDeg = 0` on the model.
       - If inverted `+Z` front (`FaceFrontAttachment.Position.Z > 0`), sets attribute `FrontYawDeg = 180` on the model.
     * Logs a concise 10-row audit table (`Prefab`, `Height`, `Motor6DCount`, `FaceFrontZ`, `FrontYawDeg`, `HasPost`, `HasAttachments`).
4. Temporarily clone `TrainingDummy_Lv1` and `TrainingDummy_Lv2` side-by-side in front of the camera in Workspace, capture a verification screenshot via `screen_capture` so the chest bullseye faces the camera, then remove the temporary preview clones.
5. Call `save_place` and report the 10-row audit results and confirmation that `save_place` succeeded.
```
