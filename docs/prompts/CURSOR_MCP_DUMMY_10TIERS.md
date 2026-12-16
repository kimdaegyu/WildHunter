# Cursor + Roblox Studio MCP Prompt Pack: 10-Tier R15 Training Dummies (`TrainingDummy_Lv1..10`)

이 문서는 **Cursor에서 Roblox Studio MCP 서버와 통신**하여 시안 10종 목각인형(`TrainingDummy_Lv1` ~ `TrainingDummy_Lv10`)을 **AI 3D 메시 + R15 자동 리깅**으로 생성하고, `ServerStorage.Prefabs`에 게임 규격에 맞게 배치·저장하기 위한 실행 프롬프트입니다.

---

## 핵심 실행 전략 (실패율 최소화 & 속도 최적화)

1. **1차 파이프라인 — `generate_avatar` (`pipelineName: "npc"`, `dynamicHead: false`, `r15Plus: false`, `async: true`)**:
   - 텍스트 프롬프트만으로 **텍스처링된 3D 메시 + 표준 R15 리깅(`Root`, `Waist`, `Neck`, `LeftShoulder`, `RightShoulder` Motor6D)** 을 **한 번에** 생성합니다.
   - `generate_mesh` → `auto_setup_avatar` 2단계 대비 시간이 절반이며 리깅 실패율이 훨씬 낮습니다.
2. **자동 폴백 파이프라인 — `generate_mesh` + `auto_setup_avatar`**:
   - 만약 특정 레벨(예: 단순 블록형 `Lv1`)이 `generate_avatar`에서 실패하거나 비율이 어긋날 경우, **`generate_mesh` (`segmentation: "none"`, 받침대 없이 본체만 생성) → `auto_setup_avatar` (`setup_type: "Development"`, `r15_plus: false`, `decal_to_dynamic_head: false`, `enable_additional_head_processing: false`)** 로 대체합니다.
3. **받침대(`Post`) 분리 원칙**:
   - AI 생성 프롬프트에는 **바닥 사각 받침대를 포함하지 마세요** (발에 받침대가 붙으면 R15 다리 리깅이 깨집니다).
   - 생성·리깅 완료 후 `execute_luau` 후처리 스크립트로 모든 10종 발 아래에 통일된 목재 받침대(`Post`)를 부착합니다.
4. **배치 실행 (3~4개씩 병렬 `async: true`)**:
   - 10개를 한 번에 걸지 말고 **Batch 1 (`Lv1~3`) → Batch 2 (`Lv4~6`) → Batch 3 (`Lv7~10`)** 로 나누어 `async: true` 호출 후 `wait_job_finished`로 완료 대기하면 스튜디오 과부하 없이 안정적입니다.

---

## 10종 목각인형 영문 프롬프트 명세 (`LV.01` ~ `LV.10`)

공통 스타일 규칙 (모든 프롬프트에 적용):
- Stylized fantasy RPG wooden training dummy in blocky Roblox R15 humanoid proportions, standing in neutral A-pose, **NO wooden base platform or pedestal under the feet**, clean painted textures, symmetrical silhouette, game-ready asset.

| Prefab Name | Stage Name | `textPrompt` |
|---|---|---|
| `TrainingDummy_Lv1` | LV.01 Basic Wood | `Stylized fantasy RPG basic wooden training dummy, simple carved light oak blocky R15 humanoid figure, smooth rounded wooden head with no face, painted circular archery bullseye target on the wooden chest, clean warm wood grain texture, standing upright in neutral A-pose, no base stand under feet` |
| `TrainingDummy_Lv2` | LV.02 Rope Reinforced | `Stylized fantasy RPG wooden training dummy reinforced with thick hemp rope bindings wrapped around shoulders, arms, waist, and legs, stitched burlap cloth patches nailed onto the torso and knees, bold red-brown painted bullseye target on wooden chest, smooth faceless wooden head, blocky R15 humanoid proportions, standing upright in neutral A-pose, no base stand under feet` |
| `TrainingDummy_Lv3` | LV.03 Iron Banded | `Stylized fantasy RPG iron-banded wooden training dummy, dark oak blocky R15 humanoid body reinforced with riveted dark iron metal straps around head, chest, arms, and legs, carved X scar on wooden head, white painted bullseye target on chest with iron corner plates, heavy industrial medieval training dummy style, standing upright in neutral A-pose, no base stand under feet` |
| `TrainingDummy_Lv4` | LV.04 Beast Scout | `Stylized fantasy RPG beast scout wooden training dummy, carved oak R15 humanoid wearing tribal leather headband, rugged wolf fur shoulder pelt draped across upper chest with painted beast fangs motif on torso, leather belt and loincloth, rope-wrapped forearms and furry shin wraps, wild hunter tribe aesthetic, standing upright in neutral A-pose, no base stand under feet` |
| `TrainingDummy_Lv5` | LV.05 Hunter's Guard | `Stylized fantasy RPG hunter guard armored wooden training dummy, blocky R15 humanoid clad in bronze-tinted heavy leather and studded metal plate armor, horned bronze knight helmet over wooden head, spiked pauldrons, painted bullseye crest on armored breastplate, sturdy armored gauntlets and greaves, standing upright in neutral A-pose, no base stand under feet` |
| `TrainingDummy_Lv6` | LV.06 Ironwood Beast | `Stylized fantasy RPG ironwood beast wooden training dummy, dark hardwood blocky R15 humanoid with fierce carved wooden bear-beast mask helmet reinforced with iron band, heavy iron spiked shoulder pauldrons, diagonal leather chest harness straps, iron-banded dark wood legs and gauntlets, standing upright in neutral A-pose, no base stand under feet` |
| `TrainingDummy_Lv7` | LV.07 Beast Chieftain | `Stylized fantasy RPG beast chieftain armored training dummy, blocky R15 humanoid wearing fierce horned iron-and-bone beast warrior helmet, polished dark steel breastplate with target emblem, thick grey fur mantle and spiked steel pauldrons, iron chains wrapped around forearms and waist, armored steel greaves, standing upright in neutral A-pose, no base stand under feet` |
| `TrainingDummy_Lv8` | LV.08 Primal Runed | `Stylized fantasy RPG primal runed ancient wood training dummy, gnarled dark ironwood blocky R15 humanoid with bright glowing emerald green carved magical runes across chest, arms, legs, and horned wooden mask face, glowing green eyes, mossy bark spiked shoulders and dark iron spiked bracers, ancient forest golem dummy aesthetic, standing upright in neutral A-pose, no base stand under feet` |
| `TrainingDummy_Lv9` | LV.09 Beast Slayer | `Stylized fantasy RPG beast slayer training dummy, intimidating blocky R15 humanoid wearing massive horned monster skull helmet over dark ironwood body, jagged dark steel armor plates with bronze bone-spiked pauldrons, tattered beast hide fur waist pelts, iron chains and clawed gauntlets, apex monster hunter boss trophy aesthetic, standing upright in neutral A-pose, no base stand under feet` |
| `TrainingDummy_Lv10` | LV.10 Mythic Beast King | `Stylized fantasy RPG mythic beast king sovereign training dummy, regal obsidian-black and ornate gilded gold plate armor over blocky R15 humanoid frame, crowned multi-horned golden dragon-beast helmet with glowing amber eyes, radiant golden sun-bullseye crest on chestplate, massive gold-spiked royal pauldrons with fur trim, ornate gold-trimmed gauntlets and greaves, legendary endgame trophy aesthetic, standing upright in neutral A-pose, no base stand under feet` |

