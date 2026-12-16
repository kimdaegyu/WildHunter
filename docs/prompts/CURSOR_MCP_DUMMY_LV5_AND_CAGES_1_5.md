# Cursor + Roblox Studio MCP Prompt Pack: Dummy Facing Audit, Wooden Lv.5 Dummy Remake & Hybrid 5-Tier Capture Cages (`CaptureCage_G1..G5`)

이 문서는 `TASK-093` ~ `TASK-094` 코드 티켓과 함께 **Cursor + Roblox Studio MCP**로 아래 3가지 3D 에셋 작업을 일괄 실행·검증·저장하기 위한 실행 프롬프트 팩입니다.

1. **항목 4 — `TrainingDummy_Lv1..10` 정면 방향 일괄 감사 & 교정**: 모든 목각인형이 접속 시 맵 중앙(`-Z` 정면)을 똑바로 바라보도록 `FrontYawDeg` 및 `PrimaryPart.PivotOffset` 정규화 + 스크린샷 검증.
2. **항목 5 — `TrainingDummy_Lv5` 목각인형스럽게 재생성**: 인간 기사 느낌을 제거하고, **얼굴 없는 원목 통나무 머리 + 노출된 나무 관절/나뭇결 + 가슴 과녁 + 부분 청동/가죽 사냥꾼 방어구** 비율로 R15 재생성.
3. **항목 8 — 등급별 하이브리드 포획 케이지 5종 (`CaptureCage_G1..G5`) 제작 및 게임 적용**: 첨부 시안 `케이지1~7.png`의 **1~5단계** 디자인을 기반으로 **속이 시원하게 뚫린 정밀 창살/받침대 + AI 3D 메시 포인트 장식(뼈 기둥, 랜턴, 자물쇠, 와이번 뿔, 와이번 해골, 부유 크리스탈) + 등급별 내부 오라/연기/포인트라이트** 하이브리드 제작.

---

## 디자인 명세 요약

### 1) `TrainingDummy_Lv5` (목각인형 감성 복원)
- **제거할 요소**: 인간 얼굴/피부/근육 실루엣, 전신을 덮는 풀플레이트 기사 갑옷·풀헬름.
- **강조할 요소**:
  - **얼굴 없는 매끈한 원목 통나무 머리** (간단한 가죽 사냥꾼 머리띠/작은 뿔 장식만 살짝 추가, 나무 머리가 확연히 보임)
  - 어깨·팔꿈치·손목·무릎의 **노출된 나무 마네킹 관절(wooden dowel/ball joints)**과 따뜻한 참나무 나뭇결
  - 몸통 원목 위에 부분적으로 덧댄 **스터드 가죽 + 청동 사냥꾼 흉갑 패드**와 가슴 정중앙의 **선명한 페인트 과녁(bullseye target)**
  - 한쪽 청동 어깨 보호대 + 밧줄 매듭, R15 블록형 중립 A-포즈, 바닥 받침대 제외(스크립트로 `Post` 별도 부착)

### 2) `CaptureCage_G1..G5` 하이브리드 제작 명세 (시안 `케이지1~7.png` 1~5단계)

#### 포인트 AI 3D 메시 소품 6종 (`generate_mesh`, `segmentation: "none"`)
| Prop Name | 장착 대상 | 권장 크기 (studs) | `textPrompt` |
|---|---|---|---|
| `Prop_CageBonePost` | `G1`, `G2` | `0.55 × 2.8 × 0.55` | `Stylized fantasy RPG carved animal leg bone pillar post with bulbous joint ends and hemp rope wraps, warm ivory bone texture, vertical upright alignment, game-ready prop` |
| `Prop_CageLantern` | `G3` | `0.65 × 0.95 × 0.65` | `Stylized medieval fantasy forged dark iron hanging cage lantern with warm glowing amber glass core, game-ready stylized prop` |
| `Prop_CagePadlock` | `G3`, `G5` | `0.65 × 0.75 × 0.35` | `Stylized heavy medieval fantasy dark forged iron keyhole padlock with thick shackle, metallic weathered texture, game-ready prop` |
| `Prop_CageWyvernHorn` | `G4` | `0.75 × 3.4 × 0.75` | `Stylized fantasy RPG curved giant wyvern bone corner horn pillar with sharp upward bone spike tip and glowing cyan engraved runes, ivory bone texture, vertical upright alignment, game-ready prop` |
| `Prop_CageWyvernSkull` | `G5` | `1.35 × 1.15 × 1.65` | `Stylized epic fantasy RPG horned wyvern dragon skull trophy crest with sharp fangs and ancient ivory bone texture, dramatic silhouette, game-ready prop` |
| `Prop_CageRuneCrystal` | `G5` | `0.45 × 1.05 × 0.45` | `Stylized fantasy RPG floating faceted glowing cyan arcane energy crystal shard, bright sky-blue translucent gem look, game-ready prop` |

