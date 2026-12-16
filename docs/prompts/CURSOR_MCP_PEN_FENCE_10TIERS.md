# Cursor + Roblox Studio MCP Prompt Pack: 10-Tier Enclosures (`PenFence_Lv1..10`) & Pen Animations

이 문서는 `TASK-089` ~ `TASK-091` 코드 반영 이후, **Cursor + Roblox Studio MCP**를 사용해:
1. 시안 기반 **1~10단계 야수 사육 울타리 프리팹 (`ServerStorage/Prefabs/PenFence_Lv1..10`)**을 하이브리드 방식(정밀 `50×100` 모듈러 구조물 + 핵심 포인트 AI 3D 메시 장식 + 단계별 VFX/조명 + **20 스터드 입구 규격**)으로 제작·저장하고,
2. 라이브 배포용 **케이지 운반 애니메이션 2종(`Player_CarryCage_Idle`, `Player_CarryCage_Walk`)**과 **보스 서서 걷기/대기 애니메이션 2종(`Boss_AshWyvern_Idle`, `Boss_AshWyvern_Walk`)**을 Studio에서 점검·퍼블리싱하기 위한 실행 가이드입니다.

---

## 핵심 제작 전략 (충돌·비율·성능 동시 확보)

1. **절대 울타리 전체를 단일 AI 메시로 생성하지 않습니다**:
   - `50 × 100` 스터드 대형 구조물을 통째로 `generate_mesh`하면 텍스처 해상도가 뭉개지고 입구 충돌이 깨집니다.
   - **벽체·기둥·철창·네온·홀로그램·게이트 프레임**은 `execute_luau`로 `50 × 100` 정밀 규격(`PrimaryPart` 피벗 `(0,0,0)` = `FenceMount`, 입구 `-Z` 정면, **오픈 상단 또는 아치 하단 `Y >= 20` 스터드**)으로 조립합니다.
   - **시각적 포인트 소품 6종만 `generate_mesh`로 생성**해 고티어 울타리(`Lv3, Lv7, Lv8, Lv9, Lv10`)의 기둥/아치에 복제·부착합니다 (`CanCollide = false`, `CastShadow = false`).
2. **20 스터드 입구 규격 강제 검증**:
   - `OpenTop` (`Lv1, Lv2, Lv3, Lv4, Lv6, Lv7, Lv9`): 입구 상단 가로보 없음(수직 무제한 개방).
   - `TallArch` (`Lv5, Lv8, Lv10`): 게이트 기둥 높이 `>= 22.5` 스터드, 아치 하단 통과 높이 **`>= 20.0` 스터드**, 아치 상단 파트는 `CanCollide = false`.
3. **성능 & `reducedVfx` 계약**:
   - 슬롯당 조명 최대 `4`개(`Shadows = false`).
   - 모든 `ParticleEmitter`에 `PenFenceVfx = true`, `BaseVfxRate = <기본 Rate>` Attribute 설정.

---

## 포인트 AI 3D 메시 소품 6종 (`generate_mesh`, `segmentation: "none"`)

| Prop Name | 장착 대상 | 권장 크기 (studs) | `textPrompt` |
|---|---|---|---|
| `Prop_WallTorch` | `Lv3`, `Lv4` | `1.2 × 3.2 × 1.2` | `Stylized medieval fantasy iron wall torch sconce with wooden handle and dark forged metal bracket, clean game-ready stylized texture, upright vertical alignment` |
| `Prop_Searchlight` | `Lv7`, `Lv10` | `2.6 × 2.8 × 2.8` | `Stylized sci-fi military heavy armored spotlight turret lamp mounted on dark steel bracket, metallic grey housing with glowing white lens, game-ready stylized asset` |
| `Prop_SecurityCam` | `Lv9` | `1.8 × 1.4 × 2.4` | `Stylized cyberpunk armored security surveillance camera with dark titanium casing and glowing red sensor lens, game-ready stylized prop` |
| `Prop_RuneCrystal` | `Lv8`, `Lv10` | `3.2 × 7.5 × 3.2` | `Stylized dark fantasy floating giant crimson glowing magical crystal cluster spire with sharp faceted red ruby shards, game-ready stylized texture` |
| `Prop_RunicArchPortal` | `Lv8` | `18.0 × 24.0 × 4.0` | `Stylized ancient dark obsidian stone archway gate frame carved with glowing crimson magical runes, tall hollow open arch doorway, game-ready fantasy architecture` |
| `Prop_BeastStatuePillar` | `Lv10` | `4.5 × 7.0 × 4.5` | `Stylized epic dark obsidian and gilded gold fierce roaring wolf-dragon beast head gargoyle crest sculpture for fortress gate pillar, game-ready stylized fantasy prop` |

---

## Cursor 복붙용 실행 프롬프트 — Part 1: 10종 울타리 프리팹 제작 (`PenFence_Lv1..10`)

> 모델: **`Grok 4.7 High`** 권장 (Roblox Studio가 열려 있어야 합니다)

