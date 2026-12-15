# WildHunter — Cursor Solo Operation Protocol & Antigravity Handoff Ledger

> **목적**: Antigravity(Gemini) 주간 토큰이 소진된 기간 동안 **Cursor 단독으로 작업을 이어가되, Antigravity 중심의 하네스 구조(SSOT 문서, 순수 Luau 코어, 티켓 기반 TDD, 검증 게이트)를 훼손하지 않고 유지**하기 위한 규약 및 실시간 인수인계 원장입니다.
>
> **핵심 원칙**: Cursor는 매 작업 시작 전 이 문서를 확인하고, **매 작업 완료 직후 아래 [6. 실시간 작업 원장(Handoff Ledger)]을 반드시 갱신**합니다. Antigravity 토큰이 복구되면 Antigravity는 이 문서 1개만 읽고 즉시 오케스트레이션과 리뷰를 재개합니다.

---

## 1. 기준선 스냅샷 (Handoff Baseline)

- **인계 시점**: `2026-12-14`
- **기준 Git 커밋**: `40a845a` (`feat: ground skinned bosses and add field mob collision with kill rewards (TASK-048-049)`)
- **최신 완료 티켓**: `TASK-058` (`TASK-050`~`TASK-058` `DONE`). 단독 작업 시작 기준은 `TASK-049` (`verify.ps1` → `PASS 469/469 (66 files)`, 로컬라이징 `294 keys`)
- **현재 대기/진행 티켓**: 없음
- **다음 신규 티켓 번호**: `TASK-059`
- **최근 환경 패치**: `default.project.json`의 `ServerStorage.Prefabs` 및 `ReplicatedStorage.Animations`에 `"$ignoreUnknownInstances": true` 적용됨 (절대 제거 금지)

---

## 2. Cursor 단독 작업 워크플로우 (Antigravity 하네스 유지)

### 2.1 티켓 우선 원칙 (Ticket-First Rule)
Antigravity가 없더라도 **모든 기능 추가·구조 변경·버그 수정(단순 1~2줄 오타 제외)은 코드 수정 전에 반드시 티켓을 작성**합니다.
1. `docs/tasks/TASK-TEMPLATE.md` 형식을 복사해 `docs/tasks/TASK-XXX.md` 생성 (`TASK-051`, `TASK-052` 순차 채번).
2. 티켓 상단 메타데이터에 다음을 명시:
   - `Owner`: `Cursor (Solo — Antigravity Review Pending)`
   - `Status`: 작업 중 `IN_PROGRESS` → 완료 후 `DONE`
3. 티켓에 **Goal / Scope & Files / Out of Scope / Data Contracts / Acceptance Criteria**를 먼저 짧게 고정한 뒤 구현 시작 (스코프 크립 방지).
4. **짧은 세션 유지**: 티켓 1건 = Cursor 새 채팅 1세션 권장. 채팅이 길어지면 이 문서에 상태를 적고 새 세션으로 넘어갑니다.

### 2.2 Cursor 모델 티어 정책 (토큰 절약)
- **기본 (`Grok 4.7 High`)**: 모든 표준 티켓(순수 Luau 규칙/도메인, UI, VFX/SFX, Excel/로컬라이징, 단일 어댑터 수정).
- **에스컬레이션 전용 (`Claude Sonnet 5.5`)**:
  1. `PlayerStore` / `DocumentService` 저장·세션 락·마이그레이션 동시성 버그
  2. 복잡한 다중 액터 서버-클라이언트 디싱크 / 레이스 컨디션 디버깅
  3. `Grok 4.7 High`가 `scripts/verify.ps1` 통과에 실패한 재시도

---

## 3. 절대 불가침 아키텍처 & 하네스 규약 (`AGENTS.md` 요약)

Cursor 단독 작업 중 아래 규칙은 어떤 경우에도 예외 없이 준수합니다.

1. **Pure Logic Core vs Thin Roblox Adapter**
   - `src/ReplicatedStorage/Shared/Rules/`, `src/ServerScriptService/Server/Domain/`, `src/ReplicatedStorage/Core/CsvParser.luau`, `AtlasLayoutRules.luau`:
     - **100% 순수 Luau** (`--!strict` 필수).
     - `game`, `workspace`, `RunService`, `Players`, `Instance`, `os.time()`, `math.random()`, `task.wait()` 사용 절대 금지.
     - 시계(clock), RNG, 상태는 항상 함수 인자로 주입.
   - `src/ServerScriptService/Server/Adapters/`, `src/StarterPlayer/StarterPlayerScripts/Client/`:
     - 계산식·판정식·상수 테이블을 어댑터에 직접 하드코딩하지 말고 `Shared/Rules/` 또는 `Server/Domain/`으로 분리.