#### 5단계 하이브리드 조립 규격 (`execute_luau`)
- **공통 필수 규격 (전 5종 통일)**:
  - 저장 위치: `ServerStorage/Prefabs/CaptureCage_G1` ~ `CaptureCage_G5`
  - `PrimaryPart`: 투명 `CageCore` (`Anchored = true`, `CanCollide = false`, `CanTouch = false`, `CanQuery = false`, `CastShadow = false`)
  - 모든 구성 파트/메시: `Anchored = true`, `CanCollide = false`, `CanTouch = false`, `CanQuery = false`, `CastShadow = false` (운반 시 `IdleLoopAdapter.syncCarryVisual`가 자동으로 `WeldConstraint` + `Anchored = false` 처리)
  - **`CarryGrip` Attachment**: `CageCore` 자식으로 생성, 월드 Y가 **케이지 바닥면 최하단(`boxMinY`) 정중앙**에 오도록 정확히 배치 → 1~5단계 높이가 달라도 모든 케이지 바닥이 플레이어 손바닥에 정확히 안착 (`TASK-093`의 `-0.3` 스터드 오프셋과 완벽 호환!)
  - **`VFX_Origin` Attachment**: 케이지 내부 정중앙 (`Smoke` + `Aura` `ParticleEmitter` + `PointLight(Shadows = false)`)
  - **`UI_Overhead` Attachment**: 케이지 최상단(`boxMaxY`) `+0.55` 스터드 (타이머 `BillboardGui`가 5단계 해골 돔과 겹치지 않음)
  - **속이 뚫린 창살**: 4면 모두 정밀 창살 사이가 비어 있어 내부 발광 코어·연기·오라가 선명하게 투과됨.

| Prefab | 시안 단계명 | 대략 치수 (W×H×D) | 받침대 & 구조 | 포인트 장식 & 내부 VFX |
|---|---|---|---|---|
| `CaptureCage_G1` | LV.1 Basic Wood & Bone | `2.8 × 3.0 × 2.8` | 2단 나무 판자 받침대, 밧줄로 묶은 목재 창살 격자 | 모서리 작은 뼈/나무 기둥 + 밧줄 매듭, 내부 은은한 따뜻한 황금 코어 & 약한 연기 |
| `CaptureCage_G2` | LV.2 Reinforced Bone | `2.9 × 3.2 × 2.9` | 이중 나무 받침대, 4모서리 `Prop_CageBonePost` + 상단 교차 뼈 프레임 + 촘촘한 목재 창살 | 상단 교차 뼈 장식, 내부 따뜻한 황금 코어 + 연한 녹/황금 스파크 오라 |
| `CaptureCage_G3` | LV.3 Iron-Bound Beast | `3.0 × 3.5 × 3.0` | 단단한 석재(돌) 2단 받침대, 어두운 단조 철제 프레임 & 쇠창살 + 상단 철제 스파이크 | 정면 `Prop_CagePadlock`, 양옆 상단 매달린 `Prop_CageLantern` 2개(따뜻한 빛), 내부 파란/황금 빛 & 짙은 연기 |
| `CaptureCage_G4` | LV.4 Wyvern Bone-Rune | `3.1 × 3.9 × 3.1` | 룬 각인 석재 받침대(시안 네온 룬 띠), 4모서리 `Prop_CageWyvernHorn`(위로 솟은 뿔), 중앙 철제 룬 허리띠 + 쇠창살 | 정면 사선 쇠사슬, 내부 강한 시안(하늘색) 에너지 코어 + 시안 룬 스파크 & 연기 |
| `CaptureCage_G5` | LV.5 Mythic Wyvern-Rune | `3.2 × 4.4 × 3.2` | 중후한 황금 룬 각인 석재/철제 받침대, 4모서리 뼈·철제 기둥 + 상단 아치형 뼈 돔 + 철제 창살 | 상단 4모서리(또는 대각 2~4개) `Prop_CageWyvernSkull`, 정면 `Prop_CagePadlock` & 사슬, 주변 부유 `Prop_CageRuneCrystal` 4개, 내부 찬란한 황금 신화 코어 + 황금/시안 오라 & 연기 |

