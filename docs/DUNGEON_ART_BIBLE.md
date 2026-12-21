# WildHunter — Lobby & B1F–B15F Dungeon Art Bible & Codex Production Guide

> **Single Master Workbook**: `docs/Dungeon_Art_Production_Master.xlsx` *(6 sheets: Overview, Stage Lineup, 16 Bosses, 45 Field Mobs [15 shared bare Tripo heads], Common Env/Icons, Dedicated Biome/Floor Env — regenerated via `python scripts/build_dungeon_art_master.py`)*
> **Visual References**: `docs/references/` (`env_style_reference.jpg`, `dungeon_layout_topology.png`, `dungeon_3lane_flow.jpg`, `buff_chick_tutorial_boss.jpg`, `stage1_boss_front/right/back.jpg`, `stage1_mob1_shirts/pants_585x559.png`)

---

## 1. Core Worldview & Visual Identity (`Gymnimals`)
- **Worldview**: 헬스장 다니는 근육 동물들(**Gymnimals**). 덤벨을 발견해 근육만 숭배하며 거만해진 동물들은 **거만함만큼 꼬리가 거대해졌다**. 보스의 꼬리를 꺾어 쓰러뜨리면 거만한 마음이 사라지고, 각자의 삶에 맞는 조화로운 근육을 추구하는 **1F 헬스 파트너**로 합류한다.
- **Core Design Motifs**: **덤벨 (`Dumbbell`)** & **단백질 파우더 (`Protein Powder`)** — 모든 배너, HUD/아이템 아이콘, 버프 제단, 보스방 룬 문양, 일반몹 무기에 일관되게 녹인다.
- **Visual Style Target**: `docs/references/env_style_reference.jpg` (`배경시안.png`)
  - 밝고 선명한 카툰 스타일라이즈드 Roblox 판타지 왕국 톤.
  - **전 지역 평평한 걸음면(`WALK_SURFACE_Y = originY`) 절대 유지** — 높이 차이는 다리 난간, 보스 콜로세움 벽(10~13스터드), 외곽 랜드마크, 수면(`originY - 2.2`), 산맥 링으로만 입체감을 연출한다.

---

## 2. Production Tool Routing (`Antigravity` + `Codex / GPT-6.3 Astra` + `Tripo3D` + `Blender MCP` + `RigWrap`)

| 작업 영역 | 담당 도구 | 핵심 규약 |
| :--- | :--- | :--- |
| **2D 캐릭터 시안 / 보스 3면도** | **`Codex (GPT-6.3 Astra)`** (또는 ChatGPT Plus) | `02_Boss_Monsters`의 검증된 **무꼬리·워터타이트 A-Pose** 프롬프트로 `front` → `right` → `back` 3장 생성 |
| **보스 3D 모델링 & 꼬리 부착** | **`Tripo3D`** → **`Roblox Studio`** | Tripo3D에서 **꼬리 없이** 모델링 → `ServerStorage.Prefabs.StageX/Boss` 포맷 → Studio에서 파괴용 `Tail`을 `Hips` 본에 `RigidConstraint`로 부착 |
| **일반몹 (`Normal1..3`)** | **`RigWrap` + `Codex` + `Tripo3D(Bare Head ×15)` + `Studio MCP`** | RigWrap R15 몸통 + `Head(Transparency=1)` 위 **던전별 공용 맨머리 1종(`Head_StageN_<Animal>_Bare`, 장식·헤어밴드 없음, 총 15개)** `WeldConstraint` 공유 + `Normal1/2/3`별 **Studio MCP 액세서리·틴트·스케일(`1.00x/1.08x/1.15x`) 변주** + 공식 `585×559` Classic Clothing(`Shirts`/`Pants`) + Studio MCP 무기 → `ServerStorage.Prefabs.StageX/Normal1..3` |
| **히어로 3D 환경 프롭** | **`Codex (2D)` → `Tripo3D` → `Blender MCP`** | 보스 게이트, 버프 제단, 엘리트 토템, 로비 분수/정자, 바이옴 나무/크리스탈. **개발자는 Blender를 직접 열지 않고 MCP로만 정규화(바닥 중앙 피벗, 스케일, 4~6k tris 이하)** |
| **모듈러 3D 다리·벽·산맥** | **`Codex (GPT-6.3 Astra)` + `Blender MCP`** | 바이옴별 다리(`Env_Bridge_Zone1..5`), 아레나 벽 세그먼트, 외곽 산맥 링 절차적 생성 |
| **바닥 질감 & 보스방 룬** | **`Codex (2D)` → Studio `MaterialVariant`** | 512×512 심리스 `MaterialVariant` 타일 + 1024×1024 저채도 아레나 바닥 룬 데칼(빨간 장판 가독성 보장) |
| **코드 구현 & 자동 검증** | **`Antigravity`/`Codex` (티켓) → `Cursor`/`Codex`** | `LegoTerrainRules` / `DungeonLayoutRules` / `DungeonRuntimeAdapter` + `scripts/verify.ps1` Exit 0 |