2. **글로벌 콘텐츠 파이프라인**
   - **로컬라이징**: 플레이어 노출 문자열 하드코딩 금지. 반드시 `src/localization/WildHunter.csv`에 영어(`Source`) + 한국어(`ko`)를 함께 추가하고 `LocalizationKeys` 사용.
   - **Capture Cage 네이밍**: 플레이어 노출 UI/텍스트는 **Capture Cage / Tame (`포획 케이지 / 테이밍`)** 용어만 사용("Steal", "patterned eggs" 금지). 단, DataStore v2 호환을 위해 내부 레거시 식별자(`EggDataSheet.xlsx`, `penEggs`, `EggSlot_1..4`, `PlaceStarterEgg`, `HatchEgg`)는 절대 개명하지 않음.
   - **Excel & Atlas**: `.xlsx`, `.csv`, 아틀라스 PNG 수정 시 반드시 아래 동기화 명령 실행:
     ```powershell
     powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1
     ```
   - **다수 이미지 자산**: 아이템/몬스터/케이지/동료/무기 아이콘은 개별 로드 금지, 1024×1024 아틀라스 파이프라인 사용.
3. **크로스 플랫폼 반응형 UI (`docs/UI_GUIDELINES.md`)**
   - 모든 `ScreenGui`는 `ReplicatedStorage.Core.ResponsiveCanvas` 사용 (`1920×1080` 가상 캔버스, `DeviceSafeInsets`).
   - 우측 하단(`Y >= 0.66`)은 모바일 점프/전투 터치 영역으로 예약 (비전투 HUD 배치 금지).
   - 모든 3D `BillboardGui`는 스터드 기반 `UDim2.fromScale(studsW, studsH)`만 사용 (`UDim2.fromOffset` 금지).
4. **Rojo / Studio 안전 규약**
   - `default.project.json`의 `"$ignoreUnknownInstances": true` (`ServerStorage.Prefabs`, `ReplicatedStorage.Animations`) 절대 삭제 금지.
   - Studio Command Bar 전용 유틸 스크립트는 `src/` 외부(`scripts/studio/`)에만 배치 (Rojo 런타임 동기화 방지, StyLua 포맷 준수).
   - 애니메이션 타이밍 하드코딩 금지 (`docs/ASSET_SPEC.md`의 Keyframe Marker 바인딩 유지).
   - `D:\KDefenceSimulator` 참조 시 전체 스캔 금지 (`docs/kds-index.md` 확인 후 지정 파일만 열람).

---

## 4. SSOT 보호 및 Antigravity 보류(Deferral) 경계

Cursor는 아래 **설계 SSOT 영역**을 임의로 대규모 개편하지 않습니다. 불가피하게 수정이 필요하면 **하위 호환성을 유지한 최소 패치만 적용**하고, 반드시 [6.3 SSOT / 스키마 / 아키텍처 변경 로그]에 `[REVIEW NEEDED]`로 기록합니다.

| 영역 | 파일 | Cursor 단독 권한 |
| :--- | :--- | :--- |
| **핵심 기획/로드맵** | `docs/GDD.md`, `docs/ROADMAP_V1.md` | **읽기 전용 (수정 보류)** — 변경 필요 시 원장 6.3에 제안만 기록 |
| **아키텍처/스펙 SSOT** | `docs/ARCHITECTURE.md`, `docs/DATA_SCHEMA.md`, `docs/ASSET_SPEC.md`, `docs/UI_GUIDELINES.md`, `AGENTS.md` | **원칙적 읽기 전용** — 계약 추가 시 코드/티켓에 명시하고 원장 6.3에 동기화 대기 기록 |
| **저장 스키마 (DataStore)** | `PlayerStore.luau` 저장 구조/버전 | **호환 추가만 허용 (필드 삭제·이름 변경 금지)** — 변경 시 반드시 원장 6.3에 기록 |
| **검증 하네스** | `scripts/verify.ps1`, `scripts/sync-content.ps1`, `stylua.toml`, `selene.toml` | **임의 완화/스킵 금지** — 테스트 실패 시 규칙을 끄지 말고 코드를 수정 |

---

## 5. 작업 완료 체크리스트 (Definition of Done)

매 티켓(TASK-XXX) 종료 전 Cursor는 아래 5단계를 순서대로 실행합니다.