---

## Cursor 복붙용 실행 프롬프트 (Roblox Studio MCP)

아래 프롬프트를 Cursor 채팅에 그대로 붙여넣어 실행하세요. (모델: **`Grok 4.7 High`** 권장 — Studio가 열려 있어야 합니다.)

```text
You are running Roblox Studio MCP tools to create 10 R15 Training Dummy prefabs (`TrainingDummy_Lv1` through `TrainingDummy_Lv10`) for WildHunter, following `docs/prompts/CURSOR_MCP_DUMMY_10TIERS.md`.

Execution steps:
1. Call `list_roblox_studios` to get the active `studio_id`.
2. Generate the 10 R15 dummies in 3 parallel batches using `generate_avatar` with:
   - `pipelineName = "npc"`
   - `dynamicHead = false`
   - `r15Plus = false`
   - `async = true`
   - Exact `textPrompt` and `avatarName` (`TrainingDummy_Lv1` .. `TrainingDummy_Lv10`) from `docs/prompts/CURSOR_MCP_DUMMY_10TIERS.md`.
   - Batch 1: Lv1, Lv2, Lv3 -> wait via `wait_job_finished` until all 3 finish.
   - Batch 2: Lv4, Lv5, Lv6 -> wait via `wait_job_finished` until all 3 finish.
   - Batch 3: Lv7, Lv8, Lv9, Lv10 -> wait via `wait_job_finished` until all 4 finish.
   - Fallback: If any single `generate_avatar` job fails, retry that tier once with `generate_mesh` (`segmentation = "none"`, `size = { x = 3.5, y = 5.2, z = 2.0 }`, `async = true`) followed by `auto_setup_avatar` (`setup_type = "Development"`, `r15_plus = false`, `decal_to_dynamic_head = false`, `enable_additional_head_processing = false`, `async = true`).
3. After all 10 models exist in Workspace, run a single `execute_luau` normalization script in Roblox Studio that for each `TrainingDummy_Lv1`..`TrainingDummy_Lv10`:
   - Renames the rigged model cleanly to `TrainingDummy_Lv<N>`.
   - Destroys any `Humanoid`, `Script`, `LocalScript`, `ModuleScript`, `Sound`, or `ForceField` descendants.
   - Ensures an `AnimationController` with an `Animator` child exists directly under the model.
   - Normalizes model height to ~5.2 studs via `Model:ScaleTo(...)` (measuring bounding box Y) and ensures `Model.PrimaryPart = HumanoidRootPart` (invisible `Transparency = 1`, `Anchored = true`, `CanCollide = false`).
   - Sets all other R15 MeshParts/BaseParts to `Anchored = false`, `CanCollide = false`, `CanTouch = false`, `CanQuery = false`, `Massless = true`.
   - Creates a square wooden pedestal `Part` named `Post` (`Size = Vector3.new(2.2, 0.35, 2.2)`, `Material = Enum.Material.Wood`, `Color = Color3.fromRGB(168, 128, 78)`, `Anchored = true`, `CanCollide = false`) directly under the model's lowest foot Y, centered under `HumanoidRootPart` XZ.
   - Verifies that Motor6D joints `Root`, `Waist`, `Neck`, `LeftShoulder`, `RightShoulder` exist (logging any missing joint).
   - Moves the finalized model into `game:GetService("ServerStorage"):FindFirstChild("Prefabs")` (creating `Prefabs` Folder if missing), replacing any existing `TrainingDummy_Lv<N>`.
4. Place a temporary preview line of clones in Workspace (optional if user wants visual inspection, or keep clean in `ServerStorage.Prefabs` and capture one screenshot via `screen_capture` before moving them into `ServerStorage.Prefabs`), then call `save_place`.
5. Report the 10 created prefab paths, any fallback used, Motor6D audit results, and confirmation that `save_place` succeeded.
```