---

## Cursor 복붙용 실행 프롬프트 (Roblox Studio MCP)

> 권장 모델: **`Grok 4.7 High`** (Roblox Studio가 프로젝트 열린 상태여야 합니다)

```text
You are running Roblox Studio MCP tools to complete 3 WildHunter 3D prefab tasks defined in `docs/prompts/CURSOR_MCP_DUMMY_LV5_AND_CAGES_1_5.md`:
(A) Audit and fix the front-facing orientation (`-Z` LookVector) across ALL `TrainingDummy_Lv1..10` prefabs so dummies always face the central lobby plaza on join.
(B) Regenerate `TrainingDummy_Lv5` to look unmistakably like a wooden training dummy (not a human knight).
(C) Build 5 hybrid tiered Capture Cage prefabs (`CaptureCage_G1` through `CaptureCage_G5`) matching levels 1..5 of the concept art (hollow bars + pedestals built precisely in Luau + 6 AI 3D mesh accent props).

Execution steps:
1. Call `list_roblox_studios` to get the active `studio_id`.

2. **Part B — Remake `TrainingDummy_Lv5` (start in parallel with Part C mesh Batch 1)**:
   - Call `generate_avatar` (`pipelineName = "npc"`, `dynamicHead = false`, `r15Plus = false`, `async = true`, `avatarName = "TrainingDummy_Lv5"`) with `textPrompt`:
     `Stylized fantasy RPG wooden training dummy mannequin, blocky Roblox R15 carved oak wood humanoid figure with completely smooth faceless wooden log head and simple leather hunter headband, clearly visible exposed wooden peg ball joints at shoulders elbows wrists and knees, warm oak wood grain planks across arms legs and torso, partial studded brown leather chest pad and one bronze shoulder guard nailed onto the wood, bold red-and-gold painted circular bullseye target centered on the wooden chest, rope wraps around waist and shins, NO human face, NO skin, NO full knight helmet, NO full plate armor, standing upright in neutral A-pose facing straight forward, no pedestal or base stand under feet, clean game-ready asset`
   - Fallback: If `generate_avatar` fails or still looks like a human knight, retry once via `generate_mesh` (`segmentation = "none"`, `size = { x = 3.5, y = 5.2, z = 2.0 }`, `async = true`) + `auto_setup_avatar` (`setup_type = "Development"`, `r15_plus = false`, `decal_to_dynamic_head = false`, `enable_additional_head_processing = false`, `async = true`).

3. **Part C (Step 1) — Generate 6 reusable Capture Cage AI accent meshes via `generate_mesh` (`segmentation = "none"`, `async = true`)**:
   - Batch 1 (run alongside `TrainingDummy_Lv5`): `Prop_CageBonePost`, `Prop_CageLantern`, `Prop_CagePadlock` (use exact sizes & prompts from `docs/prompts/CURSOR_MCP_DUMMY_LV5_AND_CAGES_1_5.md`). Wait via `wait_job_finished`.
   - Batch 2: `Prop_CageWyvernHorn`, `Prop_CageWyvernSkull`, `Prop_CageRuneCrystal` (exact sizes & prompts from `docs/prompts/CURSOR_MCP_DUMMY_LV5_AND_CAGES_1_5.md`). Wait via `wait_job_finished`.

4. **Part B + Part A — Normalize `TrainingDummy_Lv5` & Audit ALL `TrainingDummy_Lv1..10` Facing**:
   - Run an `execute_luau` script that:
     * Normalizes the new `TrainingDummy_Lv5`: destroys `Humanoid`/scripts/sounds, ensures `AnimationController` + `Animator`, scales height to `~5.2` studs, sets `PrimaryPart = HumanoidRootPart` (`Transparency = 1`, `Anchored = true`, `CanCollide = false`, `PivotOffset = CFrame.identity`), sets all other R15 parts to `Anchored = false`, `CanCollide = false`, `CanTouch = false`, `CanQuery = false`, `Massless = true`, adds wooden square `Post` (`2.2 × 0.35 × 2.2`, `Wood`, `RGB(168, 128, 78)`, `Anchored = true`, `CanCollide = false`) flush under lowest foot Y, ensures `VFX_Origin` & `UI_Overhead` attachments, and saves into `ServerStorage.Prefabs.TrainingDummy_Lv5` (replacing old Lv5).
     * Audits ALL 10 prefabs `TrainingDummy_Lv1`..`TrainingDummy_Lv10` in `ServerStorage.Prefabs`:
       - Resets `PrimaryPart.PivotOffset = CFrame.identity` and ensures `VFX_Origin` & `UI_Overhead`.
       - Places temporary preview clones of `Lv1..Lv10` in a neat horizontal line in Workspace all oriented with `CFrame.lookAt(pos, cameraPos)` using their current `FrontYawDeg` (default `0`).
   - Call `screen_capture` looking directly at the front of the 10-dummy lineup!
   - **CRITICAL VISUAL CHECK**: Inspect the screenshot! For EVERY dummy `Lv1..Lv10` whose chest bullseye / front face is NOT pointing straight at the camera (e.g. facing away `180°`, left `-90°`, or right `+90°`), update its `FrontYawDeg` attribute on `ServerStorage.Prefabs.TrainingDummy_Lv<N>` (`0`, `90`, `-90`, or `180`), re-orient the preview clones, and capture a second confirmation `screen_capture` proving ALL 10 dummies face straight forward AND `Lv5` clearly looks like a wooden dummy! Then destroy the temporary preview clones.

5. **Part C (Step 2) — Assemble Hybrid `CaptureCage_G1..G5` & Save**:
   - Run an `execute_luau` script that builds all 5 models (`CaptureCage_G1`..`CaptureCage_G5`) combining:
     * Hollow open vertical bars & frames (4 sides clearly see-through) + tier-specific stepped pedestals (wood -> double wood -> cut stone -> cyan-runed stone -> mythic gold-runed obsidian/stone).
     * Cloned & scaled accent meshes from Step 3 (`Prop_CageBonePost` on G1/G2, `Prop_CageLantern` + `Prop_CagePadlock` on G3, `Prop_CageWyvernHorn` on G4, `Prop_CageWyvernSkull` + `Prop_CagePadlock` + floating `Prop_CageRuneCrystal` on G5) with `Anchored = true`, `CanCollide = false`, `CanTouch = false`, `CanQuery = false`, `CastShadow = false`.
     * Grade-colored glowing inner core & `VFX_Origin` (`Smoke` + `Aura` `ParticleEmitter` + `PointLight(Shadows = false)`).
     * Invisible `CageCore` as `PrimaryPart` (`PivotOffset = CFrame.identity`), **`CarryGrip` Attachment positioned at exact bottom-center (`Y = boxMinY`)** of each cage's bounding box, and **`UI_Overhead` Attachment at `Y = boxMaxY + 0.55`**.
     * Store all 5 into `ServerStorage.Prefabs` (`CaptureCage_G1`..`CaptureCage_G5`, replacing any existing versions) and remove the temporary `Prop_Cage*` workspace parts.
   - Temporarily line up clones of `CaptureCage_G1..G5` in front of the Studio camera, call `screen_capture` to visually verify all 5 match the 1..5 concept art silhouettes and have open bars + clean proportions, then remove the preview clones.

6. Call `save_place` and report:
   - The 10-row `TrainingDummy_Lv1..10` facing audit (`Prefab`, `FrontYawDeg`, `Motor6DCount`, `Height`),
   - Confirmation of `TrainingDummy_Lv5` wooden mannequin remake,
   - The 5-row `CaptureCage_G1..G5` audit (`Prefab`, `Width×Height×Depth`, `CarryGripY`, `OverheadY`, `PartCount`, `HasVfxOrigin`),
   - Confirmation that `save_place` succeeded.
```