1. **콘텐츠 동기화** (`.xlsx`, `.csv`, 아틀라스 변경 시):
   ```powershell
   powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1
   ```
2. **단일 검증 게이트 통과** (Exit Code `0` 필수):
   ```powershell
   powershell -ExecutionPolicy Bypass -File scripts/verify.ps1
   ```
3. **티켓 상태 마감**: 해당 `docs/tasks/TASK-XXX.md`의 `Status`를 `DONE`으로 변경하고, 실제 변경 파일·테스트 결과를 하단에 3~5줄로 기록.
4. **이 문서의 [6. 실시간 작업 원장] 갱신**:
   - `6.1 현재 상태 요약` 숫자/커밋 업데이트
   - `6.2 완료 티켓 원장`에 1행 추가
   - 해당 시 `6.3 SSOT/아키텍처 변경 로그` 및 `6.4 Studio 확인/미해결 이슈` 갱신
5. **Git 규율**: 사용자 명시 지시 없이 `git push` 금지. 커밋 요청 시 티켓 단위(`feat: ... (TASK-XXX)`)로 깔끔하게 정리.

---

## 6. 실시간 작업 원장 (Handoff Ledger — Cursor가 매 작업 후 갱신)

### 6.1 현재 상태 요약 (Latest State)
- **Last Updated**: `2026-12-15`
- **Last Verified Commit**: `40a845a` *(TASK-050~058는 아직 커밋하지 않음)*
- **Latest Completed Task**: `TASK-065` (`TASK-050`~`TASK-065` 완료)
- **Next Available Task ID**: `TASK-066`
- **Latest `verify.ps1` Result**: `PASS 492/492 (67 files)`
- **Localization Keys**: `300 keys`

### 6.2 완료 티켓 원장 (Solo Completed Tasks)
*(Cursor는 `TASK-050`부터 완료한 모든 티켓을 아래 표에 시간순으로 추가합니다.)*