```text
You are running Roblox Studio MCP tools to author 10 Beast Enclosure prefabs (`PenFence_Lv1` through `PenFence_Lv10`) for WildHunter under `ServerStorage/Prefabs/`, following `docs/prompts/CURSOR_MCP_PEN_FENCE_10TIERS.md` and `docs/tasks/TASK-091.md`.

Execution steps:
1. Call `list_roblox_studios` to get the active `studio_id`.
2. Generate the 6 reusable accent props in 2 parallel batches via `generate_mesh` (`segmentation = "none"`, `async = true`, exact `textPrompt` and size from `docs/prompts/CURSOR_MCP_PEN_FENCE_10TIERS.md`):
   - Batch 1: `Prop_WallTorch`, `Prop_Searchlight`, `Prop_SecurityCam` -> wait via `wait_job_finished`.
   - Batch 2: `Prop_RuneCrystal`, `Prop_RunicArchPortal`, `Prop_BeastStatuePillar` -> wait via `wait_job_finished`.
3. Run a single `execute_luau` script in Studio that builds all 10 `PenFence_Lv1..10` models (`50` wide along X, `100` deep along Z, local `-Z` front entrance with `14`-stud gate opening, `PrimaryPart` invisible `MountOrigin` at `(0, 0, 0)`):
   - Follow the exact 10-tier architectural progression and materials from `docs/tasks/TASK-091.md`:
     * Lv1 Basic Timber (OpenTop), Lv2 Reinforced Wood (OpenTop), Lv3 Stone & Iron Bar + `Prop_WallTorch` flames (OpenTop), Lv4 Fortified Stone + entry torches (OpenTop),
     * Lv5 Dark Obsidian & Red Neon (**TallArch**, arch bottom Y >= 20.0 studs),
     * Lv6 Reinforced Alloy & Electric Wire + corner red beacons + spark emitters (OpenTop),
     * Lv7 Beast Containment Armored Fortress + red laser top beams + `Prop_Searchlight` + translucent light cones (OpenTop),
     * Lv8 Runic Obsidian + glowing wall runes + 4 corner `Prop_RuneCrystal` + **TallArch** `>= 20.0` studs clearance with portal aura,
     * Lv9 Apex Cyber-Fortress + 4 watchtowers + `Prop_SecurityCam` + translucent crimson hologram energy barrier walls (OpenTop),
     * Lv10 Legendary Beast Citadel + obsidian & gilded gold trim + `Prop_BeastStatuePillar` + 4 corner `Prop_RuneCrystal` + `Prop_Searchlight` + hologram barriers + **TallArch** gilded crest gate `>= 20.0` studs clearance + golden spark particles.
   - CRITICAL RULES:
     * Every `OpenTop` tier MUST have NO overhead lintel over the `-Z` entrance.
     * Every `TallArch` tier (`Lv5, Lv8, Lv10`) MUST have underside clearance `>= 20.0` studs and `CanCollide = false` on all overhead arch parts.
     * Every accent mesh prop and VFX/neon/hologram part MUST have `Anchored = true`, `CanCollide = false`, `CanTouch = false`, `CanQuery = false`, `CastShadow = false`.
     * Every light MUST have `Shadows = false` (max 4 lights per fence model).
     * Every `ParticleEmitter` MUST set attributes `PenFenceVfx = true` and `BaseVfxRate = emitter.Rate`.
   - Store finalized `PenFence_Lv1` .. `PenFence_Lv10` into `ServerStorage.Prefabs` (replacing existing ones) and remove temporary generated prop clones from Workspace.
4. Call `save_place` and report the 10 saved prefab paths, measured gate clearance Y for Lv5/Lv8/Lv10, part count, and light count per tier.
```

---

## Part 2: 애니메이션 라이브 퍼블리싱 안내 (Studio 테스트 → 업로드)

`TASK-090`이 적용되면 Studio 플레이 시 `MobR15AnimFallback.luau`가 아래 4개 `KeyframeSequence`를 `ReplicatedStorage.LocalMonsterKFS`에 자동 생성합니다:
- `Player_CarryCage_Idle` (상체/머리 0° 고정 + 양팔 수직 178° 쭉 뻗기)
- `Player_CarryCage_Walk` (상체/양팔 100% 동일 고정 + 하체만 깔끔한 보행 루프)
- `Boss_AshWyvern_Idle` (두 발 직립 대기 자세)
- `Boss_AshWyvern_Walk` (두 발 직립 보행 루프)

**라이브 서버 배포 전 마무리 절차**:
1. Roblox Studio에서 플레이 테스트하여 4개 모션의 실루엣(케이지 손 위치, 보스 직립 보행)을 시각 검증합니다.
2. 만족스러우면 Studio에서 `KeyframeSequence` 4개를 Roblox 에셋으로 Publish(`Save to Roblox`)하여 각 `rbxassetid://<ID>`를 발급받습니다.
3. 발급받은 ID를 아래 2개 파일에 기입하고 `scripts/verify.ps1`로 검증합니다:
   - [PlayerCommon.model.json](file:///d:/WildHunter/src/ReplicatedStorage/Animations/PlayerCommon.model.json): `Player_CarryCage_Idle`, `Player_CarryCage_Walk`
   - [Boss.model.json](file:///d:/WildHunter/src/ReplicatedStorage/Animations/Boss.model.json): `Boss_AshWyvern_Idle`, `Boss_AshWyvern_Walk`