---

## 3. 3-Lane Diversification & Boss Arena Architecture (Flat Plane)

> 로비와 Zone 1~5의 지형·포장·교량·충돌·수면 작업은 [배경 개선 계획과 TASK-136~149](ENVIRONMENT_UPGRADE.md)를 따른다.

### 3.1 3갈래 길 연결 토폴로지 & 성격별 시그니처 (B1F–B15F 필수 불변 규칙)
*(참조: `docs/references/dungeon_layout_topology.png`, `docs/references/dungeon_3lane_flow.jpg` — 튜토리얼 단독 아레나 제외 전 층 공통)*
- **하단 중앙 단일 시작지점 (`Start Plaza`)**: 3갈래 출구(좌·중·우)가 **시작지점과 물리적으로 직접 연결**(단절·끊김 금지).
- **중앙 (`Center` — 최단 직행 15~20초)**: 시작지점 북쪽에서 보스 아레나 **남문(South Gate)**으로 곧장 연결되는 가장 짧은 길 + 좌우 붉은 덤벨 배너·화로 열주.
- **좌측 (`Left` — 장거리 엘리트 우회로)**: 시작지점 좌측에서 서쪽으로 뻗어 외곽 좌측을 돌아 보스 아레나 **서문(West Gate)**으로 진입 + `Env_EliteTotem_Dumbbell` + **엘리트 소형 원형 광장**.
- **우측 (`Right` — 장거리 버프 제단 우회로)**: 시작지점 우측에서 동쪽으로 뻗어 외곽 우측을 돌아 보스 아레나 **동문(East Gate)**으로 진입 + `Env_BuffShrine_Protein` + **단백질 제단 성소**.
- **이동불가 수로/용암/빙하**: 중앙 통로와 좌/우 통로 사이를 가르는 **내부 운하 2줄** + 전체를 감싸는 **외곽 해자** + 360° **외곽 산악 지형**.

### 3.2 평면 3갈래 레이아웃 9종 (`LayoutVariant`)
1. `Classic` *(B1F)*: 표준 3섬 + 직선 목교
2. `NarrowCenter` *(B2F)*: 좁은 중앙 돌파로 + 넓은 좌우 사냥 섬
3. `WideCenter` *(B3F)*: 넓은 중앙 광장 + 날렵한 외곽 우회로
4. `TwinBridge` *(B4F, B9F)*: 운하를 건너는 쌍다리 + 중앙 분리 섬
5. `SteppingIsles` *(B5F, B13F)*: 징검다리 소섬 3~4개 연쇄 배치
6. `SunkenCourtyard` *(B8F, B14F)*: 중앙 대형 사각 광장 + 좌우 외곽 성벽 회랑
7. `ZigZagCauseway` *(B7F, B11F)*: 시야가 꺾이는 지그재그 다리 동선
8. `RingSanctuary` *(B6F, B12F)*: 중앙 거대 랜드마크 섬을 감싸고 도는 원형 회랑
9. `PinchedGate` *(B10F, B15F)*: 보스방 앞 병목 관문 강조형

### 3.3 보스 구역 다양화 (3종 실루엣 × 5종 바이옴 × 3단 라이팅)
- **실루엣 3종**: `Circle`(표준 콜로세움) / `Octagon`(팔각 투기장) / `SquareCourt`(고대 신전 사각 회랑).
- **바이옴 내 3단 심화**: 초입 층(밝은 주간) → 중층(노을/안개 + 화로·열주 증가) → 심층(극적 황혼/심연 + 외곽 대형 랜드마크 + 전용 파티클).
- **최종 보스 (`B15F` 귀여운 포메라니안)**: `FrostAbyss` 얼음 성채 정상의 황금 챔피언 링 + `Env_B15_PomeranianCrownMonument` 기념비.