| Task ID | Date | Model | Summary (1~2줄) | Key Files Changed | `verify.ps1` | Commit | Antigravity Review |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| `TASK-050` | `2026-12-14` | `Grok 4.7 High` | 화이트박스 바닥 Z-fighting 제거, 1F/던전 500×500 평면 Terrain 자동 감지, 층별 Atmosphere 프리셋, Studio 평면 Terrain 생성 스크립트 | `EnvironmentRules.luau`, `EnvironmentRules.spec.luau`, `TerrainFloorProbe.luau`, `EnvironmentController.client.luau`, `LobbyWhiteboxAdapter.luau`, `DungeonRuntimeAdapter.luau`, `scripts/studio/generate_flat_terrain.luau` | `PASS 475/475 (67 files)` *(TASK-051/052 통합 검증 포함)* | *(uncommitted)* | `REVIEWED` |
| `TASK-051` | `2026-12-14` | `Grok 4.7 High` | 1F 로비 바닥을 LeafyGrass 잔디, Cobblestone 광장·방사형 돌길, Ground 우리·더미 마당으로 칠함. `Terrain.Decoration` 끄고 참고 스크린샷 흙/잔디 색을 터레인 틴트로 고정 | `EnvironmentRules.luau`, `EnvironmentRules.spec.luau`, `scripts/studio/generate_flat_terrain.luau` | `PASS 475/475 (67 files)` | *(uncommitted)* | `PENDING` |
| `TASK-052` | `2026-12-14` | `Grok 4.7 High` | 터레인 걸음면을 기준 바닥으로 2스터드 낮추고, 로비 중앙 돌 영역을 반지름 75의 Slate 평판으로 교체 | `EnvironmentRules.luau`, `EnvironmentRules.spec.luau`, `scripts/studio/generate_flat_terrain.luau` | `PASS 475/475 (67 files)` | *(uncommitted)* | `PENDING` |
| `TASK-053` | `2026-12-14` | `Grok 4.7 High` | 보스 스킬 장판을 터레인 걸음면 위로 올려 피해 범위가 보이게 함. 사용자 Studio 확인 완료 | `EnvironmentRules.luau`, `EnvironmentRules.spec.luau`, `DungeonRuntimeAdapter.luau` | `PASS 476/476 (67 files)` | *(uncommitted)* | `STUDIO CONFIRMED` |
| `TASK-054` | `2026-12-14` | `Grok 4.7 High` | 던전 보스 투기장 터레인을 한 평면으로 고정해 장판이 바닥에 묻히지 않게 함 | `EnvironmentRules.luau`, `EnvironmentRules.spec.luau`, `scripts/studio/generate_flat_terrain.luau` | `PASS 477/477 (67 files)` | *(uncommitted)* | `PENDING` |
| `TASK-055` | `2026-12-14` | `Grok 4.7 High` | B1 보스 바닥 재질을 Rock에서 Limestone으로 바꿔 같은 높이의 평면으로 만듦. Studio에 반영됨 | `EnvironmentRules.luau`, `EnvironmentRules.spec.luau`, `scripts/studio/generate_flat_terrain.luau` | `PASS 477/477 (67 files)` | *(uncommitted)* | `PENDING` |
| `TASK-056` | `2026-12-14` | `Grok 4.7 High` | 던전 시트에서 OriginY를 빼고 EntryMode, BossArenaDiameter(200), PortalToBossDist(180)를 추가. 입구를 가장자리(z=210)로 옮기고 보스 구역 지름 200, 테두리는 높이 30의 박스 4개 | `DungeonDataSheet.xlsx`, `DungeonLayoutRules.luau`, `DungeonTableLoader.luau`, `EnvironmentRules.luau`, `FieldMobDomain.luau`, `generate_flat_terrain.luau` | `PASS 478/478 (67 files)` | *(uncommitted)* | `PENDING` |
| `TASK-057` | `2026-12-14` | `Grok 4.7 High` | 울타리 슬롯 높이로 던전 인스턴스를 만들고, 입장 UI의 생성/참가 버튼으로 개인·파티 던전을 나눔 | `DungeonRuntimeDomain.luau`, `DungeonRuntimeAdapter.luau`, `IdleLoopAdapter.luau`, `DungeonHudController.client.luau`, `WildHunter.csv` | `PASS 478/478 (67 files)` | *(uncommitted)* | `PENDING` |
| `TASK-058` | `2026-12-14` | `Grok 4.7 High` | 로비와 스테이지 1 터레인을 같은 점유율의 한 평면으로 다시 칠함. 스테이지는 현재 시트(지름 150, 거리 180)의 입구·보스 입구·보스 원 위치에 맞춤. 로비 돌은 출렁이는 Slate 대신 Pavement | `EnvironmentRules.luau`, `EnvironmentRules.spec.luau`, `scripts/studio/generate_flat_terrain.luau` | `PASS 478/478 (67 files)` | *(uncommitted)* | `PENDING` |
| `TASK-059` | `2026-12-15` | `Grok 4.7 High` | PC 점프는 Space, 회피는 LeftShift. 공중에서는 공격/스킬/회피를 막고, 전투·CC·히트스톱 중에는 점프를 잠금. 모바일 우측 하단 7버튼 터치 패드에 Jump를 넣고 기본 TouchJumpButton을 숨김 | `ResponsiveUiRules.luau`, `CombatController.client.luau`, `ResponsiveUiRules.spec.luau` | `PASS 479/479 (67 files)` | *(uncommitted)* | `PENDING` |
| `TASK-060` | `2026-12-15` | `Grok 4.7 High` | HitEnd 이후 스킬 캔슬, 풀차지 오버드라이브 버프, 광역 타격 상한 16, 필드 처치 시 스킬 쿨다운 감소를 순수 전투 코어에 넣음 | `CombatTableLoader.luau`, `CombatActionFSM.luau`, `CombatSessionDomain.luau`, 관련 unit spec 3개 | `PASS 482/482 (67 files)` | *(uncommitted)* | `PENDING` |
| `TASK-061` | `2026-12-15` | `Grok 4.7 High` | 풀차지 오버드라이브 바디 VFX, Q 피니시 연출, Skill1 보스 소프트스톱, 필드 히트스톱/처치 쿨다운 동기화를 런타임에 연결 | `VfxContractRules.luau`, `CombatFeelRules.luau`, `VfxManager.luau`, `CombatRuntimeAdapter.luau`, `CombatController.client.luau`, `DungeonRuntimeAdapter.luau`, 관련 unit spec 2개 | `PASS 485/485 (67 files)` | *(uncommitted)* | `PENDING` |
| `TASK-062` | `2026-12-15` | `Grok 4.7 High` | 필드 몹을 5–7마리 팩으로 스폰하고, 팩 피격 시 근처 미피격 몹이 연쇄 어그로되며, 처치 시 클라이언트 넉백 텀블을 재생 | `FieldMobDomain.luau`, `FieldMobController.client.luau`, `FieldFarming.spec.luau` | `PASS 487/487 (67 files)` | *(uncommitted)* | `PENDING` |
| `TASK-063` | `2026-12-15` | `Grok 4.7 High` | 전투 게이지는 적중 시에만 차고, Special(`Q`)은 사용 즉시 서버가 소모. 클라이언트는 로컬 예측 차감 후 `CombatGauge` 속성으로 서버 값을 따라감 | `CombatActionFSM.luau`, `CombatSessionDomain.luau`, `CombatRuntimeAdapter.luau`, `CombatController.client.luau`, 관련 unit spec 2개 | `PASS 489/489 (67 files)` | *(uncommitted)* | `PENDING` |
| `TASK-064` | `2026-12-15` | `Grok 4.7 High` | 대검 태클(`10110`)과 `C`/모바일 태클 버튼을 제거하고, Special(`Q`)이 실제 피해의 `LifestealPct`만큼 HP를 흡수 | `WeaponMoveDataSheet.xlsx`, `CombatActionFSM.luau`, `CombatTableLoader.luau`, `CombatSessionDomain.luau`, `CombatRuntimeAdapter.luau`, `CombatController.client.luau`, `ResponsiveUiRules.luau` | `PASS 490/490 (67 files)` | *(uncommitted)* | `PENDING` |
| `TASK-065` | `2026-12-15` | `Grok 4.7 High` | Special(`Q`) 흡수를 대상이 실제로 잃은 HP 기준으로 바꾸고, 필드 광역은 몬스터별 HP 손실을 합산하며 남은 HP를 넘는 피해는 회복에서 뺌 | `CombatSessionDomain.luau`, `FieldMobDomain.luau`, `CombatRuntimeAdapter.luau`, `DungeonRuntimeAdapter.luau`, 관련 unit spec 2개 | `PASS 492/492 (67 files)` | *(uncommitted)* | `PENDING` |

### 6.3 SSOT / 스키마 / 아키텍처 변경 로그 (Drift & Review Queue)
*(Antigravity 복귀 시 `GDD.md`, `ARCHITECTURE.md`, `DATA_SCHEMA.md`, `ASSET_SPEC.md`, `PlayerStore` 등에 반영하거나 리뷰해야 할 사항을 기록합니다.)*

- `[TASK-051]` 로비 Atmosphere `terrainMaterials`가 `Grass/Ground/Ground/Rock`에서 `LeafyGrass/Cobblestone/Ground/Rock`으로 바뀌었고, `LOBBY_FLOOR_PAINT.decorationEnabled = false`가 3D 잔디 장식을 끕니다. 던전 바이옴 재질 이름은 TASK-050 그대로입니다. `docs/GDD.md` / `docs/ARCHITECTURE.md`는 수정하지 않았습니다.
- `[TASK-052]` 로비 돌 재질이 `Cobblestone`에서 `Slate`로 바뀌었고, 생성 채움은 걸음면이 `originY`에 오도록 2스터드 아래로 내려갑니다. 프로브가 읽는 `topY` voxel 경계는 그대로입니다.
- `[TASK-053]` 보스 장판 높이가 TASK-050의 `+0.18/+0.24`에서 걸음면 기준 `+0.65/+0.95`로 올라갔습니다. 판정 로직은 그대로입니다.
- `[TASK-054]` 보스 투기장 터레인 캡을 반칸 채움 대신 꽉 찬 복셀 한 층으로 바꿨습니다. 바이옴 재질 이름은 그대로입니다.
- `[TASK-055]` B1F–B3F 보스 투기장 재질이 `Rock`에서 `Limestone`으로 바뀌었습니다. Rock은 복셀이 평평해도 충돌면이 출렁입니다. `docs/GDD.md` / `docs/ARCHITECTURE.md`는 수정하지 않았습니다.
- `[TASK-056]` **REVIEW NEEDED** `docs/DATA_SCHEMA.md` 12절은 아직 `DungeonDataSheet.OriginY`를 적고 있습니다. 시트에서 `OriginY`를 제거했습니다. 추가 컬럼은 `EntryMode` (`Solo`/`Party`, 로더 별칭 `개인용`/`파티용`), `BossArenaDiameter` (지름, 기본 200), `PortalToBossDist` (기본 180)입니다. 15층 기본값은 전부 `Party` / `200` / `180`입니다. 로드된 층의 `originY`는 0이고, 실제 높이는 울타리 슬롯 `originY = -500 * slotIndex`입니다. 500스터드 덱 기준 입구 `z=210`, 보스 입구 `z=30`, 투기장 중심 `z=-84`, 반지름 `100`입니다. 지역 테두리는 터레인 복셀이 아니라 높이 30, 두께 10인 Part 4개입니다. 숲/이끼 바이옴은 Grass, 그 외는 Rock입니다. `docs/GDD.md` / `docs/DATA_SCHEMA.md` / `docs/ARCHITECTURE.md`는 수정하지 않았습니다.
- `[TASK-058]` 터레인 생성은 `flatTerrainCap`(맨 위 복셀 점유율 1)을 쓰지 않습니다. 그 캡은 걸음면을 약 2스터드 올립니다. 바닥은 `flatFillLayers`의 `0.5 / 1 / 0.5`만 사용하고 재질만 바꿉니다. 로비 돌 재질은 `Slate`에서 `Pavement`로 바뀌었습니다. 색은 `(164, 158, 146)` 그대로입니다. `Slate`는 복셀이 평평해도 충돌면이 약 0.7스터드 출렁입니다. 시트 값 `BossArenaDiameter = 150`, `PortalToBossDist = 180`, B1 `EntryMode = Solo`(나머지 층 `Party`)는 스프레드시트에 이미 있었고 이번 작업에서 시트를 되돌리지 않았습니다. 스테이지 1 터레인은 그 값 기준입니다. 입구 `z = 210`, 보스 입구 `z = 30`, 투기장 중심 `z = -59`, 반지름 `75`. `docs/GDD.md` / `docs/DATA_SCHEMA.md` / `docs/ARCHITECTURE.md`는 수정하지 않았습니다.
- `[TASK-057]` **REVIEW NEEDED** 던전 월드의 `floors` 키는 층 번호가 아니라 생성자 `userId`입니다. `playerFloor[userId]`는 콘텐츠 층 번호로 남고, `memberOwner[userId]`가 인스턴스 키입니다. 한 유저는 슬롯 Y를 하나만 쓰므로 다른 층을 생성하면 이전 인스턴스를 해산하고 다른 헌터는 로비로 돌아갑니다. 개인용은 정원 1, 파티용은 시트 `MaxPlayers`입니다. 선택 UI 버튼 문구는 `생성` / `참가`이고, 참가는 다른 유저의 파티 인스턴스에 빈 자리가 있을 때만 켜집니다. 로컬라이제이션 키가 294개에서 296개로 늘었습니다 (`Dungeon.CreateFloor.Btn`, `Dungeon.JoinFloor.Btn`).
- `[TASK-061]` **REVIEW NEEDED** `DungeonRuntimeAdapter.applyPlayerMobCleave` 반환값이 `boolean`에서 `killedCount`(`number`, 실패/무타격은 `0`)로 바뀌었습니다. 기존 호출부는 반환값을 쓰지 않았고, `0`은 여전히 falsy입니다. 필드 몹 `CombatHitBroadcast`에 `isFieldMob = true`와 오버드라이브 플래그를 실었고, 보스 히트 브로드캐스트에도 같은 오버드라이브 플래그를 실었습니다. `docs/GDD.md` / `docs/ARCHITECTURE.md`는 수정하지 않았습니다.
- `[TASK-063]` **REVIEW NEEDED** 전투 게이지의 권위는 서버입니다. `CombatAction`에 `SpecialStart` (`{ attackSerial }`, RequestGate `0.25s`)가 추가되었고, 플레이어 속성 `CombatGauge`가 `syncBuffAttributes`로 게시됩니다. `CombatantState.specialPaidSerial`은 저장되지 않는 세션 필드이며 무기 교체/사망 시 `-1`로 돌아갑니다. Special 히트가 `startSpecial` 없이 오면 기존처럼 첫 적중 때 비용을 뗍니다. `docs/GDD.md` / `docs/ARCHITECTURE.md` / `docs/DATA_SCHEMA.md`는 수정하지 않았습니다.
- `[TASK-064]` **REVIEW NEEDED** `WeaponMoveDataSheet`에서 Greatsword Tackle `Id=10110`을 삭제했고, 남은 `CancelToSlots`에서 `Tackle`을 뺐습니다. 시트 행 수는 34에서 33입니다. 기존 컬럼 `LifestealPct`를 유지했고 Special 행은 `0.1`입니다. `ConstDataSheet.LifestealMaxHealPctOfMaxHp=0.3`이 한 틱 회복 상한입니다. 로컬라이제이션 키 `Combat.Lifesteal.Popup` (`+{amount} HP`)을 사용합니다. `Combat.Tackle.Btn` 키는 시트에 남아 있습니다. `docs/GDD.md`는 아직 `C` Shoulder Tackle / 차지 단계 스킵을 적고 있고, `docs/DATA_SCHEMA.md` 4절은 `MoveSlot=Tackle`, `CancelToSlots`의 `Tackle`, `LifestealPct` 미기재 상태입니다. `docs/GDD.md` / `docs/DATA_SCHEMA.md` / `docs/ASSET_SPEC.md`는 수정하지 않았습니다. `AnimationContractRules` 클립 카탈로그의 `Player_Greatsword_Tackle_01`은 남겨 두었습니다.
- `[TASK-065]` **REVIEW NEEDED** Special 흡수 기준이 스윙 계산 피해에서 **실제로 잃은 HP**로 바뀌었습니다. 필드 광역은 맞은 몬스터마다 `min(남은 HP, 들어온 피해)`를 합산합니다. 남은 HP 300에 피해 1000이면 회복 원값은 `300 * LifestealPct`입니다. 보스·로비 PVP도 같은 기준입니다. 훈련 더미는 HP가 없어 기존처럼 스윙 계산 피해를 씁니다. 필드 히트 브로드캐스트의 `appliedDamage`는 스윙 피해 숫자를 유지합니다. `docs/GDD.md` / `docs/DATA_SCHEMA.md`는 수정하지 않았습니다.