---

## 4. Phased Execution Roadmap & Copy-Paste Codex (`GPT-6.3 Astra`) Prompts

### Phase 1 — 컨셉 시안 & 핵심 2D 에셋 1차 배치 (`Codex / ChatGPT Plus`)
*(배경 시안 생성 시 반드시 `docs/references/env_style_reference.jpg`(화풍) + `docs/references/dungeon_layout_topology.png`(3갈래 연결 구도) **2장을 함께 첨부**)*
```text
Read docs/DUNGEON_ART_BIBLE.md and inspect docs/Dungeon_Art_Production_Master.xlsx (using openpyxl) along with docs/references/env_style_reference.jpg, docs/references/dungeon_layout_topology.png, and docs/references/buff_chick_tutorial_boss.jpg.
Focus on Phase 1 visual batch:
1. Using the exact connected 3-lane topology prompts in sheet `05_Dungeon_Dedicated_Env`, generate the 16:9 background concept mockups strictly preserving: bottom-center Start Plaza -> 3 directly connected walkable exits (short straight Center -> South Boss Gate; longer Left Elite flank -> West Boss Gate; longer Right Buff Shrine flank -> East Boss Gate), zero UI/text/arrows, flat walkable ground, bright Roblox style matching env_style_reference.jpg: Zone1_Forest (regen), Zone2_Mire, Zone3_Canyon, Zone4_Volcanic, Zone5_Frost, plus standalone Tutorial Gym Ring (save under docs/concepts/).
2. Using sheet `04_Common_Env_And_Icons`, generate the Dumbbell & Protein Powder motif icons + red dumbbell banner decal (`CMN_07`..`CMN_10`).
3. Using sheet `02_Boss_Monsters`, generate the watertight tailless orthographic Front/Right/Back renders for `Tutorial (Buff Chick)` matching the exact style and framing of docs/references/stage1_boss_front.jpg.
Do NOT edit any Luau code in this pass.
```

### Phase 2 — 코드/데이터 레이아웃 다양화 (`TASK-130` 티켓 예정)
- `DungeonDataSheet.xlsx` 확장 (`ArenaShape`, `BridgeStyle`, `LightingTier`, `FloorMatVariant`, `BossMonsterId` 준비) + `LegoTerrainRules.luau` / `DungeonLayoutRules.luau`에 신규 `LayoutVariant` 4종 + `Octagon`/`SquareCourt` 아레나 순수 로직 구현 (`verify.ps1` Exit 0).

### Phase 3 — 파일럿 풀 퀄리티 완성 (로비 + Tutorial + Zone 1 `Stage1~3`)
```text
Read AGENTS.md, docs/DUNGEON_ART_BIBLE.md, and docs/Dungeon_Art_Production_Master.xlsx.
Using Blender MCP ONLY (no manual Blender steps):
1. Procedurally build `Env_Bridge_Zone1_Timber` (top walk deck flush at Y=0, 18-stud span, chunky stone posts + rope rails matching docs/references/env_style_reference.jpg) and `Env_GymRack_Props`.
2. Export normalized .glb files under assets/meshes/env/ with bottom-center pivot, 1:1 stud scale, clean smooth-shaded low-poly topology (<= 4k tris), and Material-tint-ready MeshParts.
3. Also normalize any newly imported Tripo3D hero prefabs (`Env_Lobby_BluePortalFountain`, `Env_GymBannerPost`, `Env_BuffShrine_Protein`, `Env_EliteTotem_Dumbbell`, `Env_BossGate_Zone1_Forest`) via scripts/studio/normalize_env_prefabs.luau.
```

### Phase 4 — Zone 2~5 (`Stage4~15`) 공장형 양산
- 바이옴 단위로 `Codex 2D (보스 3면도 + 585×559 일반몹 의상 + 바닥 룬/MaterialVariant)` → `Tripo3D` → `Blender MCP` 정규화 → `RigWrap` + `Studio MCP` 무기 → Studio `screen_capture` 검수 반복.