### 6.4 Studio 실기 테스트 메모 / 미해결 이슈 / 다음 작업 큐
*(사용자가 Roblox Studio에서 확인한 피드백, 밸런스 조정 메모, 아직 티켓화하지 않은 다음 작업 후보를 기록합니다.)*

- Studio Command Bar에서 `scripts/studio/generate_flat_terrain.luau`를 다시 실행해야 높이와 돌 재질이 반영됩니다. 기대 결과: 로비 걸음면 `Y=0`, B1 걸음면 `Y=-500`, 중앙 돌 원 반지름 75, 재질 `Slate (164, 158, 146)`, 잔디 `LeafyGrass`, 우리 안 `Ground`. `Terrain.Decoration`은 꺼진 상태입니다.
- `TASK-053` 사용자 Studio 확인 완료 (2026-12-14): 보스 스킬 피해 범위 장판이 바닥에 정상 표시됨.
- `TASK-054`: `generate_flat_terrain.luau`를 다시 실행하면 B1 보스 투기장 바닥이 `Y=-500` 한 평면이 됩니다. 그 위에 스킬 장판이 끊기지 않아야 합니다. Studio가 연결되어 있지 않아 이번 세션에서는 라이브 맵에 직접 적용하지 못했습니다.
- `TASK-055` Studio 적용 완료 (2026-12-14): B1 보스 원 내부를 Limestone으로 다시 칠함. 원 안쪽 레이캐스트가 전부 `Y=-498`, 높이 차 `0`. 플레이 중이었다면 멈추고 다시 실행해야 보입니다.
- `TASK-056`: Studio Command Bar에서 `scripts/studio/generate_flat_terrain.luau`를 다시 실행해야 보스 원(지름 200, 슬롯 1이면 `Y=-500`)이 새 위치로 칠해집니다. 목록의 숫자는 층 번호가 아니라 울타리 슬롯입니다. 높이 30 테두리는 터레인에 굽지 않고, 던전을 생성할 때 Part 4개로 생깁니다.
- `TASK-057`: 던전 선택창의 초록 버튼은 `생성`, 그 왼쪽은 `참가`입니다. 현재 시트는 B1만 `Solo`, B2–B15는 `Party`입니다. 보스 원 지름은 15층 모두 `150`, 입구에서 보스 입구까지는 `180`입니다.
- `TASK-058` Studio 적용 완료 (2026-12-14, Edit): 로비 전 지점 레이캐스트 `Y = 0`(잔디 LeafyGrass, 돌 Pavement, 마당 Ground), 스테이지 슬롯 1 전 지점 `Y = -500`. 입구 포털 `z = 210` Ground, 보스 입구 `z = 30` Ground, 보스 원 중심 `z = -59` 반지름 75 Limestone. 높이 30 테두리는 Part라 터레인에 없습니다. 플레이 중이면 멈추고 맵을 다시 봐야 합니다. Rojo가 아직 옛 레이아웃 모듈을 들고 있으면, 플레이를 다시 시작해야 포털·보스 문 위치가 이 터레인과 맞습니다.
- `TASK-059`: Studio에서 PC는 `Space` 점프 / `LeftShift` 회피, 공격·스킬·회피 중 Space가 점프 캔슬되지 않는지, 점프 중 LMB/Q/E/R/C/Shift가 무시되는지 확인. 모바일은 우측 하단 7버튼(Attack/Jump/Dodge/Skill1/Skill2/Special/Tackle)만 보이고 기본 `TouchJumpButton`은 숨겨져야 합니다. 더미 자동훈련 중 Jump는 훈련 종료여야 합니다.
- `TASK-060`: 순수 규칙만 반영됨. 런타임 VFX/히트스톱/필드 킬 쿨 동기화는 `TASK-061`에서 CombatController·CombatRuntimeAdapter에 연결해야 Studio에서 풀차지 버프와 HitEnd 스킬 캔슬이 보입니다.
- `TASK-061`: Studio에서 Charge3 적중 후 무기별 바디 오라와 `OVERDRIVE xN!`가 보이는지, 버프 중 Q가 `OVERDRIVE FINISH!` + Ultra 셰이크인지 확인. 무기 교체/사망 시 오라가 바로 사라져야 합니다. 필드 광역 타격은 짧은 히트스톱이어야 하고, 처치 시 E/R 쿨다운이 바로 줄어야 합니다. 보스 앞에서 Skill1은 보스 앞에서 멈추고, 보스를 등지거나 필드에 보스가 없으면 18–22스터드를 그대로 이동해야 합니다. `Assets/VFX/VFX_Buff_Overdrive_*` 프리팹이 없어도 절차적 오라로 대체되며 경고는 없어야 합니다.
- `TASK-062`: Studio에서 B1 필드 몹이 흩어지지 않고 팩으로 모여 있는지, 한 마리를 치면 근처 팩이 같이 추격하는지, 처치 시 시체가 플레이어 반대쪽으로 밀리며 기울어지는지 확인. Reduced VFX에서는 넉백 거리가 짧고 점프가 없어야 합니다. 리스폰 후에는 다시 똑바로 서야 합니다.
- `TASK-063`: Studio에서 허공 평타/스킬은 게이지를 채우지 않아야 하고, 더미·몹·보스에 맞으면 차야 합니다. `Q`는 빗나가도 HUD 게이지가 바로 줄고, 서버 거절 시 바가 다시 서버 값으로 돌아와야 합니다. 무기 교체 후 게이지는 0이어야 합니다.
- `TASK-064`: Studio에서 대검 `C`는 아무 동작도 하지 않아야 하고, 모바일 우측 하단은 Attack/Jump/Dodge/Skill1/Skill2/Special 6버튼만 보여야 합니다. 차지 중 `C`로 단계를 건너뛸 수 없고, Idle에서 LMB를 유지하면 Charge3까지 홀드 시간으로만 올라가야 합니다. `Q`가 더미·몹·보스에 맞으면 `+N HP`가 뜨고 HP가 회복되어야 하며, 빗나가거나 회피되면 회복이 없어야 합니다. 풀피에서는 회복이 보이지 않아야 합니다.
- `TASK-065`: Studio에서 `Q`로 필드 몬스터 여러 마리를 치면 각 몬스터가 실제로 잃은 HP의 10%가 합산되어 회복되어야 합니다. 남은 HP 300인 몬스터에 1000 피해가 들어가면 회복 원값은 30이어야 합니다. 범위 안에 몬스터가 없으면 회복이 없어야 합니다. 보스·로비 PVP도 대상이 실제로 잃은 HP 기준이어야 합니다.
- *(이후 Studio 테스트 중 발견된 버그나 아이디어는 여기에 1줄씩 추가)*

---

## 7. 복귀 및 세션 시작용 복사 프롬프트

### 7.1 Cursor 단독 새 채팅 시작 시 (복사용)
```text
Read docs/CURSOR_SOLO_PROTOCOL.md first.
Follow the Ticket-First rule (next ID is listed in Section 6.1), keep Pure-Logic/Adapter separation and verify.ps1 green, and update Section 6 (Handoff Ledger) of docs/CURSOR_SOLO_PROTOCOL.md when finished.
Today's task: <여기에 원하는 작업 내용 입력>
```

### 7.2 Antigravity 토큰 복구 후 인계 재개 시 (복사용)
```text
Cursor 단독 작업 기간이 끝났습니다. docs/CURSOR_SOLO_PROTOCOL.md의 Section 6(Handoff Ledger)과 그 기간에 완료된 docs/tasks/TASK-XXX.md 티켓들을 읽고:
1) 아키텍처/하네스/SSOT 위반이나 드리프트가 없는지 리뷰해 주고,
2) Section 6.3에 쌓인 SSOT 문서(GDD/ARCHITECTURE/DATA_SCHEMA/ASSET_SPEC) 동기화 항목을 반영한 뒤,
3) 다음 작업 계획을 이어서 잡아 주세요.
```
