# WildHunter — Cursor Solo Operation Protocol & Antigravity Handoff Ledger

> **목적**: Antigravity(Gemini) 주간 토큰이 소진된 기간 동안 **Cursor 단독으로 작업을 이어가되, Antigravity 중심의 하네스 구조(SSOT 문서, 순수 Luau 코어, 티켓 기반 TDD, 검증 게이트)를 훼손하지 않고 유지**하기 위한 규약 및 실시간 인수인계 원장입니다.
>
> **핵심 원칙**: Cursor는 매 작업 시작 전 이 문서를 확인하고, **매 작업 완료 직후 아래 [6. 실시간 작업 원장(Handoff Ledger)]을 반드시 갱신**합니다. Antigravity 토큰이 복구되면 Antigravity는 이 문서 1개만 읽고 즉시 오케스트레이션과 리뷰를 재개합니다.

---

## 1. 기준선 스냅샷 (Handoff Baseline)

- **인계 시점**: `2026-12-14`
- **기준 Git 커밋**: `40a845a` (`feat: ground skinned bosses and add field mob collision with kill rewards (TASK-048-049)`)
- **최신 완료 티켓**: `TASK-079` (`TASK-050`~`TASK-065`, `TASK-068`~`TASK-079` Antigravity 리뷰 완료, `TASK-066`~`TASK-067` 리뷰 대기). 단독 작업 시작 기준은 `TASK-049` (`verify.ps1` → `PASS 469/469 (66 files)`, 로컬라이징 `294 keys`)
- **현재 대기/진행 티켓**: 없음 (`TASK-075`~`TASK-079` 3갈래 던전 & 6대 스펙 마일스톤 전 티켓 구현·리뷰 완료; `TASK-077`~`TASK-079` 커밋 전).
- **다음 신규 티켓 번호**: `TASK-080`
- **최근 환경 패치**: `TASK-066`에서 `default.project.json`의 `ServerStorage.Prefabs`와 `ReplicatedStorage.Animations`에 `"$ignoreUnknownInstances": true`를 넣음. `9abeff7`에 포함됨.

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
- **Last Updated**: `2026-12-18` *(`TASK-122` 구현 완료, 커밋 전. 아령 손목 동기·KO 바닥 밀착·더미 나가기 버튼.)*
- **Last Verified Commit**: `4f2ec6a` *(TASK-050~058: `0b0fd19`, TASK-059~062: `9161594`, TASK-063~065: `467402b`, TASK-066~072: `9abeff7`, TASK-073: `9bd02a9`, TASK-074: `090edd4`, TASK-075~076: `4f2ec6a`; `TASK-077`~`TASK-122`은 워킹트리)*
- **Latest Completed Task**: `TASK-122` (`TASK-050`~`TASK-122` 구현 완료.)*
- **Next Available Task ID**: `TASK-123`
- **Latest `verify.ps1` Result**: `PASS 690/690 (80 files)` — `TASK-122` 스킨 아령 클라이언트 본 동기, KO 넘어짐 바닥 밀착, 훈련 더미 나가기 화면 버튼. 이 티켓은 로컬라이징 파일을 수정하지 않았다.
- **Localization Keys**: `614 keys` *(워킹트리 CSV. 이 티켓은 키를 추가하지 않았다.)*

### 6.2 완료 티켓 원장 (Solo Completed Tasks)
*(Cursor는 `TASK-050`부터 완료한 모든 티켓을 아래 표에 시간순으로 추가합니다.)*

| Task ID | Date | Model | Summary (1~2줄) | Key Files Changed | `verify.ps1` | Commit | Antigravity Review |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| `TASK-050` | `2026-12-14` | `Grok 4.7 High` | 화이트박스 바닥 Z-fighting 제거, 1F/던전 500×500 평면 Terrain 자동 감지, 층별 Atmosphere 프리셋, Studio 평면 Terrain 생성 스크립트 | `EnvironmentRules.luau`, `EnvironmentRules.spec.luau`, `TerrainFloorProbe.luau`, `EnvironmentController.client.luau`, `LobbyWhiteboxAdapter.luau`, `DungeonRuntimeAdapter.luau`, `scripts/studio/generate_flat_terrain.luau` | `PASS 475/475 (67 files)` *(TASK-051/052 통합 검증 포함)* | `0b0fd19` | `REVIEWED` |
| `TASK-051` | `2026-12-14` | `Grok 4.7 High` | 1F 로비 바닥을 LeafyGrass 잔디, Cobblestone 광장·방사형 돌길, Ground 우리·더미 마당으로 칠함. `Terrain.Decoration` 끄고 참고 스크린샷 흙/잔디 색을 터레인 틴트로 고정 | `EnvironmentRules.luau`, `EnvironmentRules.spec.luau`, `scripts/studio/generate_flat_terrain.luau` | `PASS 475/475 (67 files)` | `0b0fd19` | `REVIEWED` |
| `TASK-052` | `2026-12-14` | `Grok 4.7 High` | 터레인 걸음면을 기준 바닥으로 2스터드 낮추고, 로비 중앙 돌 영역을 반지름 75의 Slate 평판으로 교체 | `EnvironmentRules.luau`, `EnvironmentRules.spec.luau`, `scripts/studio/generate_flat_terrain.luau` | `PASS 475/475 (67 files)` | `0b0fd19` | `REVIEWED` |
| `TASK-053` | `2026-12-14` | `Grok 4.7 High` | 보스 스킬 장판을 터레인 걸음면 위로 올려 피해 범위가 보이게 함. 사용자 Studio 확인 완료 | `EnvironmentRules.luau`, `EnvironmentRules.spec.luau`, `DungeonRuntimeAdapter.luau` | `PASS 476/476 (67 files)` | `0b0fd19` | `REVIEWED + STUDIO CONFIRMED` |
| `TASK-054` | `2026-12-14` | `Grok 4.7 High` | 던전 보스 투기장 터레인을 한 평면으로 고정해 장판이 바닥에 묻히지 않게 함 | `EnvironmentRules.luau`, `EnvironmentRules.spec.luau`, `scripts/studio/generate_flat_terrain.luau` | `PASS 477/477 (67 files)` | `0b0fd19` | `REVIEWED` |
| `TASK-055` | `2026-12-14` | `Grok 4.7 High` | B1 보스 바닥 재질을 Rock에서 Limestone으로 바꿔 같은 높이의 평면으로 만듦. Studio에 반영됨 | `EnvironmentRules.luau`, `EnvironmentRules.spec.luau`, `scripts/studio/generate_flat_terrain.luau` | `PASS 477/477 (67 files)` | `0b0fd19` | `REVIEWED` |
| `TASK-056` | `2026-12-14` | `Grok 4.7 High` | 던전 시트에서 OriginY를 빼고 EntryMode, BossArenaDiameter(200), PortalToBossDist(180)를 추가. 입구를 가장자리(z=210)로 옮기고 보스 구역 지름 200, 테두리는 높이 30의 박스 4개 | `DungeonDataSheet.xlsx`, `DungeonLayoutRules.luau`, `DungeonTableLoader.luau`, `EnvironmentRules.luau`, `FieldMobDomain.luau`, `generate_flat_terrain.luau` | `PASS 478/478 (67 files)` | `0b0fd19` | `REVIEWED` |
| `TASK-057` | `2026-12-14` | `Grok 4.7 High` | 울타리 슬롯 높이로 던전 인스턴스를 만들고, 입장 UI의 생성/참가 버튼으로 개인·파티 던전을 나눔 | `DungeonRuntimeDomain.luau`, `DungeonRuntimeAdapter.luau`, `IdleLoopAdapter.luau`, `DungeonHudController.client.luau`, `WildHunter.csv` | `PASS 478/478 (67 files)` | `0b0fd19` | `REVIEWED (BUG FOUND -> TASK-066)` |
| `TASK-058` | `2026-12-14` | `Grok 4.7 High` | 로비와 스테이지 1 터레인을 같은 점유율의 한 평면으로 다시 칠함. 스테이지는 현재 시트(지름 150, 거리 180)의 입구·보스 입구·보스 원 위치에 맞춤. 로비 돌은 출렁이는 Slate 대신 Pavement | `EnvironmentRules.luau`, `EnvironmentRules.spec.luau`, `scripts/studio/generate_flat_terrain.luau` | `PASS 478/478 (67 files)` | `0b0fd19` | `REVIEWED` |
| `TASK-059` | `2026-12-15` | `Grok 4.7 High` | PC 점프는 Space, 회피는 LeftShift. 공중에서는 공격/스킬/회피를 막고, 전투·CC·히트스톱 중에는 점프를 잠금. 모바일 우측 하단 7버튼 터치 패드에 Jump를 넣고 기본 TouchJumpButton을 숨김 | `ResponsiveUiRules.luau`, `CombatController.client.luau`, `ResponsiveUiRules.spec.luau` | `PASS 479/479 (67 files)` | `9161594` | `REVIEWED` |
| `TASK-060` | `2026-12-15` | `Grok 4.7 High` | HitEnd 이후 스킬 캔슬, 풀차지 오버드라이브 버프, 광역 타격 상한 16, 필드 처치 시 스킬 쿨다운 감소를 순수 전투 코어에 넣음 | `CombatTableLoader.luau`, `CombatActionFSM.luau`, `CombatSessionDomain.luau`, 관련 unit spec 3개 | `PASS 482/482 (67 files)` | `9161594` | `REVIEWED` |
| `TASK-061` | `2026-12-15` | `Grok 4.7 High` | 풀차지 오버드라이브 바디 VFX, Q 피니시 연출, Skill1 보스 소프트스톱, 필드 히트스톱/처치 쿨다운 동기화를 런타임에 연결 | `VfxContractRules.luau`, `CombatFeelRules.luau`, `VfxManager.luau`, `CombatRuntimeAdapter.luau`, `CombatController.client.luau`, `DungeonRuntimeAdapter.luau`, 관련 unit spec 2개 | `PASS 485/485 (67 files)` | `9161594` | `REVIEWED` |
| `TASK-062` | `2026-12-15` | `Grok 4.7 High` | 필드 몹을 5–7마리 팩으로 스폰하고, 팩 피격 시 근처 미피격 몹이 연쇄 어그로되며, 처치 시 클라이언트 넉백 텀블을 재생 | `FieldMobDomain.luau`, `FieldMobController.client.luau`, `FieldFarming.spec.luau` | `PASS 487/487 (67 files)` | `9161594` | `REVIEWED` |
| `TASK-063` | `2026-12-15` | `Grok 4.7 High` | 전투 게이지는 적중 시에만 차고, Special(`Q`)은 사용 즉시 서버가 소모. 클라이언트는 로컬 예측 차감 후 `CombatGauge` 속성으로 서버 값을 따라감 | `CombatActionFSM.luau`, `CombatSessionDomain.luau`, `CombatRuntimeAdapter.luau`, `CombatController.client.luau`, 관련 unit spec 2개 | `PASS 489/489 (67 files)` | `467402b` | `REVIEWED` |
| `TASK-064` | `2026-12-15` | `Grok 4.7 High` | 대검 태클(`10110`)과 `C`/모바일 태클 버튼을 제거하고, Special(`Q`)이 실제 피해의 `LifestealPct`만큼 HP를 흡수 | `WeaponMoveDataSheet.xlsx`, `CombatActionFSM.luau`, `CombatTableLoader.luau`, `CombatSessionDomain.luau`, `CombatRuntimeAdapter.luau`, `CombatController.client.luau`, `ResponsiveUiRules.luau` | `PASS 490/490 (67 files)` | `467402b` | `REVIEWED` |
| `TASK-065` | `2026-12-15` | `Grok 4.7 High` | Special(`Q`) 흡수를 대상이 실제로 잃은 HP 기준으로 바꾸고, 필드 광역은 몬스터별 HP 손실을 합산하며 남은 HP를 넘는 피해는 회복에서 뺌 | `CombatSessionDomain.luau`, `FieldMobDomain.luau`, `CombatRuntimeAdapter.luau`, `DungeonRuntimeAdapter.luau`, 관련 unit spec 2개 | `PASS 492/492 (67 files)` | `467402b` | `REVIEWED` |
| `TASK-066` | `2026-12-15` | `Grok 4.7 High` | 파티 던전 `참가`가 `entryMode`/`canJoin`/음수 `UserId`를 읽고, 보스 피격 HUD는 `pushFloor(ownerId)`로 즉시 갱신. Animations·Prefabs에 `$ignoreUnknownInstances`를 되돌리고 `Combat.Tackle.Btn`을 삭제 (`300 -> 299`) | `DungeonHudController.client.luau`, `DungeonRuntimeAdapter.luau`, `default.project.json`, `WildHunter.csv`, `DungeonRuntimeDomain.spec.luau` | `PASS 493/493 (67 files)` | `9abeff7` | `PENDING` |
| `TASK-067` | `2026-12-15` | `Grok 4.7 High` | HitEnd 스킬 캔슬을 적중 확인형으로 바꿈. Normal3·풀차지·Skill2·Special은 맞은 뒤에만 HitEnd에서 캔슬되고, Skill1은 빗나가도 R/Q로 이어짐. 회피는 DodgeCancel에서 그대로 캔슬 | `CombatActionFSM.luau`, `CombatController.client.luau`, `CombatActionFSM.spec.luau` | `PASS 494/494 (67 files)` | `9abeff7` | `PENDING` |
| `TASK-068` | `2026-12-15` | `Grok 4.7 High` | 14슬롯 슬롯 아이덴티티, 5등급 연속/단계 어픽스 굴림, 좁은 풀 오버플로(+30%), 7종 단계 클램프와 치명타 80%·방어 K=250 공식을 순수 규칙으로 넣음. 런타임 장착/드랍 연결은 `TASK-069` | `EquipmentAffixRules.luau`, `EquipmentAffixRules.spec.luau` | `PASS 501/501 (68 files)` | `9abeff7` | `REVIEWED` |
| `TASK-069` | `2026-12-15` | `Claude Sonnet 5.5` | 스키마 v4→v5(`UpperArm→Belt`, `LowerArm→Bracers`, `EarringL→Earring`, `EarringR` 해제, 악세서리 어픽스 하이드레이션), `affixes` 저장·검증, 제작/보스 드랍 어픽스 굴림, 하이브리드 스탯 집계(방어·단계 스탯·기본 치명 5%/상한 80%), Charm·Tier·BonusDefense 시트와 상수 4종, 장비 HUD 슬롯 키 호환 | `DataConfig.luau`, `CraftingRules.luau`, `AccessoryDropRules.luau`, `EquipmentStatsRules.luau`, `EquipmentTableLoader.luau`, `EquipmentSessionDomain.luau`, `IdleSessionDomain.luau`, `EquipmentRuntimeAdapter.luau`, `EquipmentHudController.client.luau`, 시트 3종, `WildHunter.csv`, 관련 spec | `PASS 518/518 (69 files)` | `9abeff7` | `REVIEWED` |
| `TASK-070` | `2026-12-15` | `Grok 4.7 High` | 스킬 트리를 장비 11스탯과 겹치지 않는 12노드(`WeaponType=All`)로 교체. E는 헌터 Lv.2, R은 Lv.4에 해금되고, 돌진 거리/범위/쿨/피해와 회피 쿨·부위 파괴·기절·매직 파인드만 올린다. 잠긴 스킬은 FSM·서버가 막고, 클라이언트 E/R 버튼에 해금 레벨을 표시 | `SkillTreeDataSheet.xlsx`, `SkillTreeRules.luau`, `CombatTableLoader.luau`, `CombatActionFSM.luau`, `CombatSessionDomain.luau`, `EquipmentSessionDomain.luau`, `EquipmentRuntimeAdapter.luau`, `CombatRuntimeAdapter.luau`, `CombatController.client.luau`, `WildHunter.csv` | `PASS 522/522 (69 files)` | `9abeff7` | `REVIEWED` |
| `TASK-071` | `2026-12-15` | `Grok 4.7 High` | 필드 몹과 보스가 14슬롯 무기·방어구·악세서리를 직접 떨어뜨림. 매직 파인드가 확률(상한 75%)과 상위 등급 비중을 올리고, 가방 200칸이 넘으면 `EquipmentInventoryFull`. 전설 이상 무기·방어구도 1층 로비에 방송 | `EquipmentDropRules.luau`, `EquipmentSessionDomain.luau`, `EquipmentRuntimeAdapter.luau`, `DungeonRuntimeAdapter.luau`, `LobbyBroadcastRules.luau`, `ConstDataSheet.xlsx` | `PASS 529/529 (70 files)` | `9abeff7` | `REVIEWED` |
| `TASK-072` | `2026-12-15` | `Grok 4.7 High` | 11종 하이브리드 장비 스탯을 전투·방치 런타임에 연결. 방어 K=250과 초과회복 보호막, 집중 차지/게이지/풀차지 +10%, 이동·회피 거리·벽 레이캐스트·회피 후 가속, 에너지 재생, 스킬 회복·슈퍼아머, 우리 골드·오프라인 캡, 더미 숙련·로비 무료 Special | `DamageRules.luau`, `PenIdleRules.luau`, `MasteryRules.luau`, `CombatActionFSM.luau`, `IdleSessionDomain.luau`, `CombatSessionDomain.luau`, `EquipmentRuntimeAdapter.luau`, `CombatRuntimeAdapter.luau`, `DungeonRuntimeAdapter.luau`, `IdleLoopAdapter.luau`, `CombatController.client.luau` | `PASS 541/541 (70 files)` | `9abeff7` | `REVIEWED` |
| `TASK-073` | `2026-12-15` | `Grok 4.7 High` | 14슬롯 장비 HUD, 어픽스 잠금/분해 인스펙터, 11스탯 요약(`Lv.X/MAX`, MAX 퍽, `+N 초과`), E/R/유틸 스킬 탭. 단계 최대 레벨은 `resolveStageSummary`로 읽고, 드랍·방어·우리 골드 클램프는 시드 LCG 시뮬로 확인 | `EquipmentUiRules.luau`, `EquipmentUiRules.spec.luau`, `DiabloFarmingBalance.spec.luau`, `EquipmentHudController.client.luau`, `WildHunter.csv` | `PASS 548/548 (72 files)` | `9bd02a9` | `REVIEWED` |
| `TASK-074` | `2026-12-15` | `Grok 4.7 High` | 하단 핫바 위에 TempShield 보호막 바를 띄우고, 필드/보스 전리품이 `droppedGear`의 무기·방어구·악세서리를 등급순으로 보여 준다. `droppedGear`가 있으면 레거시 accessory를 중복하지 않고, 가방이 가득 차거나 에픽 이상이면 경고/토스트를 띄운다 | `EquipmentUiRules.luau`, `EquipmentUiRules.spec.luau`, `CombatController.client.luau`, `FieldMobController.client.luau`, `DungeonHudController.client.luau`, `WildHunter.csv` | `PASS 551/551 (72 files)` | `090edd4` | `REVIEWED` |
| `TASK-075` | `2026-12-15` | `Grok 4.7 High` | Center/Left/Right 3갈래 길과 South/West/East 보스 문을 순수 레이아웃에 추가. 원형 벽은 항상 고체이고 문 실 3개만 봉인에 따라 닫힌다. 막힌 입장은 가장 가까운 문 밖으로 되돌림. 기존 층 앵커는 유지 | `DungeonLayoutRules.luau`, `DungeonLayoutRules.spec.luau`, `DungeonRuntimeAdapter.luau` | `PASS 555/555 (72 files)` | `4f2ec6a` | `REVIEWED` |
| `TASK-076` | `2026-12-15` | `Grok 4.7 High` | B1–B15에 3갈래 팩과 사이드 기능을 넣고 엘리트 11–13을 추가. 팩은 95스터드 안에서만 나타나고, 필드 리스폰은 없다. 엘리트 처치는 75% 상한을 건너뛰는 확정 장비 드랍이다 | `DungeonTableLoader.luau`, `FieldMobDomain.luau`, `EquipmentDropRules.luau`, `EquipmentRuntimeAdapter.luau`, `DungeonRuntimeAdapter.luau`, `FieldMobController.client.luau`, `DungeonDataSheet.xlsx`, `MonsterDataSheet.xlsx`, `ConstDataSheet.xlsx`, `WildHunter.csv` | `PASS 562/562 (72 files)` | `4f2ec6a` | `REVIEWED` |
| `TASK-077` | `2026-12-15` | `Grok 4.7 High` | 보스 문은 투기장 입장만으로는 닫히지 않고, 투기장 안 사냥꾼이 어그로 반경 안에 들거나 먼저 맞출 때 봉인된다. 전멸·이탈은 보스를 1인 풀피로 스폰에 되돌리고, 처치 후에는 리스폰 없이 10초 뒤 전원(케이지 포함)이 로비로 돌아간다 | `DungeonSessionRules.luau`, `DungeonRuntimeDomain.luau`, `DungeonRuntimeAdapter.luau`, `DungeonSessionRules.spec.luau`, `DungeonRuntimeDomain.spec.luau`, `BossPartCombatSim.spec.luau`, `Zone1EconomyBalance.spec.luau` | `PASS 566/566 (72 files)` | `uncommitted` | `REVIEWED` |
| `TASK-078` | `2026-12-15` | `Grok 4.7 High` | 파티 가능 층은 솔로/파티로 만들고, 솔로는 보스 봉인 중에도 파티로 연다. 처치 후·비소유자·솔로 전용 층은 거절한다. 선택창에 방장 닉네임 하위 행과 10초 귀환 배너를 띄운다 | `DungeonRuntimeDomain.luau`, `DungeonRuntimeAdapter.luau`, `DungeonHudController.client.luau`, `WildHunter.csv`, `DungeonRuntimeDomain.spec.luau` | `PASS 568/568 (72 files)` | `uncommitted` | `REVIEWED` |
| `TASK-079` | `2026-12-15` | `Grok 4.7 High` | 우측 길 버프 제단을 인스턴스당 1회만 켜고, 그 인스턴스의 헌터에게 60초 동안 공격 +25%와 이동 +20%를 준다. 나가기·사망·해산·층 전환·참가·만료 때 속성을 지운다. 필드/보스 피해와 이동속도·하단 배지에만 연결한다 | `DungeonShrineRules.luau`, `DungeonShrineRules.spec.luau`, `DungeonRuntimeAdapter.luau`, `CombatRuntimeAdapter.luau`, `CombatController.client.luau`, `WildHunter.csv` | `PASS 572/572 (73 files)` | `uncommitted` | `REVIEWED` |
| `TASK-080` | `2026-12-16` | `Grok 4.7 High` | 1F 울타리를 50×100으로 늘리고 우리 8칸을 오른쪽 벽에 일렬로 둔다. 더미와 업그레이드 간판을 입구 왼쪽 12스터드로 옮기고, 주인 프로필만 1.5배 높인다. 스폰·던전 귀환은 훈련장 출구에서 울타리를 보게 하고, 오프라인 골드는 확인 모달로 연다 | `LobbyLayoutRules.luau`, `EnvironmentRules.luau`, `LobbyWhiteboxAdapter.luau`, `IdleLoopAdapter.luau`, `DungeonRuntimeAdapter.luau`, `IdleSessionDomain.luau`, `LobbySignboardController.client.luau`, `IdleHudController.client.luau`, `ConstDataSheet.xlsx`, `WildHunter.csv` | `PASS 574/574 (73 files)` | `uncommitted` | `PENDING` |
| `TASK-081` | `2026-12-16` | `Grok 4.7 High` | 훈련 더미를 R15 목각 리그로 바꾸고 머리 위 이름을 뺐다. 자동 훈련은 시계 방향 궤도에서 무기 LMB 콤보와 피격 스핀을 재생하고, 숙련도는 1초마다 소리 없이 오른다. 바닥 링은 훈련 중 호박색이다 | `DummyReactionRules.luau`, `DummyAutoTrainRules.luau`, `LobbyWhiteboxAdapter.luau`, `IdleSessionDomain.luau`, `IdleLoopAdapter.luau`, `LobbySignboardController.client.luau`, `CombatController.client.luau`, `ConstDataSheet.xlsx` | `PASS 578/578 (74 files)` | `uncommitted` | `PENDING` |
| `TASK-082` | `2026-12-16` | `Grok 4.7 High` | 우리 케이지 큐를 8칸으로 늘리고 `slotIndex`를 부화 전까지 고정했다. 머리 위 테이밍 시간은 클라이언트가 0.5초마다 그리고, 동료는 uid로 맞춰 부화·업그레이드 때 위치가 초기화되지 않는다. 갓 부화한 동료는 그 케이지 패드에서 나온다 | `PenIdleRules.luau`, `PenWorldRules.luau`, `DataConfig.luau`, `IdleSessionDomain.luau`, `IdleLoopAdapter.luau`, `PenWorldController.client.luau`, `ConstDataSheet.xlsx` | `PASS 582/582 (74 files)` | `uncommitted` | `PENDING` |
| `TASK-083` | `2026-12-16` | `Grok 4.7 High` | 더미 링과 목각을 걸음면에 붙이고, Space 퇴장 후 WASD가 링으로 되돌아가지 않게 했다. 훈련 중 카메라는 더미를 보고, 업그레이드 간판은 머리 위 빌보드다. HUD 부화도 열린 케이지 패드에서 동료를 낸다 | `DummyAutoTrainRules.luau`, `LobbyWhiteboxAdapter.luau`, `IdleLoopAdapter.luau`, `LobbySignboardController.client.luau`, `CombatController.client.luau` | `PASS 582/582 (74 files)` | `uncommitted` | `PENDING` |
| `TASK-084` | `2026-12-16` | `Grok 4.7 High` | 훈련 더미 프리팹을 `TrainingDummy_Lv1..10`으로 늘리고 레벨과 1:1로 맞췄다. 장착한 R15는 뿌리와 받침대만 고정해 피격 스핀이 `DummyPrefabVisual`의 Motor6D를 돌린다 | `PrefabContractRules.luau`, `LobbyWhiteboxAdapter.luau`, `LobbySignboardController.client.luau`, `PrefabContractRules.spec.luau` | `PASS 582/582 (74 files)` | `uncommitted` | `PENDING` |
| `TASK-085` | `2026-12-16` | `Grok 4.7 High` | 더미 업그레이드 간판을 머리 위 3D 판 + 고정 크기 SurfaceGui로 바꿨다. 피격 스핀은 Motor6D.C0로 돌리고, 대검 등 각도를 눕혔으며, 자동 훈련 중 무기를 손에 쥔다 | `LobbyLayoutRules.luau`, `LobbyWhiteboxAdapter.luau`, `IdleLoopAdapter.luau`, `CombatRuntimeAdapter.luau`, `LobbySignboardController.client.luau`, `LobbyLayoutRules.spec.luau` | `PASS 583/583 (74 files)` | `uncommitted` | `PENDING` |
| `TASK-086` | `2026-12-16` | `Grok 4.7 High` | 더미 피격 스핀 3단계를 곧게 세우고, 간판 글자 크기를 되돌렸으며, `LobbyDummySignHeightY=12.5`로 더미 간판을 높였다 | `DummyReactionRules.luau`, `LobbyLayoutRules.luau`, `LobbyWhiteboxAdapter.luau`, `LobbySignboardController.client.luau`, `ConstDataSheet.xlsx`, 관련 spec 2개 | `PASS 585/585 (74 files)` | `uncommitted` | `PENDING` |
| `TASK-087` | `2026-12-16` | `Grok 4.7 High` | 등 칼집을 오른쪽으로 옮기고, 훈련 더미 정면이 로비 중심을 보게 했으며, 더미 타격음을 `DummyHit`(Id 34)로 분리했다 | `SoundDataSheet.xlsx`, `CombatFeelRules.luau`, `LobbyLayoutRules.luau`, `CombatRuntimeAdapter.luau`, `LobbyWhiteboxAdapter.luau`, `CombatController.client.luau`, 관련 spec 3개 | `PASS 587/587 (74 files)` | `uncommitted` | `PENDING` |
| `TASK-088` | `2026-12-16` | `Grok 4.7 High` | 스튜디오 F7 치트에 골드 수량 변경을 추가했다. 대상 0은 골드를 그 수량으로 맞추고(0 허용), 대상 1은 기존 `grantGold`로 더한다. 상한은 `1e250` | `CheatRules.luau`, `IdleSessionDomain.luau`, `IdleLoopAdapter.luau`, `CheatRuntimeAdapter.luau`, `CheatController.client.luau`, `WildHunter.csv` | `PASS 589/589 (74 files)` | `uncommitted` | `PENDING` |
| `TASK-089` | `2026-12-16` | `Grok 4.7 High` | 빈 로비 플롯을 `ServerStorage`에 숨기고, 포획 케이지 머리 위 타이머를 0.25초 카운트다운·진행 바로 고쳤다. 일반·엘리트 몹의 케이지 드랍은 0%이고 보스만 100%다 | `MonsterDataSheet.xlsx`, `FieldMobDomain.luau`, `LobbyWhiteboxAdapter.luau`, `IdleLoopAdapter.luau`, `PenWorldController.client.luau`, 관련 spec 4개 | `PASS 589/589 (74 files)` | `uncommitted` | `PENDING` |
| `TASK-090` | `2026-12-16` | `Grok 4.7 High` | 케이지 들기를 상체 고정 양손 포즈와 `UpperTorso` 용접으로 바꿨다. 우리 보스는 1.0배 직립 피벗·발 오프셋으로 걷고, 배회 범위는 몸 반지름과 벽 여백만큼 줄어든다 | `PenWorldRules.luau`, `AnimationContractRules.luau`, `PlayerCommon.model.json`, `IdleLoopAdapter.luau`, `MobR15AnimFallback.luau`, `CombatController.client.luau`, `PenWorldController.client.luau`, 관련 spec 2개 | `PASS 592/592 (74 files)` | `uncommitted` | `PENDING` |
| `TASK-091` | `2026-12-16` | `Grok 4.7 High` | 우리 울타리를 10단계 `PenFence_Lv1..10`으로 1:1 매핑했다. 1–4·6·7·9는 열린 문이고, 5·8·10은 하단 Y=20인 아치다. 화이트박스에 단계별 장식과 절약된 조명·파티클을 넣었다 | `FacilityUpgradeDataSheet.xlsx`, `PenWorldRules.luau`, `PrefabContractRules.luau`, `LobbyWhiteboxAdapter.luau`, `PenWorldController.client.luau`, 관련 spec 3개 | `PASS 593/593 (74 files)` | `uncommitted` | `PENDING` |
| `TASK-092` | `2026-12-16` | `Grok 4.7 High` | 테이밍된 우리 보스가 던전 전투 걷기 대신 곧은 이족보행 `Boss_Pen_Idle` / `Boss_Pen_Walk`를 재생한다. 상체는 숙이지 않고 팔은 옆에 늘어뜨린다 | `AnimationContractRules.luau`, `Boss.model.json`, `MobR15AnimFallback.luau`, `AnimationContractRules.spec.luau` | `PASS 593/593 (74 files)` | `uncommitted` | `PENDING` |
| `TASK-093` | `2026-12-16` | `Grok 4.7 High` | 부화 케이지 타이머가 복제 전에 빠지지 않고 서버 시계로 줄어든다. 던전에서는 들기 행동 바를 숨기고 서버가 우리/가방 처리를 거절한다. 들기 높이는 0.3스터드 낮추고, 자동 훈련 배너는 없앴다 | `CageCarryRules.luau`, `PenWorldRules.luau`, `IdleLoopAdapter.luau`, `PenWorldController.client.luau`, `IdleHudController.client.luau`, `LobbySignboardController.client.luau`, 관련 spec 2개 | `PASS 605/605` *(TASK-093 통과. `DodgeMoveDist` 테스트를 시트 값 15에 맞춤)* | `uncommitted` | `PENDING` |
| `TASK-094` | `2026-12-16` | `Grok 4.7 High` | 훈련 더미가 로비 중심을 보게 하고, 업그레이드 모델은 메시·텍스처가 끝난 뒤에만 커진다. 울타리 업그레이드 포프는 우리 전체를 덮는다 | `LobbyLayoutRules.luau`, `PenWorldRules.luau`, `LobbyWhiteboxAdapter.luau`, `VfxManager.luau`, `PenWorldController.client.luau`, 관련 spec 2개 | `PASS 605/605` *(TASK-094 통과. `DodgeMoveDist` 테스트를 시트 값 15에 맞춤)* | `uncommitted` | `PENDING` |
| `TASK-095` | `2026-12-16` | `Grok 4.7 High` | 더미 프리로드가 Plugin 전용 `SurfaceAppearance.ColorMap`을 읽지 않아 로비 서버 부팅이 그 오류로 멈추지 않는다 | `LobbyWhiteboxAdapter.luau`, `PenWorldController.client.luau` | `PASS 605/605` *(TASK-095 통과. `DodgeMoveDist` 테스트를 시트 값 15에 맞춤)* | `uncommitted` | `PENDING` |
| `TASK-096` | `2026-12-16` | `Grok 4.7 High` | Diablo HUD 순수 규칙을 넣었다. 오브·PVP 색, 10칸 헌터 경험치, 스킬 쿨 문자, 로비 PVP, 친구 보너스. 설정 기어는 좌상단, Beasts는 우측 중앙, 터치 Option B 바는 500×132. 클라이언트 배선은 `TASK-097`/`TASK-098` | `UIThemeTokens.luau`, `ResponsiveUiRules.luau`, `DiabloHudRules.luau`, 관련 spec 3개 | `PASS 615/615 (75 files)` | `uncommitted` | `PENDING` |
| `TASK-097` | `2026-12-16` | `Grok 4.7 High` | 로비 던전 버튼을 숨기고, 설정은 탑바 원형 기어, Beasts는 우측 중앙 88 발바닥 버튼으로 옮겼다. Place/Tame/PVP 레일을 빼고, 좌하단은 친구 보너스·숙련·골드 숫자 스택이다. 전투 오브 HUD는 `TASK-098` | `DungeonHudController.client.luau`, `SettingsController.client.luau`, `PenRosterController.client.luau`, `IdleHudController.client.luau` | `PASS 615/615 (75 files)` | `uncommitted` | `PENDING` |
| `TASK-098` | `2026-12-16` | `Grok 4.7 High` | 하단 핫바(무기 1–4, 무기 이름, 차지 바)를 Diablo 양 오브 HUD로 바꿨다. 터치에서는 스킬 칸을 숨기고 기존 6버튼 패드에 쿨다운을 그린다. 헌터 레벨/경험치 속성은 로비 입장과 경험치 지급 때 복제된다 | `DiabloHudBar.luau`, `CombatController.client.luau`, `IdleLoopAdapter.luau`, `EquipmentRuntimeAdapter.luau` | `PASS 615/615 (75 files)` | `uncommitted` | `PENDING` |
| `TASK-099` | `2026-12-16` | `Grok 4.7 High` | HudIcons `9001..9021`을 `HudIconUtil`로 HUD에 연결했다. 설정 기어는 탑바 스트립에 두고, HP/에너지 오브는 `UIGradient` 원형 마스크로 채우며, PVP는 에너지 오브 안쪽에 둔다. 아틀라스가 없으면 기존 벡터 아이콘이 남는다 | `HudIconUtil.luau`, `DiabloHudRules.luau`, `DiabloHudBar.luau`, `SettingsController.client.luau`, `EquipmentHudController.client.luau`, `PenRosterController.client.luau`, `IdleHudController.client.luau`, `CombatController.client.luau` | `PASS 618/618 (75 files)` | `uncommitted` | `PENDING` |
| `TASK-100` | `2026-12-16` | `Grok 4.7 High` | 설정 기어를 탑바 버튼 하단에 맞추고, 하단 HUD에 Deep Slate 하우징과 이징 게이지·피해 잔상·메니스커스를 넣었다. 기어·발바닥을 제외한 HUD 아이콘을 120%로 키우고, 모바일 터치는 아이콘만 있는 원형 버튼이다. 기본 HP 바는 끈다 | `ResponsiveUiRules.luau`, `DiabloHudRules.luau`, `DiabloHudBar.luau`, `SettingsController.client.luau`, `DungeonHudController.client.luau`, `EquipmentHudController.client.luau`, `IdleHudController.client.luau`, `CombatController.client.luau` | `PASS 621/621 (75 files)` | `uncommitted` | `PENDING` |
| `TASK-101` | `2026-12-16` | `Grok 4.7 High` | HP/에너지가 가만히 있을 때 오브가 출렁이지 않는다. `fitText` 화면 픽셀 하한을 8로 묶어 운반 바와 로비 복귀 글자가 잘리지 않게 했다. 경험치 바는 세로 베벨이고 PC 전투 바는 664로 스킬에 붙는다 | `ResponsiveCanvas.luau`, `ResponsiveUiRules.luau`, `DiabloHudRules.luau`, `DiabloHudBar.luau`, `IdleHudController.client.luau`, `DungeonHudController.client.luau` | `PASS 621/621 (75 files)` | `uncommitted` | `PENDING` |
| `TASK-102` | `2026-12-17` | `Grok 4.7 High` | 12스탯 v2 슬롯 매트릭스, 등급별 랜덤 어픽스 0/0/1/2/3, 전투 단계 Max Lv.5, Charm 고정 3줄과 드랍 제외, Mythic 가중치를 Common에서 옮겨 2배. 제작과 보스 악세서리 지급은 `mythicDoubleActive`를 넘긴다 | `EquipmentAffixRules.luau`, `EquipmentTableLoader.luau`, `AccessoryDropRules.luau`, `EquipmentDropRules.luau`, `CraftingRules.luau`, `EquipmentStatsRules.luau`, `EquipmentSessionDomain.luau` | `PASS 624/624 (75 files)` | `uncommitted` | `PENDING` |
| `TASK-103` | `2026-12-17` | `Grok 4.7 High` | 풀세이프 3열 장비 UI의 인라인 비교, `RingL`/`RingR` 대상, 단계 스킬·세트 증감, Auto Best 점수를 순수 규칙으로 넣음. 좌·중앙 열은 비율 고정이고 가방 열은 20:9에서 5–6칸으로 늘어난다. 클라이언트 배선은 `TASK-104` | `EquipmentUiRules.luau`, `ResponsiveUiRules.luau`, 관련 spec 2개 | `PASS 629/629 (75 files)` | `uncommitted` | `PENDING` |
| `TASK-104` | `2026-12-17` | `Grok 4.7 High` | 장비 창을 풀세이프 3열로 바꾸고, 열리는 동안 `FullSafeModalOpen`으로 좌측 레일·좌하단 재화·Diablo HUD·터치 패드·던전 HUD·야수 버튼을 숨김. 설정 기어는 그대로. EquipIcons 페이지 1 AssetId `129371615818049` | `EquipIconsPages.luau`, `EquipmentHudController.client.luau`, `IdleHudController.client.luau`, `CombatController.client.luau`, `DungeonHudController.client.luau`, `PenRosterController.client.luau` | `PASS 629/629 (75 files)` | `uncommitted` | `PENDING` |
| `TASK-105` | `2026-12-17` | `Grok 4.7 High` | 장비 무기를 `WeaponItemDataSheet` 9종으로 읽고, 방어구는 `BaseMaxHP`, 악세서리는 `BaseAttackPower`만 고정 스탯으로 쓴다. 새 계정과 빈 프로필에 스타터 대검 `1000`을 지급·장착하고, 제작 탭과 필드/보스 드랍에서는 뺀다. EquipIcons 페이지 1 AssetId `135519797364552` | `EquipmentTableLoader.luau`, `CraftingRules.luau`, `AccessoryDropRules.luau`, `EquipmentDropRules.luau`, `DataConfig.luau`, `EquipmentRuntimeAdapter.luau`, `EquipmentHudController.client.luau`, `EquipIconsPages.luau` | `PASS 634/634 (75 files)` | `uncommitted` | `PENDING` |
| `TASK-106` | `2026-12-17` | `Grok 4.7 High` | 장비 모달을 Roblox TopBar 아래(`modalTop` 기본 84)로 내리고, 방어구 세트 보너스는 `enableSetBonuses == true`일 때만 켠다. `AutoEquipBest` 한 요청이 장착 중인 무기 타입을 유지한 채 무기·방어구 8·악세서리 5를 한 번에 장착한다. 클라이언트 배선은 `TASK-107` | `ResponsiveUiRules.luau`, `EquipmentUiRules.luau`, `EquipmentStatsRules.luau`, `EquipmentSessionDomain.luau`, `EquipmentRuntimeAdapter.luau` | `PASS 635/635 (75 files)` | `uncommitted` | `PENDING` |
| `TASK-107` | `2026-12-17` | `Claude Sonnet 5.5` | 15종 9-Slice 스킨과 HudIcons 50스프라이트 아틀라스를 Studio MCP로 올리고 `UiSkinAssets`로 등록했다. `UITheme`/`PopButton`/`GradeCard`에 스킨 면을 넣고, 장비 모달은 목업대로 3열(보드·능력치·가방), 빈 슬롯 실루엣, 스탯 아이콘, 등급 프레임·선택 글로우, 세트 UI 제거, `AutoEquipBest` 단일 호출, `ScrollBarThickness = 0`로 다시 짰다. 스킨 AssetId는 `UiSkinAssets.luau`, HudIcons 페이지 1은 `78325138855295` | `UiSkinAssets.luau`, `HudIconsPages.luau`, `HudIconUtil.luau`, `UITheme.luau`, `PopButton.luau`, `GradeCard.luau`, `EquipmentHudController.client.luau`, `WildHunter.csv` | `PASS 635/635 (75 files)` | `uncommitted` | `PENDING` |
| `TASK-108` | `2026-12-17` | `Grok 4.7 High` | `IdleStateSync`가 1초마다 `render()`를 호출해 Staged Skills 스크롤이 맨 위로 튀고 오른쪽 가장자리가 깜빡이던 문제를 고쳤다. 숙련·골드만 제자리 갱신하고, 스크롤 프레임은 유지한 채 `CanvasPosition.Y`를 복원한다. 모바일에서 TOTAL STATS 겹침, 빈 슬롯 글자 잘림, 스킬 행 액센트 바 모서리 침범을 고쳤다 | `EquipmentHudController.client.luau` | `PASS 635/635 (75 files)` | `uncommitted` | `PENDING` |
| `TASK-109` | `2026-12-17` | `Grok 4.7 High` | 스킬 트리를 5허브 13노드로 바꿨다. 스킬 포인트는 Lv 1–99 합으로 다시 계산하고, E는 Lv 5, R은 Lv 10에 자동 해금된다. 피해/체력은 `(기본+장비) * (1 + 세트% + 스킬%)`이고, 적용/초기화는 로비에서만 된다. 삭제된 노드 포인트는 로드 때 환불된다 | `SkillTreeRules.luau`, `HunterLevelRules.luau`, `EquipmentStatsRules.luau`, `EquipmentSessionDomain.luau`, `EquipmentRuntimeAdapter.luau`, `DataConfig.luau` | `PASS 641/641 (75 files)` | `uncommitted` | `PENDING` |
| `TASK-110` | `2026-12-17` | `Grok 4.7 High` | 스킬 탭 스크롤 목록을 5허브 13노드 고정 보드로 바꿨다. PC는 오른쪽 인스펙터, 모바일은 하단 탭 서랍이다. 임시 증감, 적용/전체 초기화 확인, 던전 읽기 전용, 남은 SP 빨간 점을 붙였다. 서버·시트·Gear/Craft 레이아웃은 그대로다 | `SkillTreeUiRules.luau`, `SkillTreeView.luau`, `EquipmentHudController.client.luau`, `SkillTreeUiRules.spec.luau` | `PASS 647/647 (76 files)` | `uncommitted` | `PENDING` |
| `TASK-111` | `2026-12-17` | `Claude Sonnet 5.5` | 스킬 보드 버그를 고쳤다. 핸들 메서드가 `self` 없이 선언돼 `tree:sync(...)`가 인자를 한 칸씩 밀어 SP가 0으로 보이고 PC가 모바일 레이아웃으로 열리던 것이 근본 원인이다. PC/모바일은 `canvas.getMetrics().isCompact`로 고른다. 모바일 빔은 Scale 좌표로 다시 계산한다. `draftRank`를 라벨에 보여주고 서랍은 `Active=true`다. 헤더에 `Lv. X`와 `SP: free / total` 필을 붙였다. 서버는 `RequestSync`에서도 SP를 맞춘다 | `SkillTreeView.luau`, `EquipmentHudController.client.luau`, `SkillTreeUiRules.luau`, `EquipmentSessionDomain.luau`, `EquipmentRuntimeAdapter.luau`, `SkillTreeUiRules.spec.luau`, `EquipmentSessionDomain.spec.luau` | `PASS 651/651 (76 files)` | `uncommitted` | `PENDING` |
| `TASK-112` | `2026-12-18` | `Grok 4.7 High` | F7 치트에 던전 층 번호로 그 층 보스 포획 케이지를 든 상태로 지급하는 `GrantBossCage`를 넣었다. 확률 굴림은 건너뛰고, 이미 들고 있으면 우리나 가방에 넣지 않는다 | `CheatRules.luau`, `CheatRuntimeAdapter.luau`, `CheatController.client.luau`, `WildHunter.csv`, `CheatRules.spec.luau` | `PASS 653/653 (76 files)` | `uncommitted` | `PENDING` |
| `TASK-113` | `2026-12-18` | `Grok 4.7 High` | 포획 케이지를 얻는 순간 `rolledGradeId`(1..5)를 굴려 DataStore v5 선택 필드로 남긴다. 들기·가방·우리·부화까지 그 등급을 쓰고, 3D 케이지 연기/오라/조명/이름판과 `HatchEgg`의 `hatchedResult`에 연결한다 | `CageCarryRules.luau`, `PenIdleRules.luau`, `DataConfig.luau`, `IdleSessionDomain.luau`, `IdleLoopAdapter.luau`, `PenWorldController.client.luau`, `VfxManager.luau`, `CarryCageFlow.spec.luau`, `IdleSessionDomain.spec.luau` | `PASS 657/657 (76 files)` | `uncommitted` | `PENDING` |
| `TASK-114` | `2026-12-18` | `Grok 4.7 High` | 우측 중앙 Beasts 버튼 하나로 풀세이프 Beasts/Cages 모달을 연다. 케이지 가방 버튼은 없애고, 들기 바는 등급 케이지 아이콘을 쓴다. 장비 창과 `FullSafeModalOwner`로 서로 닫힌다 | `PenUiRules.luau`, `PenModalView.luau`, `PenRosterController.client.luau`, `IdleHudController.client.luau`, `EquipmentHudController.client.luau`, `HudIconsPages.luau`, `MonsterIconsPages.luau`, `HudIconUtil.luau`, `ResponsiveUiRules.luau`, 관련 spec 2개 | `PASS 665/665 (77 files)` | `uncommitted` | `PENDING` |
| `TASK-115` | `2026-12-18` | `Grok 4.7 High` | 준비된 포획 케이지를 열면 2.25초 컷신이 돈다. HUD와 이동/전투 입력을 잠그고, 카메라를 들이민 뒤 3박 워블과 등급 포프로 야수를 공개하고 카메라를 되돌린다. 워치독, 던전 입장, 리스폰, 스크립트 제거 때 잠금을 푼다 | `CageHatchCutsceneRules.luau`, `CageHatchCutsceneDriver.luau`, `PenWorldController.client.luau`, `CombatController.client.luau`, `SettingsController.client.luau`, `CageHatchCutsceneRules.spec.luau` | `PASS 673/673 (78 files)` | `uncommitted` | `PENDING` |
| `TASK-116` | `2026-12-18` | `Grok 4.7 High` | 펜 모달 Beasts/Cages를 목업에 맞췄다. 타일 그리드가 한 칸 일찍 줄바꿈되지 않고, 탭·골드·수입 아이콘이 글자와 겹치지 않는다. 등급/상태 칩과 부화 `READY!` 알약이 모바일에서 잘리지 않는다 | `PenUiRules.luau`, `PenModalView.luau`, `PenRosterController.client.luau`, `PenUiRules.spec.luau` | `PASS 674/674 (78 files)` | `uncommitted` | `PENDING` |
| `TASK-117` | `2026-12-18` | `Grok 4.7 High` | 장비/풀세이프 창을 닫아도 좌하단 스탯이 다시 보인다. 잠긴 E/R은 어두운 오버레이와 `Lv.N`이고, 해금 순간 반짝임과 `SkillUnlock`이 난다. 자동 훈련 중 더미 아래에 Exit 빌보드가 있다 | `IdleHudController.client.luau`, `DiabloHudRules.luau`, `DiabloHudBar.luau`, `CombatController.client.luau`, `LobbySignboardController.client.luau`, `DiabloHudRules.spec.luau` | `PASS 675/675 (78 files)` | `uncommitted` | `PENDING` |
| `TASK-118` | `2026-12-18` | `Grok 4.7 High` | 첫 입장 로딩이 UI 스킨과 아이콘 아틀라스를 소리 다음, 애니메이션 전에 미리 읽는다. 스킬 탭은 패널 스킨이 준비된 뒤에 열리고, 닫기·다른 탭은 늦게 도착한 콜백이 창을 다시 열지 못하게 한다 | `PreloadRules.luau`, `PreloadRules.spec.luau`, `UiAssetPreloader.luau`, `LoadingScreen.client.luau`, `EquipmentHudController.client.luau` | `PASS 677/677 (78 files)` | `uncommitted` | `PENDING` |
| `TASK-119` | `2026-12-18` | `Grok 4.7 High` | 보스가 전투 전 홀/짝 층 헬스 Idle을 하고, 첫 입장 2.2초 동안 공격이 멈춘다. 2.0초 인트로와 2.2초 KO 넘어짐 컷신이 카메라·레터박스·뺑뺑이 별을 재생한 뒤 잠금을 되돌린다 | `BossCutsceneRules.luau`, `BossCutsceneDriver.luau`, `DungeonRuntimeDomain.luau`, `DungeonRuntimeAdapter.luau`, `DungeonHudController.client.luau` | `PASS 684/684 (79 files)` | `uncommitted` | `PENDING` |
| `TASK-120` | `2026-12-18` | `Grok 4.7 High` | 짐니멀 아령·벤치 프리팹과 공통 R15 헬스/컷신 클립 4종을 Studio에 만들고 `Boss.model.json`에 등록했다. 클립 목록은 83개다 | `Boss.model.json`, `AnimationContractRules.luau`, `AnimationContractRules.spec.luau` | `PASS 684/684 (79 files)` | `uncommitted` | `PENDING` |
| `TASK-121` | `2026-12-18` | `Grok 4.7 High` | 보스 인트로를 `3.20s` 얼굴 클로즈업(`FaceHold` 1.20s, 프리즈 3.4s)으로 늘리고, 스킨 본 양손에 아령을 `RigidConstraint`로 단다. 문턱 입장 3.5스터드 보정, 머리 위 뺑뺑이, 층 빌보드 숨김 | `BossCutsceneRules.luau`, `DungeonRuntimeAdapter.luau`, `BossCutsceneDriver.luau`, `BossCutsceneRules.spec.luau`, `DungeonRuntimeDomain.spec.luau` | `PASS 685/685 (79 files)` | `uncommitted` | `PENDING` |
| `TASK-122` | `2026-12-18` | `Grok 4.7 High` | 스킨 보스 아령을 키워 클라이언트 손목 본에 60fps로 붙인다. KO 넘어짐은 프레임 0에 바닥 밑으로 꺼지지 않고 등을 바닥에 붙인 채 멈춘다. 훈련 더미 나가기 버튼은 노란 링 아래, Diablo HUD 위의 화면 버튼이다 | `BossPoseRules.luau`, `ResponsiveUiRules.luau`, `DungeonRuntimeAdapter.luau`, `BossCutsceneDriver.luau`, `DungeonHudController.client.luau`, `LobbySignboardController.client.luau`, 관련 spec 2개 | `PASS 690/690 (80 files)` | `uncommitted` | `PENDING` |

### 6.3 SSOT / 스키마 / 아키텍처 변경 로그 (Drift & Review Queue)
*(Antigravity 복귀 시 `GDD.md`, `ARCHITECTURE.md`, `DATA_SCHEMA.md`, `ASSET_SPEC.md`, `PlayerStore` 등에 반영하거나 리뷰해야 할 사항을 기록합니다.)*

- **[CODED 2026-12-18 -> TASK-122]** 스킨 보스 `Dead`는 `resolveDeadFallBackGroundOffsetY`만 쓴다. 본 깊이가 없으면 0이라 프레임 0에 떨어지지 않는다. `Boss_Gym_Defeat_FallBack`은 1.0배속이고 끝 프레임에서 속도 0으로 눕는다. 아령은 보스 키에 비례해 커지고 `GymHandSide`로 고정·`Anchored`이며, 던전 층에 있는 동안 클라이언트가 `RightWrist`/`LeftWrist`에 `RenderStepped`로 맞춘다. KO 컷신은 이름에 Loot/Popup이 든 임시 `BillboardGui`도 숨긴다. 훈련 더미 Exit는 `DummyAutoExitHud`의 Danger `PopButton` (`236×68` PC / `216×64` Touch)이다. `BossCutsceneRules` 인트로 3.2초, Excel, `WildHunter.csv`는 바꾸지 않았다. Studio 실기 확인은 아직이다.
- **[CODED 2026-12-18 -> TASK-121]** 보스 인트로가 `3.20s`다 (`PushIn` 0.45, `HeroArc` 0.90, `FaceHold` 1.20, `Return` 0.65). `bossIntroFreezeUntil = now + 3.4`. `computeFaceCloseUpFraming`이 키에 맞춰 시선·거리를 잡는다. 아령은 `HumanoidRigDescription` / `*Hand*` 본 / R15 파트의 양손에 `RigidConstraint`(`GymPropGrip`)로 달리고, 인트로 처음 `0.30s`만 보인 뒤 숨는다. 문턱에서 들어온 헌터는 아레나 중심 쪽으로 `3.5` 스터드 들어간다. 컷신 카메라는 `HeadBase`를 보고, 층 폴더의 `BillboardGui`는 컷신 동안 꺼진다. `DungeonRuntimeDomain.luau`는 그대로다. Excel, `WildHunter.csv`, `LocalizationKeys.luau`는 바꾸지 않았다. Studio 실기 확인은 아직이다. `TASK-122`가 아령 장착을 앵커 고정 + 클라이언트 본 동기로 바꿨다.
- **[CODED 2026-12-18 -> TASK-120]** Studio Edit에서 `Prop_GymDumbbell` / `Prop_GymBenchPress`를 구웠고, 공통 R15 클립 4개의 `rbxassetid`를 `Boss.model.json`에 넣었다. `defaultZone1Clips`가 그 4개를 포함해 79에서 83이 되었다. 플레이 모드 확인은 하지 않았다. Excel, `WildHunter.csv`, `LocalizationKeys.luau`는 바꾸지 않았다.
- **[CODED 2026-12-18 -> TASK-119]** 보스 아레나에 헬스 Idle과 인트로/KO 컷신을 넣었다. `bossIntroFreezeUntil = now + 2.2`는 첫 유휴 입장에서만 서고, 그 동안 패턴 선택만 멈춘다. `DungeonStateSync.boss.resetSeq`를 추가했다. `CORPSE_TOTAL_SEC`는 3.6이다. 프리팹·클립이 없으면 화이트박스 아령/벤치와 프로시저럴 넘어짐으로 동작한다. Excel, `WildHunter.csv`, `LocalizationKeys.luau`는 바꾸지 않았다. Studio 실기 확인은 아직이다.
- **[CODED 2026-12-18 -> TASK-118]** 첫 입장 로딩에 UI 단계를 넣었다. `PreloadRules.computeProgress`는 `uiDone`/`uiTotal`을 생략하면 기존 0.70/0.30이고, 넘기면 0.45/0.30/0.25다. `UiAssetPreloader`가 `UiSkinAssets`와 Hud/Equip/Item/Monster 아틀라스를 읽고, `PanelModal`/`PanelCard`/`PanelInset`를 먼저 프리로드한다. 스킬 탭은 `ensurePanelSkinsLoaded(1.5)` 뒤에 연다. Excel, `WildHunter.csv`, `LocalizationKeys.luau`는 바꾸지 않았다. `Loading.Stage.Ui`는 이미 들어 있던 키를 쓴다. Studio 실기 확인은 아직이다.
- **[CODED 2026-12-18 -> TASK-117]** 클라이언트 전용. 서버, Excel, `WildHunter.csv`, `LocalizationKeys.luau`, 로딩/프리로드, 장비 HUD, 보스/던전 파일은 바꾸지 않았다. `FullSafeModalOpen`이 꺼지면 `statsRoot.Visible`을 다시 켠다. 스킬 언락 감지는 `DiabloHudRules.detectSkillUnlockTransitions` (`false -> true`만, 초기 `prev == nil`은 빈 목록). `CombatController`의 더미 자동 콤보 상태는 로컬 200 한도를 넘지 않도록 `autoCombo` 테이블 하나에 묶었다. Studio 실기 확인은 아직이다.
- **[CODED 2026-12-18 -> TASK-116]** 클라이언트 전용. 서버, Excel, `WildHunter.csv`, `LocalizationKeys.luau`, 컷신, 장비 HUD는 바꾸지 않았다. 케이지 정렬 Newest는 작업 전에 이미 들어 있던 `Pen.Sort.NewestDesc`를 쓴다. `TASK-114` 원장의 "그 키는 없다"는 그 한 줄로 대체된다. 타일 열은 좌측 인셋 40px를 빼고, 야수 칸은 모달 높이로, 부화 칸은 132px로 상한한다. Studio 실기 확인은 아직이다.
- **[CODED 2026-12-18 -> TASK-115]** 클라이언트 전용. 서버, Excel, `WildHunter.csv`, 펜 모달은 바꾸지 않았다. 로컬라이징 키는 `555` 그대로다. 컷신 동안 `FullSafeModalOwner = "Cutscene"`, `FullSafeModalOpen = true`, `InputLockedByCutscene = true`. 끝나면 소유자가 아직 `"Cutscene"`일 때만 모달 속성을 지운다. 순수 타임라인은 `CageHatchCutsceneRules` (`Approach -> Wobble -> PopReveal -> Settle -> Done`, 기본 2.25초, 워치독 `duration + 1.25`).
- **[CODED 2026-12-18 -> TASK-114]** 클라이언트 전용. 서버·Excel·`WildHunter.csv`·컷신(`TASK-115`)은 바꾸지 않았다. 로컬라이징 키는 `555` 그대로다. HudIcons 페이지 1 AssetId `115604129778515` (56스프라이트, `9001..9056`). MonsterIcons 페이지 1 AssetId `132524347497614` (초상 `1, 2, 3, 101`). `FullSafeModalOwner`는 `"Equipment"` | `"Pen"` | `"Cutscene"` | nil 이고, 닫을 때는 현재 소유자일 때만 `FullSafeModalOpen`을 끈다. 케이지 가방 정렬의 Newest 모드는 `Pen.Sort.GradeDesc` 문구를 그대로 쓰고 버튼을 시안으로 칠한다. `Pen.Sort.NewestDesc` 키는 없다.
- **[CODED 2026-12-18 -> TASK-113]** `schemaVersion`은 5다. `ProfileCarriedCage`, `ProfileStoredCage`, `ProfileEgg`에 선택 필드 `rolledGradeId`(`1..5` 또는 nil)를 넣었다. `0` / `6` / `NaN` / 소수는 `DataConfig.check`가 거절한다. 획득 시 `rollCageGrade`로 굴리고, `rolledGradeId == nil`인 레거시 알만 부화 때 `gradeWeights`를 다시 굴린다. `HatchEgg` 성공 시 `IdleStateSync.hatchedResult`에 `{ uid, monsterId, gradeId, eggId, slotIndex, destination }`를 붙인다. `DATA_SCHEMA.md`에는 아직 반영하지 않았다.
- **[CODED 2026-12-18 -> TASK-112]** 스튜디오 치트 `GrantBossCage`가 던전 층(`1`–`15`)의 보스 `eggDropId`를 `carryingCage`로 넣는다. 드랍 굴림은 하지 않고, `eggDropChance <= 0`이거나 알이 없으면 지급하지 않는다. 이미 들고 있으면 `AlreadyCarrying`이며 우리·가방으로 넘기지 않는다. DataStore 스키마는 바꾸지 않았다. 로컬라이징 키 8개(`Cheat.GrantBossCage.*`, `Cheat.Result.CageGranted` / `UnknownDungeon` / `NoCageDrop` / `AlreadyCarrying`)를 추가했다. 동기화 결과는 `555 keys`다.
- **[CODED 2026-12-17 -> TASK-111]** 스키마·시트·로컬라이징 키는 바꾸지 않았다. `SkillTreeViewHandle` 메서드는 `self`를 받는다(`:` 호출 규약). `SkillTreeUiRules`에 `getLayoutPos`, `resolveTotalEarnedPoints`, `buildConstellation(..., isMobile)`이 생겼다. `EquipmentSessionDomain`은 레벨 표가 비면 `max(1, hunterLevel)`로 총 SP를 잡고, `RequestSync`는 응답 전에 `reconcileSkillState`를 커밋한다. 모바일 서랍 Y 밴드는 `0.18 / 0.43 / 0.66`이다.
- **[CODED 2026-12-17 -> TASK-110]** 스킬 트리는 클라이언트 고정 보드로 그린다. 스키마·서버 `ApplySkillTree`/`ResetSkillTree`·로컬라이징 키는 바꾸지 않았다. 저장 랭크는 문자열 키 맵(`{ ["13"] = 5 }`)으로 적용하고, 던전(`ActiveFloor > 0`)에서는 초안을 버리고 읽기 전용이다.
- **[CODED 2026-12-17 -> TASK-109]** 신규 프로필 `skillPoints` 기본값은 `1`이다 (`schemaVersion` 5 유지, 필드 삭제 없음). 남은 SP는 `sum(SkillPointsReward for 1..hunterLevel) - spent`로 맞추고, 삭제된 `Skill1Unlock`/`Skill2Unlock`/`MagicFindPct` 랭크는 세션 준비 때 버린 뒤 환불한다. `MagicFindPct`는 스킬 트리에서 빠졌고 `magicFindBonus`는 `0`이다. `ApplySkillTree`/`ResetSkillTree`는 던전 안이면 `InDungeon`이다. 고정 보드 GUI는 `TASK-110`. `DATA_SCHEMA.md` §5/§15 초안은 이 티켓 시작 전부터 워킹트리에 있었고 여기서 다시 고치지 않았다.
- **[CODED 2026-12-17 -> TASK-106]** 풀세이프 장비 모달은 `modalTop`(기본 84 디자인 px, 호출자가 넘긴 TopBar inset이 더 크면 `ceil(inset)+12`) 아래에서 시작한다. 방어구 2셋/4셋 보너스는 `EquipmentStatsRules.TotalStatsInput.enableSetBonuses == true`일 때만 적용되고, 도메인은 `StatOptions.enableSetBonuses`로 그대로 넘긴다. 기본값은 꺼져 `activeSets`가 빈다. `EquipmentAction` `"AutoEquipBest"`는 RequestGate 한 번으로 현재 무기 타입을 유지한 채 최적 무기와 방어구 8칸, 악세서리 5칸을 저장하고 `EquipmentStateSync`를 한 번 보낸다. 클라이언트 Auto Best 다중 발사와 모달 좌표 배선은 `TASK-107`. `GDD.md`의 세트 보너스 상시 활성 서술은 아직 코드와 다르다.
- **[CODED 2026-12-17 -> TASK-105]** 장비 카탈로그는 `WeaponItemDataSheet` 9종(`1000`, `1001..1004`, `1101..1104`)이다. `WeaponDataSheet`는 4클래스 전투 원형으로 그대로 두고 `CombatTableLoader`는 수정하지 않았다. 방어구 고정 스탯은 `BaseMaxHP`→`MaxHP`만, 드랍 악세서리 고정 스탯은 `BaseAttackPower`→`AttackPower`다. 신규·빈 프로필은 스타터 대검 `1000`(`starter_weapon_1000`, 공격 18)을 장착한 채 시작한다. `schemaVersion`은 5를 유지한다. EquipIcons 페이지 1 AssetId는 `135519797364552`. `DATA_SCHEMA.md`는 이 티켓에서 고치지 않았다(작업 시작 전부터 워킹트리에 스키마 초안이 있음).
- **[REVIEW NEEDED 2026-12-17 -> TASK-102]** 필드/보스 장비 드랍의 `mythicDoubleActive`는 `EquipmentRuntimeAdapter.rollGear`가 아직 넘기지 않는다. `CombatSessionDomain`에는 드랍 호출이 없고, 제작과 `grantBossAccessoryDrop`만 플래그를 전달한다. Charm은 슬롯/`dropWeight <= 0`으로 드랍 풀에서 빠진다. 라이브 필드 드랍에 Mythic x2를 켜려면 어댑터 한 곳을 이어서 연결해야 한다.
- **[SYNCED 2026-12-15]** `TASK-051`~`TASK-065`의 모든 SSOT 변경분을 `docs/GDD.md`, `docs/DATA_SCHEMA.md`, `docs/ARCHITECTURE.md`, `docs/ASSET_SPEC.md`, `docs/UI_GUIDELINES.md`에 반영 완료:
  - Smooth Terrain 단일 점유율 평면(`0.5/1/0.5`), `Terrain.Decoration = false`, 로비 `LeafyGrass`/`Pavement`/`Ground`, B1F–B3F 보스 원 `Limestone`, 보스 장판 높이(`+0.65/+0.95`), 4-Part 높이 30 테두리 (`ARCHITECTURE.md` §6).
  - `DungeonDataSheet.xlsx` (`OriginY` 제거, `EntryMode`/`BossArenaDiameter`/`PortalToBossDist` 추가) 및 슬롯 인스턴스(`world.floors[ownerUserId]`, `-500 * slotIndex`, Create/Join UI) (`DATA_SCHEMA.md` §12, `GDD.md` §6.2, `ARCHITECTURE.md` §4).
  - Combat Gauge 서버 권위(`SpecialStart`, `CombatGauge` 속성, `specialPaidSerial`), Overdrive 버프 속성/브로드캐스트, `applyPlayerMobCleave -> (killedCount, totalHpLost)` / `applyPlayerBossHit -> (accepted, hpLost)` (`ARCHITECTURE.md` §4).
  - 대검 Tackle(`10110`, `C`, 모바일 버튼) 제거 및 Special `LifestealPct` 실제 HP 손실 합산 기준 + `LifestealMaxHealPctOfMaxHp=0.3` (`GDD.md` §4/§7, `DATA_SCHEMA.md` §1/§4, `ASSET_SPEC.md` §2/§6.2, `UI_GUIDELINES.md` §2/§5).
- **[RESOLVED 2026-12-15 -> TASK-066]** `TASK-057` 슬롯 던전 런타임 버그 3건을 어댑터/클라이언트에서 수정:
  1. `readFloor()`가 `entryMode`, `canJoin`, `joinOwnerUserId`(음수 정수 포함)를 보존하고, `0`/소수/`NaN`/`Inf`면 `canJoin = false`.
  2. `applyPlayerBossHit`가 `pushFloor(ownerId)`를 호출해 같은 인스턴스의 헌터 HUD를 즉시 갱신. Heartbeat 루프는 원래 `occupiedFloors()`의 owner id를 넘기고 있음.
  3. `JoinFloor`는 `readUserId`로 `ownerUserId`를 읽어 Studio Local Server 음수 `UserId`를 허용.
- **[REVIEWED 2026-12-15 -> TASK-069]** Schema v5 / 14슬롯 정렬 리뷰 승인 (`IdleSessionDomain.cloneProfile` 깊은 복사 보강 및 `EquipmentTableLoader` Tier-1 정규화 모두 타당; `EquipInventoryMaxTotal=200` 상한 강제는 드랍 루프가 연결되는 `TASK-071`에서 처리):
  1. `DATA_SCHEMA.md` §17 계약대로 `schemaVersion = 5`, `ProfileAffix`(최대 8줄, 단계 스탯은 정수 ≥ 1, `CritRate` ≤ 1), 마이그레이션 `#4`(`backwardsCompatible = false`)를 구현. 기존 v4 서버 데이터는 `migrateV4ToV5`가 `migrateV3ToV4`를 먼저 다시 실행(멱등).
  2. 티켓 범위 밖 변경: `IdleSessionDomain.cloneProfile`이 `affixes`를 깊은 복사(없으면 틱/훈련 후 어픽스가 사라짐). `PlayerCombatContext`에 `defense`, `defenseDmgMult`, `stages` 추가(런타임 효과 연결은 `TASK-072`).
  3. 시트의 `Bonus*`는 티어 반영 최종값. 로더가 `/1.5^(tier-1)`로 Tier-1 기준으로 정규화해 `fixedBaseOverrides`로 전달(이중 티어 스케일 방지). 어픽스가 없는 레거시 장비는 템플릿 × `Grade.EquipStatMult`로 계산.
  4. `AccessoryDataSheet`에 Charm 3007/3008(드롭 가중치 18/6, 보스 101) 추가, 구 `Slot.*`/`Armor.*` 로컬라이징 키 일부 삭제, 신규 `Stat.*` 키 추가 (`299 → 312 keys`).
  5. `ConstDataSheet`: `BaseCritRate=0.05`, `CritRateCap=0.80`, `DefenseConstantK=250`, `EquipInventoryMaxTotal=200`. `EquipInventoryMaxTotal`은 저장만 하고 강제하지 않음(소비처 없음).
  6. 스킬 트리 키 리셋/환급은 하지 않음(`TASK-070`). 기본 치명타가 0 → 5%가 되어 기존 테스트 기대값을 갱신.
- **[REVIEWED 2026-12-15 -> TASK-070]** 비중복 스킬 트리 개편 리뷰 승인 (`SkillTreeRules`, `CombatTableLoader`, `CombatActionFSM`, `CombatSessionDomain`, `EquipmentRuntimeAdapter`, `CombatRuntimeAdapter`, `CombatController` 순수 로직/어댑터 분리 및 `SkillLocked`·범위·돌진·쿨·피해·부위파괴·스턴 배율 연결 모두 정상):
  1. `DATA_SCHEMA.md` §17의 구 `skillRanks` 환급은 `DataConfig.luau` 범위 외로 미적용(기존 세이브 `skillRanks["1"]`~`["12"]`가 새 노드에 매핑됨). 프리런치 개발 단계이므로 즉시 `schemaVersion=6`으로 올리지 않고 출시 전 프로필 정리/QA 시점에 일괄 처리 여부 결정.
  2. `MagicFindPct`는 수정자로만 계산됨 — 드랍 루프 연결은 `TASK-071`에서 완료.
  3. 로컬라이징 `312 → 320 keys`. 구 `SkillTree.*` / `SkillStat.*` 미사용 키 제거, `SkillTree.NimbleRoll.Name` / `SkillStat.DodgeCooldownReducePct` 유지.
- **[REVIEWED 2026-12-15 -> TASK-071]** 디아블로 필드/보스 장비 드랍 리뷰 승인 (`EquipmentDropRules` 순수성·이중 티어 스케일 방지·`grantDroppedEquipment` 200칸 가방 상한·`LobbyBroadcastRules` 무기/방어구 방송·`DungeonRuntimeAdapter` 필드/보스 연동 모두 계약 일치):
  1. `TASK-069`가 저장만 하던 가방 상한을 `grantDroppedEquipment`가 강제함. 합계가 200이면 `"EquipmentInventoryFull"`이고 프로필은 그대로다. 포획 케이지·재료·골드·헌터 경험치는 가방이 가득 차도 지급된다.
  2. 새 자동 분해는 없다. 기존 `DismantleGear` / `DismantleGearByGrade`가 그대로다. 가득 찬 가방은 `EquipmentStateSync`에 `lastAction = "DiabloDrop"`, `inventoryFull = true`를 보낸다.
  3. `LobbyBroadcastRules.DropKind`에 `"Weapon"` / `"Armor"`가 추가됨. 등급이 `LobbyDropBroadcastMinGrade` 이상인 무기·방어구·악세서리가 1층 로비에 방송된다.
  4. 로더가 이미 `/1.5^(tier-1)`로 정규화한 `fixedBaseOverrides`는 그대로 어픽스 굴림에 넘긴다. 오버라이드가 없는 티어 2+ 시트 베이스만 같은 식으로 나눈다.
- **[HOUSEKEEPING]** `TASK-066`에서 `ServerStorage.Prefabs` / `ReplicatedStorage.Animations`의 `"$ignoreUnknownInstances": true`를 복구했고 `Combat.Tackle.Btn` 키를 삭제함 (`299 keys`). `AnimationContractRules`의 `Player_Greatsword_Tackle_01`은 이번 범위 밖이며 레거시 클립 카탈로그에 남아 있음.
- **[REVIEWED 2026-12-15 -> TASK-072]** 장비 11스탯 런타임 연결 리뷰 승인 (`DamageRules`/`PenIdleRules`/`MasteryRules`/`CombatActionFSM`/`IdleSessionDomain`/`CombatSessionDomain` 순수 코어 분리, `IdleLoopAdapter` 지연 `require` 순환 참조 방지, `applyIncomingDamageToPlayer` 치트 경감 단일 적용, 10종 플레이어 속성 복제 모두 계약 일치; `TASK-073` 완료 후 `docs/ARCHITECTURE.md`에 신규 속성 일괄 반영 예정):
  1. 방어 경감은 `EquipmentAffixRules.computeDefenseMultiplier(defense, 250)`. 보스가 `applyBossImpactToPlayer`로 슈퍼아머/회피 피해를 정한 뒤, 그 결과와 필드 몹·로비 PVP 피해가 `applyIncomingDamageToPlayer(..., { alreadyCheatResolved = true })`로 방어와 8초 보호막을 적용한다. 치트 경감은 한 번만 적용한다.
  2. 새 속성: `EquipDefense`, `MoveSpeedMult`, `MoveSpeedNonCombatBonus`, `EvadeDistMult`, `EvadePostHasteActive`, `FocusChargeReduce`, `DummyFreeSpecialActive`, `InCombat`(5초), `TempShield`, `ActiveDungeonFloor`(`0` = 1층 로비). `TempShield` HUD는 `TASK-073`.
  3. `IdleLoopAdapter`는 `EquipmentRuntimeAdapter`를 함수 안에서만 require 한다. 접속 시 세션을 먼저 넣은 뒤 `resolveIdleBonuses`로 오프라인 골드 배율을 읽는다.
  4. 로컬라이징 키 수는 `320` 그대로다. 저장 스키마는 바꾸지 않았다.
- **[REVIEWED & SYNCED 2026-12-15 -> TASK-068..073]** 14슬롯 하이브리드 장비 마일스톤(`TASK-068`~`TASK-073`) 전체 리뷰 승인 및 `docs/ARCHITECTURE.md` §4 SSOT 반영 완료 (Schema v5, `EquipmentAffixRules`/`EquipmentDropRules`/`EquipmentUiRules`, `applyIncomingDamageToPlayer`, 신규 16종 플레이어 속성 복제, `IdleLoopAdapter` 지연 `require`):
  1. `TASK-073`에서 `buildStageRows`는 없는 단계 행의 `maxLevel`을 `resolveStageSummary(statKey, 0)`에서 읽도록 처리해 `EquipmentAffixRules` 범위 외 수정 없이 깔끔하게 해결됨.
  2. 로컬라이징 `320 -> 357 keys` (`Equip.*` EN+KO 37키 추가, 누락/하드코딩 없음).
  3. `TempShield` 전투 HUD 표시는 `TASK-074`에서 `CombatController`에 연결함 (아래 로그).
- **[REVIEWED & SYNCED 2026-12-15 -> TASK-074]** 보호막 바와 `droppedGear` 콜아웃/토스트 리뷰 승인 (`EquipmentUiRules` 순수성·클램프·중복 방지 모두 계약 일치) 및 `docs/ARCHITECTURE.md` 반영 완료. 동시에 3갈래 던전 & 6대 스펙 변경(`TASK-075`~`TASK-079`) 스키마/아키텍처 계약을 `docs/DATA_SCHEMA.md` 및 `docs/ARCHITECTURE.md`에 선행 반영함.
- **[REVIEWED 2026-12-15 -> TASK-075]** 3갈래 경로·원형 고체 벽·3문 봉인 리뷰 승인 (`DungeonLayoutRules.luau` 순수성·720샘플 360° 무틈새/무침범 검증·`arenaWallParts`/`barrierParts` 분리·`nearestDoorOutsidePos` 스냅·메인 청크 181 로컬 유지 모두 계약 일치). `TASK-076` 착수 전 `EquipmentDropRules.DropRollInput.guaranteed` / `EquipmentRuntimeAdapter.grantEliteDrops` 및 `FieldMobController` 엘리트 `footOffset *= 1.35` 보강 계약 반영 완료.
- **[SYNCED 2026-12-15]** 사용자 확인에 따라 로비 상수 4종(`LobbyPlotSideLength` 44→50, `LobbyPlotDummyOffset` 28→34, `DummyAutoRadiusStuds` 5→6, `DummyExitOffsetRightStuds` 5→8)을 의도된 튜닝으로 확정하고 `docs/GDD.md`, `docs/DATA_SCHEMA.md`, `docs/ASSET_SPEC.md`에 동기화 완료.
- **[REVIEWED 2026-12-15 -> TASK-076]** 3갈래 팩·엘리트·온디맨드 레이지 스폰·필드 무리스폰 리뷰 승인 (`DungeonTableLoader` 파서·`FieldMobDomain` `Pending→Active→Sleeping→Cleared` 수명주기/HP 배율 상속/사망 프루닝·`EquipmentDropRules.DropRollInput.guaranteed` 75% 캡 우회·`EquipmentRuntimeAdapter.grantEliteDrops`·`FieldMobController` 1.35× 스케일/발바닥 접지/`★ ` 골드 네임플레이트 및 로케일 갱신 모두 계약 일치; `4f2ec6a` 커밋 완료). `TASK-077` 착수 전 어그로 `bossZonePlayers` 필터, `"ClearReturnExpired"` 즉시 반환 가드, `Present.resetBossVisual` 0-로컬 제약 보강 완료.
  1. `MobRespawnSec = 0`은 필드 몹을 영구 사망으로 만들고 `0.65s` 뒤 제거한다. `BossRespawnSec = 0`의 즉시 재소환은 `TASK-077`에서 제거됐다. 처치 시 `bossCleared`가 켜지고 `bossRespawnAt`은 `nil`이다.
  2. 기존 필드 시뮬은 B1을 `lanePacks = {}`, `mobRespawnSec = 5`로 복제해 즉시 스폰과 5초 리스폰을 유지한다. 실제 시트 층은 레이지 팩이다.
  3. Ash Wyvern `AggroRadius`는 `0 → 48`. 무기 없는 실제 보스의 전투 사거리는 48이고, 사거리 0인 복제 몬스터는 여전히 55로 폴백한다.
  4. `BuffShrineMoveSpeedBonus`는 시트에서 `0.2`로 직렬화된다. 로컬라이징 `361 → 365 keys` (`Monster.EliteMossSlime.Name`, `Monster.EliteFangBoar.Name`, `Monster.EliteCaveStalker.Name`, `Monster.ElitePrefix`).
- **[REVIEWED 2026-12-15 -> TASK-077]** 보스 2단계 어그로 봉인, `bossResetSeq` 풀 리셋, 10초 클리어 귀환 리뷰 승인 (`DungeonSessionRules` 1인 리셋, `DungeonRuntimeDomain` 2단계 어그로/선타 봉인·`BossAlreadyCleared`·미파괴 파츠 비례 스케일링·`"ClearReturnExpired"`, `DungeonRuntimeAdapter` `Present.resetBossVisual` 0-로컬 스냅 및 해산 즉시 반환 모두 계약 일치; `TASK-078` 착수 전 `requestGate.Actions.OpenToParty = 0.5`, `host.LayoutOrder = floor.floor * 100`, `CarryingCage` 배너 Y 오프셋 가드 보강 완료). `ARCHITECTURE.md` / `DATA_SCHEMA.md`의 TASK-077 계약은 구현 전에 이미 적혀 있어 추가 수정 불필요.
  1. 투기장 입장만으로는 문이 닫히지 않는다. 살아 있는 `bossZonePlayers`가 `AggroRadius`(Ash Wyvern `48`) 안에 있거나, 투기장 안에서 첫 타격을 넣으면 그 틱에 봉인된다. 바깥 타격은 `"NotBossParticipant"`.
  2. 전투 중 투기장이 비면 `bossResetSeq`가 오르고 보스는 1인 `baseMaxHp`, 파츠·위협·쿨다운이 초기화된 채 스폰으로 돌아간다. 어댑터는 메인 청크 로컬을 추가하지 않고 `Present.resetBossVisual`에서 `updateBossTargets` + `renderBossTransform`으로 즉시 스냅한다.
  3. 처치 후 새 참가는 `"BossAlreadyCleared"`. `enterFloor`는 클리어된 파티를 건너뛴다. `clearReturnAt`(시트 `BossClearReturnDelaySec`, 없으면 `10`)에 `"ClearReturnExpired"`가 나고, 어댑터는 인스턴스를 해산한 뒤 케이지 운반자를 포함해 전원 로비로 보내고 `stepFloor`에서 바로 반환한다. 보스 처치 케이지의 별도 자동 귀환은 없다.
  4. 깨지지 않은 파츠 임계값은 `maxHp * breakThresholdRatio`로 다시 잡고, `accumulated / oldThreshold` 비율은 유지한다. 깨진 파츠는 그대로다. 로컬라이징 키는 `365` 그대로다.
- **[REVIEWED 2026-12-15 -> TASK-078]** 솔로/파티 이중 생성, 봉인 중 `Solo -> Party` 전환, 방장 닉네임 하위 행, 10초 귀환 배너 리뷰 승인 (`DungeonRuntimeDomain` 순수성, `openInstanceToParty` 보스 장벽 허용/`BossAlreadyCleared`·`PartyNotSupported`·`NotInstanceOwner` 차단, `requestGate.Actions.OpenToParty = 0.5`, 어댑터 메인 청크 로컬 177 유지, `LayoutOrder = floor * 100` / `+ index`, `CarryingCage` 배너 오프셋, 로컬라이징 `365 -> 372 keys` 모두 계약 일치; `TASK-079` 착수 전 `CombatRuntimeAdapter`의 실제 `onHitBoss`/`onHitFieldMobs` 배율 적용 경로 및 `Present`/`Hud` 로컬 예산 가드 보강 완료). `ARCHITECTURE.md`의 TASK-078 계약은 구현 전에 이미 적혀 있어 추가 SSOT 수정은 없다. DataStore 스키마는 바꾸지 않았다.
  1. 파티 가능 층(`B2F`–`B15F`)은 `requestedMode = "Solo"`면 `entryMode = "Solo"`, `maxPlayers = 1`이고 다른 헌터 참가는 `"SoloInstance"`. `nil`/`"Party"`는 시트 `maxPlayers`(4). 솔로 전용 층(`B1F`)은 `"Party"` 요청을 무시한다.
  2. 소유자의 `openInstanceToParty`는 봉인 중에도 `entryMode = "Party"`, `maxPlayers = 4`로 바꾸고 참가를 허용한다. B1F는 `"PartyNotSupported"`, 비소유자는 `"NotInstanceOwner"`, 처치 후는 `"BossAlreadyCleared"`.
  3. 동기화 페이로드에 층별 `openParties`(`ownerName`은 `DisplayName` → `Name` → `"Hunter"`)와 `isInstanceOwner`, `instanceEntryMode`, `canOpenToParty`, `clearReturnRemainingSec`를 넣었다. 레거시 `canJoin` / `joinOwnerUserId`는 `openParties[1]`이다.
  4. 선택 행 `LayoutOrder = floor * 100`, 파티 하위 행은 `+ index`. 귀환 배너는 `ResponsiveCanvas` 안이고, `CarryingCage`일 때 `bossHudOffsetY + 140`, 그 외 `+ 12`이며 배너가 보이는 동안 `bossPanel`은 숨긴다. 로컬라이징 `365 -> 372 keys` (`Dungeon.StartSolo.Btn`, `Dungeon.StartParty.Btn`, `Dungeon.HostMaster.Label`, `Dungeon.PartyInBattle.Tag`, `Dungeon.OpenParty.Btn`, `Dungeon.PartyOpen.Badge`, `Dungeon.ClearReturn.Banner`).
- **[REVIEWED 2026-12-15 -> TASK-079]** 우측 길 1회 버프 제단 리뷰 승인 (`DungeonShrineRules` 순수성·클램프·NaN/Inf 방어, `Present.buildBuffShrine`/`clearShrineBuff`/`expireShrineBuff` 전 경로 해제 및 어댑터 메인 청크 로컬 178 유지, `CombatRuntimeAdapter` `onHitBoss`/`onHitMobs` 배율 적용 및 로비 더미/PVP 비간섭, `CombatController` WalkSpeed 합산·`ShieldPanel` 상단 골드 배지·로컬라이징 `372 -> 376 keys` 모두 계약 일치). 이로써 **3갈래 던전 & 6대 스펙 마일스톤(`TASK-075`~`TASK-079`) 전체 구현·리뷰 완료**. `docs/ARCHITECTURE.md`에 같은 계약이 이미 있어 추가 SSOT 수정은 없으며 Excel·DataStore 스키마도 변경 없음.
  1. `activate`는 입력을 바꾸지 않는다. 성공 시 `atkMult = 1 + clamp(atkBonus, 0, 1)`, `moveSpeedBonus = clamp(move, 0, 0.5)`, `expiresAt = now + durationSec`. 이미 켜진 제단은 `"AlreadyActivated"`. 유한하지 않은 `now` 또는 `durationSec <= 0`은 `"InvalidInput"`.
  2. `Present.buildBuffShrine`은 `sideFeatures`의 `BuffShrine` 또는 `layout.rightShrinePos`에 `Prop_DungeonBuffShrine`을 두고, 프리팹이 없으면 돌 좌대와 금색 크리스탈로 대체한다. 프롬프트 거리는 14. 한 번 켜면 그 시점의 인스턴스 멤버에게만 `ShrineAtkMult` / `ShrineMoveSpeedBonus` / `ShrineBuffUntilServer`(`GetServerTimeNow() + 60`)를 준다. 늦게 들어온 헌터는 받지 않는다.
  3. 속성은 `tryLeave`, `onDied`, `forgetPlayer`, `ClearReturnExpired` 해산, `tryEnter`의 해산·층 전환·참가, `PlayerAdded`(`watchPlayer`), 그리고 `stepFloor` 만료에서 `1 / 0 / 0`으로 지운다. 어댑터 메인 청크 로컬은 178이다.
  4. 피해 배율은 `onHitBoss`와 필드 경로 `onHitMobs`(티켓의 `onHitFieldMobs`)에서 `resolveDealtDamage` 앞에만 곱한다. 로비 더미와 PVP는 그대로다. 이동속도는 자유 이동 합에 `ShrineMoveSpeedBonus`를 더하고, 배지는 `ShieldPanel`보다 8px 위(`hotbarHeight + 46`, 360×30)에 둔다. 우측 하단 터치 영역에는 넣지 않았다.
- **[REVIEW NEEDED 2026-12-16 -> TASK-080]** 1F 로비 플롯이 정사각형 50에서 방사형 `50×100`으로 바뀌었다. `docs/GDD.md` / `docs/DATA_SCHEMA.md` / `docs/ASSET_SPEC.md`는 아직 이전 튜닝(`LobbyPlotCenterDist=130` 또는 동기화 후 거리, `LobbyPlotDummyOffset=34`, `DummyExitOffsetRightStuds=8`, 정사각 우리)을 가리킨다. 코드·시트 기준값은 아래와 같다. DataStore 스키마는 바꾸지 않았고 `PenEggMaxQueue`는 4다.
  1. `LobbyPlotCenterDist=155`, `LobbyPlotSideLength=50`, `LobbyPlotDepth=100`, `LobbyPlotDummyOffset=59`, `LobbyPlotDummyLateralOffset=12`, `LobbyOwnerAvatarHeightY=24.75`. `TASK-080`의 출구는 `-8`이었고, 사용자가 `DummyExitOffsetRightStuds=-10`(로컬 x = +2)으로 확정했다. 앞문은 원점으로부터 105스터드, 뒷벽은 205스터드.
  2. 케이지 패드 8개는 순수 레이아웃의 벽 정렬 오프셋이다. 저장 큐 상한·`slotIndex` 잠금·타이머·동료 로밍 diff는 `TASK-082`. R15 더미·피격 스핀·시계 방향 궤도 공격·`DummyName` 제거는 `TASK-081`.
  3. `IdleSnapshot`에 `offlineElapsedSec`가 추가됐다. 골드는 기존처럼 접속 즉시 `profile.gold`에 반영되고, 모달은 그 스냅샷을 확인용으로만 연다. 로컬라이징 `376 -> 382 keys`.
- **[REVIEW NEEDED 2026-12-16 -> TASK-081]** 훈련 더미 자동 훈련이 무기 타격 속도와 분리됐다. `docs/GDD.md` / `docs/DATA_SCHEMA.md` / `docs/ASSET_SPEC.md`에는 아직 `DummyAutoAttackIntervalSec=0.85` 타격당 숙련과 `'Training Dummy'` 빌보드, 박스 더미가 남아 있다. DataStore 스키마는 바꾸지 않았다. 로컬라이징 키 수는 `382` 그대로다 (`Lobby.TrainingDummy.Name`은 더 이상 머리 위에 쓰지 않는다).
  1. 새 상수: `DummyAutoOrbitSpeedDegPerSec=45`, `DummyAutoOrbitRadiusStuds=4.5`, `DummyAutoMasteryTickSec=1`. `dummyMasteryPerSec`는 `masteryPerHit / masteryTickSec`이다. `DummyAutoAttackIntervalSec`는 `masteryTickSec`가 없을 때만 폴백이다.
  2. 화이트박스 더미는 Humanoid 없이 `AnimationController` + R15 `Motor6D`다. 피격 연출은 `DummyHitReactSerial`로 `Dummy_HitSpin_01..03`을 먼저 찾고, 클립이 없으면 `DummyReactionRules`가 `Motor6D.Transform`을 돌린다.
  3. 자동 훈련 중 WASD는 잠기고 Space/점프로만 나간다. 무기 LMB 콤보는 시각·효과음만 재생하고 `AttackMoveDist` 전진은 억제한다. 숙련 `HitDummy`는 1초에 한 번, 효과음 없이 뜬다. 링은 대기 시 시안, 훈련 중 `RGB(251, 191, 36)` / 투명도 `0.55`.
- **[REVIEW NEEDED 2026-12-16 -> TASK-082]** `PenEggMaxQueue`가 4에서 8로 올랐다. `docs/GDD.md` / `docs/DATA_SCHEMA.md` / `docs/ASSET_SPEC.md`는 아직 큐 4와 `EggSlot_1..4`를 가리킨다. DataStore `schemaVersion`은 5 그대로다. 로컬라이징 키 수는 `382` 그대로다.
  1. `ProfileEgg.slotIndex`는 선택 필드다. `1..8`과 `nil`(레거시)은 `DataConfig.check`를 통과하고, `0` / `9` / `1.5` / `NaN`은 거절된다. 배치 시 가장 낮은 빈 슬롯을 한 번만 넣고, 다른 케이지가 부화해도 남은 `slotIndex`는 바뀌지 않는다. 접속 시 `slotIndex == nil`인 저장분은 배열 순서로 빈 슬롯에 고정된다.
  2. 케이지 코어에 `CageUid`, `EggId`, `CageSlotIndex`, `EggNameKey`, `HatchReadyAt`, `IsCageReady`를 둔다. 남은 시간 문구는 클라이언트가 `Workspace:GetServerTimeNow()`로 0.5초마다 갱신한다. 서버는 초마다 텍스트를 복제하지 않는다.
  3. `IdleDynamic`은 더 이상 `ClearAllChildren`으로 비우지 않는다. 케이지는 `egg.uid`, 동료는 `monster.uid`로 맞춘다. 기존 동료의 `CFrame`은 유지하고, 우리 레벨이 바뀔 때만 `GoldPerSec`를 고친다. 방금 부화한 동료만 `EggSlot_<slotIndex>`에서 시작한다. 플롯 기하와 R15 더미 궤도는 건드리지 않았다.
- **[REVIEW NEEDED 2026-12-16 -> TASK-083]** 훈련장 바닥·퇴장·카메라·머리 위 간판. DataStore 스키마는 바꾸지 않았다. 로컬라이징 키 수는 `382` 그대로다. 플롯 크기 `50×100`과 R15 스핀 곡선은 그대로다.
  1. `PlotGround.PivotOffset = (0, 0.5, 0)`이라 `PivotTo(Y=0)`이 바닥 윗면을 `Y=0`에 둔다. `DummyAutoRing`은 두께 `0.06`, 로컬 `Y=0.04`. 터레인이 있으면 링 중심을 `surfaceY+0.04`로 내리고, `HumanoidRootPart`·`Post`·`PlotGround.DummyAnchor`를 `deltaY`만큼 내린다.
  2. `WildHunterDummyAutoMoveLock`을 제거했다. 재입장 기본 쿨다운은 `0.60`에서 `1.0`이다. 시트 키는 없다. Space와 터치 Jump는 이동 벡터를 지우고 울타리 문을 보게 한 뒤 `ExitDummyTrain`을 보낸다.
  3. 훈련 중 `CameraType`은 `Custom`이고 `CameraSubject`만 더미 `HumanoidRootPart`로 바뀐다. 퇴장·사망 후 리스폰·케이지 들기·정리 때 살아있는 플레이어 `Humanoid`로 되돌린다.
  4. 땅의 `DummyUpgradePost` / `DummyUpgradeSign`은 새 화이트박스에 없다. 주인 빌보드는 `UDim2.fromScale(6.6, 3.8)`, 방문자는 `fromScale(5.6, 2.4)`이고 `HumanoidRootPart.DummyUpgradeAnchor` `(0, 5.4, 0)`에 붙는다. 우리 업그레이드 간판은 `SurfaceGui` 그대로다. 숙련 팝업은 `+1.8`에서 시작해 `1.6`만 오른다.
  5. HUD `HatchEgg`도 `pendingSpawnUid` / `pendingSpawnSlot`을 `commitProfile` 전에 넣는다.
  6. 사용자가 `DummyExitOffsetRightStuds=-10`을 확정했다. 더미 횡오프셋 12에서 로컬 x는 `+2`다. 시트 설명, 키가 없을 때의 폴백, `Zone1EconomyBalance` 기대값이 모두 `-10`이다. `docs/GDD.md`와 `docs/DATA_SCHEMA.md`는 아직 `8`을 가리킨다.
- **[REVIEW NEEDED 2026-12-16 -> TASK-084]** 훈련 더미 프리팹이 5단계 묶음에서 `TrainingDummy_Lv1..10` 1:1로 바뀌었다. Zone 1 매니페스트는 27개에서 32개다. `PenFence_Lv1..5`와 케이지 등급은 그대로다. DataStore 스키마와 로컬라이징 키 수(`382`)는 바꾸지 않았다. `docs/ASSET_SPEC.md`는 아직 더미 5단계를 가리킬 수 있다.
  1. `resolveDummyPrefabName`은 `1..10`을 그대로 쓰고, `0` / 음수 / `NaN` / `Inf`는 `TrainingDummy_Lv1`, `11` 이상은 `TrainingDummy_Lv10`이다. 우리 울타리는 기존 2레벨당 1티어를 유지한다.
  2. 프리팹이 있으면 `{ anchored = false }`로 복제한다. `Humanoid`와 스크립트를 지우고, `Motor6D`가 있으면 `AnimationController` + `Animator`를 둔다. 뿌리와 `Post`만 고정하고 나머지 파트는 `Anchored = false`, `Massless = true`, 충돌 쿼리를 끈다. 발바닥은 `DummyAnchor` 높이에 맞춘다.
  3. 화이트박스 `HumanoidRootPart`의 `DummyAnchor` / `DummyUpgradeAnchor`는 남긴다. 피격 스핀 클립과 `Motor6D.Transform`은 `DummyPrefabVisual`이 있으면 그 모델을 돌린다. (`TASK-085`가 절차 스핀을 `Motor6D.C0`로 바꿨다.)
- **[REVIEW NEEDED 2026-12-16 -> TASK-085]** 훈련 더미 머리 위 간판·피격 스핀·등 칼집·자동 훈련 무기 그립. DataStore 스키마는 바꾸지 않았다. 로컬라이징 키 수는 `382` 그대로다. `docs/ASSET_SPEC.md` / `docs/GDD.md`는 아직 빌보드 간판과 `Motor6D.Transform` 피격 스핀을 가리킬 수 있다.
  1. `DummyUpgradeSign`은 앵커된 파트 `6.8×4×0.45`, 중심 `(lateral, 8.6, -dummyOffset)`이다. 바닥 기둥은 없다. 터레인 `deltaY`만큼 더미와 같이 움직인다. 주인 `SurfaceGui`는 `FixedSize` `560×320`, 방문자는 `560×260`이고 줄바꿈하지 않는다. 숙련 팝업은 `+1.4`에서 시작해 `1.4`만 오른다.
  2. 절차 피격 스핀은 `RenderStepped`에서 `Root` / `Waist` / `Neck` / `LeftShoulder` / `RightShoulder`의 `C0`만 돌린다. 클립이 재생되면 `C0`를 원래 값으로 되돌린다. 관절이 없는 `DummyPrefabVisual`은 피벗을 돌린다.
  3. `WeaponSheath` 기본값은 `CFrame.new(0.85, 0.72, 0.72) * CFrame.Angles(0, 0, math.rad(112))`이다.
  4. `shouldGripWeapon`은 케이지를 들면 항상 등이다. 그 외 PVP, 공격 중, 더미 자동 훈련 중 하나면 손이다. `session.dummyAutoTraining`은 저장하지 않는다. `SetDummyAutoTrain` 쿨다운은 `0.15`초이고, 켤 때는 자기 더미 `(autoRadius + 4)` 안이어야 한다. 끄기·`ExitDummyTrain`·케이지·리스폰·세션 종료가 끈다. `clearDummyAutoTraining`은 던전 입장에서 부를 수 있게 열어 두었고, 던전 어댑터는 이번 범위 밖이다.
- **[REVIEW NEEDED 2026-12-16 -> TASK-086]** 더미 피격은 3단계 모두 허리·가슴·머리가 기울지 않고 Yaw만 돈다. 간판 글자는 `480×300` `TextScaled`로 되돌렸다. `LobbyDummySignHeightY=12.5`가 더미 간판 중심 높이다. DataStore 스키마는 바꾸지 않았다. 로컬라이징 키 수는 `382` 그대로다.
  1. 3단계 피크는 하체 yaw `180`, 상체 yaw `360`, 팔 pitch `-120`이다. 관절 없는 `DummyPrefabVisual`도 yaw만 피벗한다.
  2. 주인·방문 간판 모두 `CanvasSize 480×300`이고 `TextWrapped = false`는 없다. 제목/레벨/버튼 최대 글자는 `44` / `38` / `36`이다.
  3. 저장된 `PlayerPlotTemplate`의 `DummyUpgradeSign`도 배치 때 Y만 `12.5`로 맞추고, 터레인 `deltaY`는 그대로 더한다. 판 높이 4라 바닥은 `Y=10.5`다.
- **[REVIEW NEEDED 2026-12-16 -> TASK-087]** 등 칼집·더미 정면·더미 전용 타격음. DataStore 스키마는 바꾸지 않았다. 로컬라이징 키 수는 `382` 그대로다. `docs/DATA_SCHEMA.md` §16 전투 키 목록에 `DummyHit`가 아직 없다. `TASK-085`에 적힌 `WeaponSheath` `(0.85, 0.72, 0.72)`는 아래 값으로 바뀌었다.
  1. `WeaponSheath` 기본값은 `CFrame.new(1.55, 0.85, 0.72) * CFrame.Angles(0, 0, math.rad(112))`이다. `WeaponGrip`은 그대로다.
  2. 더미 마운트는 `CFrame.lookAt`으로 `(0, mountY, 0)`을 본다. `generate_avatar` 정면(`+Z`)은 `FrontYawDeg` 기본 `180`(`math.pi`)을 더해 로비 중심을 향한다. 화이트박스 발은 `Z = -0.12`다.
  3. `SoundDataSheet` Id `34` `DummyHit`는 `Combat` / `World3D` / `rbxassetid://9118614058` / 볼륨 `0.72` / 피치 `1.35–1.52`이다. 더미 자동 훈련·로컬 예측·`targetKind = "Dummy"` 방송은 항상 이 큐를 쓴다. 치명타여도 `HitCrit`로 바꾸지 않는다. 스윙음은 그대로다.
- **[REVIEW NEEDED 2026-12-16 -> TASK-088]** 스튜디오 전용 치트가 2종에서 3종이 됐다. DataStore 스키마는 바꾸지 않았다. 로컬라이징 `382 -> 387` keys (`Cheat.SetGold.Name/Desc/P1/P2`, `Cheat.Result.GoldSet`).
  1. `SetGold` 파라미터 1은 골드 수량이다. 비어 있거나 숫자가 아니거나 음수·NaN·Inf·`1e250` 초과는 `InvalidParam`.
  2. 파라미터 2 기본값은 설정(`0` / `set` / `s`)이다. `0`도 그대로 기록한다. 추가(`1` / `add` / `a`)는 0보다 큰 수량만 `grantGold`로 더한다.
  3. 성공 코드는 `GoldSet`이고 상태 줄은 반영된 현재 골드를 보여 준다. 쿨다운은 `0.25`초. 스튜디오가 아니면 `NotAllowed`.
- **[REVIEW NEEDED 2026-12-16 -> TASK-089]** 빈 1F 플롯을 숨기고, 포획 케이지는 보스만 100% 떨어지게 바꿨다. DataStore 스키마는 바꾸지 않았다. 로컬라이징 키 수는 `387` 그대로다. `docs/GDD.md` / `docs/DATA_SCHEMA.md`는 아직 필드 몹 케이지 확률과 보스 `35%`를 가리킬 수 있다.
  1. 주인 없는 `Plot_01..12`는 `ServerStorage/WildHunterHiddenPlots`에 있다. `setPlotOwner`가 `userId > 0`이면 `Workspace.WildHunterLobby`로 올리고, 울타리 발자국 안의 다른 플레이어는 정면 광장 쪽으로 민다. `0`이면 우리·더미를 1단계로 되돌리고 다시 숨긴다. `getPlot`은 부모가 어디든 같은 모델을 반환한다.
  2. 복제된 `CaptureCage_G1..G5`의 이름은 `CaptureCage`다. 머리 위 `BillboardGui`는 `UDim2.fromScale(6.2, 2.2)`이고 이름·타이머·진행 바가 있다. `UI_Overhead`가 있으면 `StudsOffset (0, 1, 0)`이다. 클라이언트는 `0.25`초마다 `HatchPlacedAt` / `HatchReadyAt`으로 갱신한다. `TASK-082`의 `0.5`초 간격은 이 값으로 바뀌었다.
  3. `IsBoss = FALSE`인 `1, 2, 3, 11, 12, 13`은 `EggDropId`가 비어 있고 `EggDropChance = 0`이다. `101` Ash Wyvern는 `EggDropId = 503`, `EggDropChance = 1`이다. `rollMonsterDrops`는 `isBoss == true`가 아니면 시트에 확률이 있어도 케이지를 넣지 않는다.
- **[REVIEW NEEDED 2026-12-16 -> TASK-090]** 케이지 들기 포즈와 우리 보스 직립 배회. DataStore 스키마는 바꾸지 않았다. 로컬라이징 키 수는 `387` 그대로다. `docs/ASSET_SPEC.md` / `docs/GDD.md`는 이미 고정 들기 포즈를 가리킨다. 검증 직전 `LobbyDummySignHeightY`가 `10`으로 어긋나 있어 `TASK-086` 계약인 `12.5`로 되돌렸다.
  1. 케이지 용접은 `Head`가 아니다. `UpperTorso` 또는 R6 `Torso`는 `(0, 3.6, 0)`, `HumanoidRootPart`는 `(0, 4.6, 0)`. 스케일은 `0.65`. `Player_CarryCage_Idle` / `Walk`의 게시 `AnimationId`는 비어 있고, Studio는 `LocalMonsterKFS`의 상체 고정 키프레임을 쓴다. 걷기 상체는 대기와 같고 다리는 `0.68`초 루프다.
  2. 우리 보스는 `ScaleTo`하지 않는다. 피벗 오프셋을 항등으로 맞춘 뒤 원점에서 바운딩 박스를 재고, 발 오프셋과 `bodyRadius = max(1.5, max(X,Z) * 0.5 * 1.1)`을 저장한다. 리그면 루트만 고정한다. 배회 여백은 `bodyRadius + 2.5`. 보스 걷기 속도는 `3.2–5.0`, 보빙 진폭은 `0`.
  3. `resolvePenCompanionClips`는 보스 이동에 `Boss_AshWyvern_Walk` 다음 `Mob_R15_Move`, 대기에 `Boss_AshWyvern_Idle` 다음 `Mob_R15_Idle`을 둔다. 프리팹 이름이 `Boss_`로 시작하면 그 접두 클립을 사이에 넣는다. `Boss.model.json`의 해당 `AnimationId`는 원래 비어 있다.
- **[REVIEW NEEDED 2026-12-16 -> TASK-091]** 우리 울타리 10단계와 20스터드 출입. DataStore 스키마는 바꾸지 않았다. 로컬라이징 키 수는 `387` 그대로다. 비용·슬롯·골드 배율·부화 속도·더미 행은 그대로다. 만든 3D 메시는 `docs/prompts/CURSOR_MCP_PEN_FENCE_10TIERS.md` 쪽이다.
  1. `Pen` 레벨 `1..10`의 `PenPrefabName`은 `PenFence_Lv1..10`이다. `resolvePenTier`와 `resolvePenFencePrefabName`은 `1..10`으로 클램프한다. 접미 `_LvN`이 있으면 그 숫자를 `1..10`으로 자른다.
  2. 열린 문 `1, 2, 3, 4, 6, 7, 9`에는 `FenceLintel`이 없다. 아치 `5, 8, 10`은 문설주 높이 `22.5`, 인방 바닥 `Y = 20`, 인방 `CanCollide = false`다. 벽 높이는 `6.5`부터 `13.5`다.
  3. 조명은 울타리당 최대 4개이고 `Shadows = false`다. 파티클은 `PenFenceVfx`와 `BaseVfxRate`를 가진다. 줄인 효과는 스파크를 끄고 나머지 비율을 `0.25`로 둔다. `170`스터드 밖에서는 파티클과 조명을 끈다. 업그레이드 사운드·`VFX_Facility_Upgrade`는 `PenVisualTier`가 오를 때 그대로다.
- **[REVIEW NEEDED 2026-12-16 -> TASK-092]** 우리 보스 이동은 던전 보스 클립과 분리했다. DataStore 스키마는 바꾸지 않았다. 로컬라이징 키 수는 `387` 그대로다. `docs/ASSET_SPEC.md`는 우리 보스가 `Boss_AshWyvern_Idle` / `Walk`를 쓴다고 남아 있을 수 있다.
  1. `resolvePenCompanionClips`의 보스는 이동 `Boss_Pen_Walk` → `Mob_R15_Move`, 대기 `Boss_Pen_Idle` → `Mob_R15_Idle`만 반환한다. `Boss_AshWyvern_Walk` / `Idle`은 우리에서 재생하지 않는다. 던전 전투 클립 목록은 그대로다.
  2. `Boss.model.json`에 `Boss_Pen_Idle` / `Boss_Pen_Walk`의 `AnimationId`는 비어 있다. Studio 폴백은 곧은 상체(`UpperTorso` pitch `2..4`, roll `0`)와 옆구리 팔 스윙이다. `TASK-090` 3번의 우리 클립 순서는 이 값으로 바뀌었다.
- **[STUDIO ONLY 2026-12-16]** 훈련 더미 Lv1–2 재생성과 Lv1–10 `FrontYawDeg` / `VFX_Origin` / `UI_Overhead`는 place version 67에만 있다. `src/` 스키마·로컬라이징·DataStore는 바꾸지 않았다. 런타임은 이미 `FrontYawDeg`가 없으면 `FaceFrontAttachment.Position.Z > 0.05`일 때 180도를 쓴다.
- **[REVIEW NEEDED 2026-12-16 -> TASK-096]** Diablo HUD 순수 계약이 `UIThemeTokens` / `ResponsiveUiRules` / `DiabloHudRules`에 들어갔다. `docs/UI_GUIDELINES.md` §2·§6.3이 이미 그 레이아웃과 오브 색을 적고 있다. DataStore 스키마와 로컬라이징 키 수(`387`)는 바꾸지 않았다. 화면 배선은 `TASK-097`(로비·설정·Beasts·좌하단 스탯)과 `TASK-098`(하단 오브 HUD)이다.

- **[REVIEW NEEDED 2026-12-17 -> TASK-107]** 장비 UI 시각 오버홀. DataStore 스키마와 서버·`Shared/Rules`는 바꾸지 않았다. 티켓은 CSV를 건드리지 말라고 했지만 새 헤더 문구에 키가 필요해 `Equip.Section.Board`, `Equip.Section.TotalStats`, `Equip.Section.Bag`(EN+KO) 3개를 추가했다. 세트 보너스 UI(배지·스트립·SETS 푸터·setChanges 행)는 클라이언트에서 완전히 제거했다. 새 `UiSkinAssets` 레지스트리가 9-Slice 15종의 AssetId와 SliceCenter를 갖고, 스킨이 없으면 평면 채움으로 돌아간다. `docs/UI_GUIDELINES.md`에 스킨 규약을 반영해야 한다. Studio 실기 확인은 아직이다. Studio에서 `EquipmentHudController`가 로컬 200개 한도(`Out of local registers`)에 걸려, 파서 함수는 `do` 블록으로, 색은 `COLOR` 표로, UI 참조는 `ui` 표로 묶어 최상위 로컬을 줄였다(여유 약 16개). 이 파일에 최상위 로컬을 더 넣을 때는 `lune`의 `luau.compile`로 확인할 것.

### 6.4 Studio 실기 테스트 메모 / 미해결 이슈 / 다음 작업 큐
*(사용자가 Roblox Studio에서 확인한 피드백, 밸런스 조정 메모, 아직 티켓화하지 않은 다음 작업 후보를 기록합니다.)*

- `TASK-122`: 보스 양손 아령이 주먹 밖으로 보이고 컬 중에 손목 본을 따라가야 한다. KO 때 등이 바닥 아래로 묻히지 않고 누운 자세로 멈춰야 한다. 컷신 중 떠 있는 전리품 빌보드는 숨는다. 자동 훈련 나가기 버튼은 캐릭터 가슴이 아니라 노란 링과 하단 HUD 사이에 있어야 한다. 이번 세션에서는 Studio 플레이 확인을 하지 않았다.
- `TASK-121`: 보스 문턱에 들어서면 양손 아령이 `0.30s` 보이다가 사라지고, 얼굴이 잘리지 않은 `3.20s` 클로즈업 뒤에 문 상인방 밖이 아니라 보스 쪽으로 카메라가 돌아와야 한다. KO 뺑뺑이 별은 스킨 머리 위에 떠야 하고, 층 빌보드는 컷신 동안 안 보여야 한다. 아령의 물리 장착은 `TASK-122`에서 클라이언트 본 동기로 바뀌었다. 이번 세션에서는 Studio 플레이 확인을 하지 않았다.
- `TASK-120`: Studio Edit에서 저장한 클라우드 버전 78. `ServerStorage/Prefabs/Prop_GymDumbbell`(Handle, `GymPropGrip`)과 `Prop_GymBenchPress`(바닥 Y=0)가 있다. 클립은 `Boss_Gym_Idle_DumbbellCurl` `74300405366588`, `Boss_Gym_Idle_BenchPress` `135157438926600`, `Boss_Gym_Intro_Flex` `114998436495204`, `Boss_Gym_Defeat_FallBack` `124260347745807`. 이름 붙은 KeyframeSequence 사본은 `ServerStorage/GeneratedGymAnimations`. 플레이 모드 확인은 하지 않았다.
- `TASK-118`: 첫 입장 로딩 문구가 소리 다음에 `Loading UI assets (n/n)...` / `UI 리소스 로딩 중 (n/n)...`을 보여주고, 그 다음 애니메이션으로 넘어가야 한다. 스킬 창을 열면 배경 프레임이 노드보다 늦게 뜨지 않아야 한다. 로딩을 건너뛴 상태에서는 스킬 탭이 최대 1.5초 기다린 뒤 열리고, 그 사이에 닫거나 Gear/Craft로 바꾸면 창이 다시 열리면 안 된다. 이번 세션에서는 Studio 플레이 확인을 하지 않았다.
- `TASK-117`: 장비/야수 풀세이프 창을 닫으면 좌하단 숙련·골드가 다시 보여야 한다. 헌터 레벨이 낮으면 E/R(터치 Skill1/Skill2) 아이콘 위에 어두운 막과 `Lv.N`이 있고, 레벨이 오르면 막이 사라지며 반짝임과 `SkillUnlock`이 한 번 난다. 자동 훈련 중 더미 발밑 `Exit` / `나가기`를 누르면 훈련이 끝난다. 풀세이프 창이 열려 있으면 그 버튼은 숨는다. 이번 세션에서는 Studio 플레이 확인을 하지 않았다.
- `TASK-116`: Beasts/Cages 모달에서 탭 아이콘이 글자 위에 겹치지 않아야 하고, 골드 알약과 수입 내역 아이콘도 라벨과 떨어져 있어야 한다. 배치 카드는 한 줄과 `+Gold/s`가 잘리지 않고, 보관/가방 빈 칸은 행 끝에 한 칸만 남지 않는다. 부화 완료 칸은 진행 바 대신 초록 `READY!`다. 이번 세션에서는 Studio 플레이 확인을 하지 않았다.
- `TASK-114`: 우측 중앙 88×88 Beasts 버튼 하나만 남고, 케이지 가방 버튼은 없다. 배지는 가방 수(가득이면 빨강), 없으면 부화 완료 초록 점이다. 모달은 TopBar 아래 슬레이트 헤더와 Beasts/Cages 탭이다. 들기 바 왼쪽은 44×44 등급 케이지 아이콘이고 문구는 `Carrying: [{grade}] {name}`이다. 장비 창과 야수 창은 하나를 열면 다른 쪽이 닫힌다. HudIcons `115604129778515`, MonsterIcons `132524347497614`. 이번 세션에서는 Studio 플레이 확인을 하지 않았다.
- `TASK-112`: Studio F7에서 `Grant Boss Capture Cage`에 던전 Id `1`을 넣고 실행하면 로비에서 Ash Wyvern 포획 케이지(`503`)를 손에 든 상태가 되어야 한다. 이미 들고 있으면 실패하고 우리에 넣지 않는다. 없는 층이나 케이지가 없는 보스는 지급하지 않는다. 이번 세션에서는 Studio 플레이 확인을 하지 않았다.
- `TASK-111`: Studio 실기에서 확인할 것. PC 1080p는 터치 입력이어도 오른쪽 인스펙터가 보인다. 폰 크기(짧은 변 500px 이하)에서만 하단 바와 서랍이 나온다. Lv 1 신규 계정은 `Free SP: 1`, 헤더는 `SP: 1 / 1`이고 `+`가 눌린다. 모바일 빔은 허브와 노드 중심에 맞아야 하고, 서랍은 맨 아래 노드 라벨을 가리지 않아야 한다. 스킬 탭에서는 Gold/Bag 필이 숨고 Gear/Craft에서 돌아온다. 이번 세션에서는 Studio 플레이 확인을 하지 않았다.
- `TASK-110`: 스킬 탭은 스크롤 없이 5개 허브(Lv 1/5/10/15/35)와 13개 노드가 한 화면에 보인다. PC는 오른쪽에서 `-`/`+`로 임시 랭크를 바꾸고 `APPLY (N)`이 금색 테두리로 켜진다. 모바일은 노드를 눌러야 하단 서랍이 열리고, 빈 보드를 누르면 닫힌다. `RESET ALL`과 닫기/탭 전환의 미적용 초안은 확인 팝업이 있다. 던전 안에서는 상단 배너가 뜨고 변경 버튼이 꺼진다. 왼쪽 Skills 버튼 우측 상단 점은 찍을 수 있는 SP가 있을 때만 보인다. 이번 세션에서는 Studio 플레이 확인을 하지 않았다.
- `TASK-106`: 장비 창 순수 레이아웃은 TopBar 아래 84px에서 시작한다. 세트 보너스는 기본으로 꺼져 있고, 서버 `AutoEquipBest` 한 요청이 같은 무기 타입으로 14슬롯을 채운다. 장비 HUD는 아직 그 액션을 보내지 않으며 화면 좌표도 `TASK-107`에서 연결한다. Studio 플레이 확인은 이번 세션에서 하지 않았다.
- `TASK-105`: EquipIcons 페이지 1을 `135519797364552`로 다시 올렸다(33스프라이트, `1000`과 `1101..1104` 포함). 새 계정은 초보 대검 `1000`을 장착한 채 시작한다. 제작 탭에는 안 나오고, 필드/보스에서 떨어지지 않는다. 빈 세이브도 로드 시 같은 대검을 받는다. 이번 세션에서는 Studio 플레이 확인을 하지 않았다.
- `TASK-104`: 장비 버튼이 풀세이프 3열 창을 연다. AssetId는 `TASK-105`에서 `135519797364552`로 교체되었다. 골드·가방 `N / 200`, Equipment/Craft/Skills 색이 유지되고, 칸과 가방 타일은 1:1 아틀라스다. 창이 열려 있는 동안 좌측 레일, 좌하단 재화, 케이지 가방, Diablo 바, 터치 전투 패드, 던전 HUD, 야수 버튼이 숨고 설정 기어는 남는다. 닫기·ESC·바깥 클릭·리스폰이 속성을 끈다. Studio 플레이 확인은 이번 세션에서 하지 않았다.
- `TASK-096`: 레이아웃 상수만 바뀌고 클라이언트는 아직 옛 앵커를 읽는다. Studio에서 보면 상단 상태 카드 높이가 0이고, 오프라인 배너는 `y = 14`, 들기/더미 배너는 `y = 76`, 던전 좌상단 버튼은 `y = 78`, 전투 핫바는 `760×144`, 좌하단 골드 카드는 `260×164`, 우측 레일은 `88×88`이라 기존 3버튼이 눌려 보인다. 설정 기어와 Beasts의 실제 이동은 `TASK-097`, 오브 HUD는 `TASK-098`이다.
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
- `TASK-066`: Local Server에서 한 명이 B2 파티를 `생성`하면 다른 클라이언트(음수 `UserId` 포함)의 `참가`가 켜져야 하고, 입장 후 보스 타격 즉시 HP/스턴/넉다운/파츠 HUD가 갱신되어야 합니다. `C` 태클 키 문자열은 없습니다. Rojo 동기화 후에도 Studio에 둔 Animations/Prefabs 인스턴스가 지워지지 않아야 합니다.
- `TASK-067`: 평타 3타·풀차지·Skill2·Q가 빗나가면 HitEnd에 E/R/Q가 나가지 않고 리커버리까지 남습니다. 더미·필드 몹·보스·로비 대상에 맞으면 그 동작만 HitEnd에서 바로 캔슬됩니다. Skill1(E)은 빗나가도 HitEnd에 R/Q로 이어집니다. LeftShift 회피는 빗나가도 DodgeCancel에서 바로 나갑니다. 맞은 동작에서 캔슬로 넘어간 다음 동작이 빗나가면 그 동작은 다시 HitEnd 캔슬이 잠깁니다.
- `TASK-068`: 어픽스 굴림은 순수 규칙만 있습니다. Studio에서 장비 옵션이 보이려면 `TASK-069`의 스키마/제작/드랍 연결과 `TASK-073` UI가 필요합니다.
- `TASK-069`: 기존 세이브는 로드 시 v5로 올라가며 `UpperArm/LowerArm` 방어구는 `Belt/Bracers`, 착용 `EarringL`은 `Earring`으로 옮겨지고 `EarringR`은 해제만 됩니다(아이템은 인벤토리에 남음). 새로 제작·드랍한 장비는 `affixes`를 갖고, 장비 HUD는 `Belt/Bracers/Earring/Charm` 슬롯 키로 동작하지만 어픽스 표시·14슬롯 레이아웃은 `TASK-073`입니다. 방어/단계 스탯의 실제 전투·방치 효과는 `TASK-072` 전까지 수치만 계산됩니다. Studio에서 기본 치명타가 5%로 보이는지 확인하세요.
- `TASK-070`: 새 헌터는 E/R이 잠겨 있다. 스킬 탭에서 헌터 Lv.2에 스킬 포인트 1로 E를 열고, Lv.4에 R을 연다. 잠긴 동안 HUD·모바일 E/R은 어둡고 `Lv.2` / `Lv.4`가 보이며 입력이 나가지 않는다. E 랭크는 돌진 거리를, R 랭크는 타격 범위를 늘리고, 각각 쿨과 그 동작의 피해만 올린다. 장비 공격력·치명·공속은 스킬 트리로 오르지 않는다. 예전에 찍어 둔 스킬 랭크는 같은 번호의 새 노드로 읽힌다(포인트 환급 없음).
- `TASK-071`: 필드 몹을 잡으면 약 12%로 장비 1개가 떨어지고, 매직 파인드가 그 확률과 전설/신화 비중을 올린다(확률 상한 75%). 보스 처치 시 참가자마다 장비 2개가 확정으로 떨어진다. 무기+방어구+악세서리가 200개면 새 장비는 들어가지 않고, 포획 케이지와 재료는 그대로 받는다. 전설 이상 무기·방어구·악세서리는 1층 로비에 뜬다. 14슬롯 가방 UI는 `TASK-073`이다.
- `TASK-072`: 방어가 있는 장비는 맞는 피해가 `K=250`으로 줄고, Special 초과회복은 최대 HP의 25%까지 8초 보호막이 된다. 집중 Lv.3은 풀차지와 오버드라이브 피해 +10%. 이동속도 Lv.3은 로비·비전투·PVP 꺼짐에서 추가 +10%. 회피 Lv.3은 구른 뒤 1.5초 동안 이동 +15%이고, 구르기는 벽에 붙지 않아야 한다. 에너지 Lv.3은 전투 중 초당 2. 스킬 회복 Lv.3 Special은 맞는 동안 슈퍼아머(피해 85%). 우리 골드 Lv.5는 오프라인 상한 15시간. 더미 숙련 Lv.5는 1층 로비, PVP 꺼짐, 자기 훈련 더미 16스터드 안에서만 게이지 0으로 Special이 나간다. `TempShield` 숫자 HUD는 `TASK-074`이다.
- `TASK-073`: 장비 창 왼쪽은 공격/치명(MAX)/체력/방어(DR%)와 세트 2/4·4/4, 그 아래 7개 단계 스탯(파이프, `Lv.X/MAX`, 에메랄드 MAX, 초과 시 붉은 `+N 초과`)과 14칸 장착 슬롯이다. 칸을 누르면 검사만 되고, 해제 버튼이나 오른쪽 검사창의 장착/해제가 끼고 뺀다. 오른쪽은 `N / 200`(90% 호박색, 100% 붉음), 전체/무기/방어구/장신구 필터, 희귀 이하 분해(전체가 아닐 때 그 분류, 전체면 선택한 아이템 분류 한 번만)이다. 카드 클릭은 선택만 한다. 잠금이거나 장착 중이면 분해가 꺼진다. 가방이 가득 차면 토스트가 뜨고, 분해 성공은 개수와 골드를 보여 준다. 스킬 탭은 스킬 1(E), 스킬 2(R), 헌터 유틸리티로 나뉘고, 헌터 레벨이 부족하면 `헌터 Lv.X`가 보인다. 전투 HUD의 보호막 숫자는 `TASK-074`이다.
- `TASK-074`: Special 초과회복이 있으면 하단 핫바 바로 위에 청록 `보호막 +N`이 보이고, 0이 되면 사라진다. 핫바 크기와 우측 하단 터치 버튼은 그대로다. 필드 처치 시 무기·방어구·악세서리가 높은 등급부터 한 줄씩 뜨고, 보스 보상 토스트에도 같은 목록이 나온다. `droppedGear`가 있으면 예전 accessory 한 줄이 한 번 더 뜨면 안 된다. 에픽 이상이면 `희귀 장비 획득` 토스트(2.5초)가 뜨고, 가방이 가득 차면 `장비 가방 가득 참!`이 플로팅과 토스트에 보인다. 보스 보상 토스트가 떠 있는 동안에는 필드 토스트가 끼어들지 않는다.
- `TASK-075`: 보스 원은 높이 22 바위 벽으로 항상 막혀 있고, South/West/East 세 문만 통과할 수 있다. 봉인 전에는 세 문이 열려 있고, 봉인 중 문 밖으로 밀리면 가장 가까운 문 앞에 선다. 터레인 바닥이 없으면 Center 길 옆에 Left/Right 자갈길이 보인다. West/East 아치는 경기장 바깥을 향한다. South 게이트와 보스 안내 표지는 그대로다. 버프 제단 동작은 `TASK-079`.
- `TASK-076`: B1 필드는 입구에 몹이 없다. 팩 앵커 95스터드 안에 들어가면 그 반경의 팩이 나타난다. Center 팩 간격이 약 38스터드라 앵커 위에 서면 이웃 Center 팩도 같이 깨어나고, 입구 쪽 사이드 팩도 겹칠 수 있다. 165스터드 밖으로 나가 팩이 가만히 서면 모델이 풀로 돌아가고, 다시 다가가면 같은 HP로 깨어난다. 잡은 필드 몹은 리스폰하지 않는다. 왼쪽 길의 엘리트는 1.35배이고 이름 앞에 금색 `★ `가 붙으며, 처치 시 장비가 75% 상한 없이 굴려진다. 보스 처치 후 동작은 `TASK-077`.
- `TASK-077`: 보스 투기장에 들어가기만 해서는 세 문이 닫히지 않는다. 투기장 안의 사냥꾼이 보스 48스터드 안에 들어오면 그 순간 문이 닫히고 보스가 공격한다. 그 전에 투기장 안에서 먼저 때려도 문이 닫히고, 투기장 밖에서의 타격은 들어가지 않는다. 봉인 중 전원이 죽거나 나가면 보스가 스폰 자리로 즉시 돌아가 1인 풀피 `Idle`이 되고 문이 열린다. 보스를 잡으면 다시 나타나지 않고, 새 참가는 거절된다. 10초 뒤 케이지를 든 사람을 포함해 전원 로비로 돌아간다. 케이지 전용 짧은 자동 귀환은 없다. 10초 카운트 HUD는 `TASK-078`.
- `TASK-078`: B1은 `솔로 시작`만 있고, B2–B15는 `솔로 시작`과 `파티 시작`이 있다. 솔로로 들어간 파티 층은 왼쪽 위 `파티 공개`로 봉인 중에도 파티가 되며, 이후 `파티 공개중`이 보인다. 처치 후에는 그 버튼이 없다. 로비 선택창에서 각 열린 파티는 층 행 바로 아래에 `방장: 닉네임`, 인원, `참가`로 뜨고, 보스전 중이면 `보스전 중`이 붙는다. 보스 처치 후 상단 중앙에 `보스 처치! N초 후 마을로 귀환합니다`가 0.25초마다 줄고, 케이지를 들고 있으면 그 바 아래로 내려가며 보스 HUD는 숨는다. 우측 하단 터치 영역에는 버튼을 두지 않았다.
- `TASK-079`: 우측 길 중간 제단을 `E`로 한 번만 켤 수 있다. 켜면 크리스탈이 돌색으로 꺼지고, 그 인스턴스에 있던 헌터의 필드/보스 공격이 60초 동안 +25%, 이동이 +20%가 된다. 핫바 위 보호막 바 바로 위에 `제단 버프 공격+25% · 이속+20% (N초)`가 줄다가 사라진다. 죽거나, 로비로 나가거나, 다른 층으로 바꾸거나, 나중에 참가한 헌터는 버프가 없다. 로비 훈련 더미와 PVP 피해는 오르지 않는다. 우측 하단 터치 버튼과 겹치지 않는다.
- 로비 플롯 상수 `LobbyPlotSideLength=50`, `LobbyPlotDummyOffset=34`, `DummyAutoRadiusStuds=6`, `DummyExitOffsetRightStuds=8`는 2026-12-15 사용자 튜닝이었다. `TASK-080`이 이를 `50×100`, 중심 155, 더미 오프셋 59, 횡오프셋 12, 출구 -8로 대체했고, 사용자가 출구를 `-10`(로컬 x = +2)으로 확정했다.
- `TASK-080`: 플레이 전에 예전에 저장된 `ServerStorage.Prefabs.PlayerPlotTemplate`가 있으면 지워야 50×100 화이트박스가 다시 만들어진다. 그다음 Command Bar에서 `scripts/studio/generate_flat_terrain.luau`를 실행하면 흙 마당이 가로 44·세로 94, 더미 패드는 문 왼쪽이다. 접속·리스폰·던전 귀환은 훈련장 출구에서 자기 울타리를 본다. 오프라인 골드가 있으면 상단 토스트 대신 확인 모달이 한 번 뜬다. 다른 플레이어 간판은 멀리서도 보이고 클릭되지 않는다. 목각 인형 R15·궤도 공격은 `TASK-081`, 케이지 8큐·슬롯 잠금·타이머는 `TASK-082`.
- `TASK-081`: `PlayerPlotTemplate`를 지운 뒤 다시 플레이해야 R15 목각 더미가 생긴다. 머리 위 `Training Dummy` 글자는 없다. 링 안으로 들어가면 시계 방향으로 돌며 장착 무기 평타가 나가고, 더미는 1→2→3 피격 스핀을 한다. WASD는 무시되고 Space/점프로만 빠져나온다. 숙련 `+X`는 1초에 한 번, 타격음 없이 뜬다. 링은 훈련 중 호박색이었다가 나오면 시안으로 돌아간다. `Dummy_HitSpin_01..03` 클립이 없으면 관절 Transform으로 같은 동작을 한다.
- `TASK-082`: 우리에 케이지를 8개까지 둘 수 있다. 하나 부화해도 나머지 케이지는 같은 패드에 남고, 다음 케이지는 빈 패드를 채운다. 부화 중인 케이지 위에 이름과 남은 시간이 0.5초마다 줄고, 끝나면 `Ready` / `준비 완료`가 보인다. 이미 돌아다니던 동료는 케이지 부화나 우리·더미 업그레이드 때 줄 맞추기로 되돌아가지 않는다. 방금 부화해 우리에 나온 동료만 그 케이지 앞에서 걷기 시작한다.
- `TASK-083`: `PlayerPlotTemplate`를 지운 뒤 다시 플레이해야 링이 바닥에 붙고 땅 간판이 사라진다. 링 안으로 들어가면 카메라가 더미를 보고, Space나 터치 Jump로 나오면 플레이어를 다시 본다. 빠져나온 뒤 1초 안에는 링으로 다시 들어가지 않고, 누르고 있던 WASD가 캐릭터를 링 안으로 밀지 않아야 한다. 업그레이드 글자는 더미 머리 위에 떠 있고, 궤도 무기가 판을 뚫지 않는다. HUD에서 부화한 동료는 그 케이지 앞에서 걷기 시작한다.
- `TASK-084`: `ServerStorage`에 `TrainingDummy_Lv1`부터 `TrainingDummy_Lv10`이 있으면 더미 레벨과 같은 모델이 바닥에 붙는다. 팔다리는 고정되지 않아 맞으면 스핀한다. 프리팹이 없으면 흰 목각이 그대로 보인다. 업그레이드해도 머리 위 간판과 카메라 기준은 흰 더미의 `HumanoidRootPart`에 남는다.
- `TASK-085`: 더미 머리 위에 가로로 긴 남색 판이 떠 있고, 글자는 멀리서도 세 줄로 유지되며 줄바꿈되지 않는다. 맞을 때마다 목각이 눈에 띄게 한 바퀴 돈다. 등에 꽂힌 대검 끝이 땅에 닿지 않는다. 링 안에서 자동 훈련하면 무기가 손으로 오고, Space로 나오거나 케이지를 들면 다시 등으로 간다. PVP가 켜져 있으면 훈련을 끝내도 손에 남는다. 예전에 저장된 `PlayerPlotTemplate`에도 판을 붙여 두었으므로, 판만 보려면 템플릿을 지우지 않아도 된다.
- `TASK-086`: 더미는 맞을 때 뒤로 숙여지지 않고 곧게 선 채로 돈다. 우리·더미 간판 글자는 다시 크고 굵다. 더미 간판은 이전보다 높이 떠 있고, 저장된 플롯 템플릿이 있어도 그 높이로 맞춰진다.
- `TASK-087`: 등에 꽂힌 대검이 왼쪽 어깨 밖으로 치우치지 않고 등 한가운데에 걸쳐 있다. 훈련 더미 얼굴과 가슴판은 광장 `(0, 0, 0)`을 본다. 더미를 때리면 `HitLight`/`HitHeavy`/`HitCrit` 대신 짧은 나무 타격음(`DummyHit`)이 나고, 무기 스윙음은 그대로다. 같은 타격의 로컬 예측과 서버 방송이 겹쳐 두 번 나지 않아야 한다. 옆 플레이어는 3D 위치에서 그 소리를 듣는다.
- `TASK-088`: Studio에서 F7 치트 패널에 `골드 수량 변경`이 세 번째 카드로 보여야 한다. 수량만 입력하고 실행하면 그 골드로 바뀌고, 대상을 `1`로 두면 그만큼 더해진다. `0`으로 설정하면 골드가 0이 된다. 음수나 빈 칸은 거절된다. 스튜디오가 아닌 곳에서는 패널이 없다.
- `TASK-089`: 혼자 접속하면 자기 플롯만 보이고, 빈 슬롯의 울타리·더미·링·패드·간판은 없어야 한다. 다른 사람이 그 자리에 서 있으면 플롯이 나타날 때 정면 광장 밖으로 밀린다. 나가면 그 플롯이 다시 사라진다. 부화 중인 케이지 위에 이름, 남은 시간, 진행 바가 0.25초마다 줄고, 끝나면 초록 `Ready`와 가득 찬 바가 된다. 프리팹 케이지(`CaptureCage_G4` 등)도 같다. 필드 일반·엘리트 몹은 케이지를 떨어뜨리지 않고, Ash Wyvern만 매번 `503`을 떨어뜨린다. 새 플레이어는 여전히 케이지 0개로 시작한다.
- `TASK-090`: 케이지를 들면 머리 위에서 흔들리지 않고 양팔이 고정된 채 다리만 걷는다. Studio에서는 게시된 들기 모션 대신 로컬 키프레임이 재생된다. 우리 안 보스는 눕거나 벽에 끼지 않고 1.0배로 서서 천천히 걷는다. 작은 동료는 이전처럼 패드 위에서 살짝 뜬다. 더미 간판 중심은 `12.5`다.
- `TASK-091`: 우리를 올릴 때마다 울타리 프리팹이 `PenFence_Lv1`부터 `Lv10`까지 바뀐다. 프리팹이 없으면 화이트박스가 그 단계를 그린다. 1–4, 6, 7, 9단계는 문 위에 들보가 없고, 5·8·10단계는 바닥에서 20스터드 위에 아치가 있으며 그 아치는 충돌하지 않는다. 효과 줄이기를 켜면 스파크가 꺼지고, 멀리 있는 우리 불빛은 꺼진다.
- `TASK-092`: 우리 안 보스는 던전에서처럼 숙이거나 발톱을 들지 않는다. 허리는 곧고, 팔은 몸 옆에 늘어뜨린 채 천천히 걷는다. 던전 Ash Wyvern 공격 모션은 그대로다. Studio에서는 `Boss_Pen_Idle` / `Boss_Pen_Walk` 키프레임이 재생되고, 라이브 ID는 `Boss.model.json`에 나중에 넣는다.
- `TASK-093`: 부화 중인 케이지는 파츠가 늦게 복제돼도 머리 위 시간이 멈춘 채로 남지 않고 0.25초마다 줄어든다. 던전 안에서는 `우리에 넣기` / `가방에 보관` 바가 사라지고, 그 상태에서 서버에 보내도 프로필은 바뀌지 않는다. 로비로 돌아오면 바가 다시 보인다. 든 케이지는 손 위에 0.3스터드 더 낮게 붙는다. 자동 훈련 중 상단 배너는 없고, 시계 방향 궤도·숙련 `+X`·바닥 링·더미 카메라는 그대로다.
- `TASK-094`: 훈련 더미 얼굴은 광장 중심을 본다. `FrontYawDeg`가 있으면 그 각도를 쓰고, 없으면 머리 `FaceFrontAttachment`가 `-Z`면 0, `+Z`면 180, `+X`면 90, `-X`면 -90이다. 더미를 올리면 새 모델은 텍스처가 올라오기 전에는 보이지 않고, 준비되면 작게 나타났다 커진다. 울타리를 올리면 우리 전체를 덮는 구름이 터지고, 아치 단계는 높이 22까지 가린다.
- `TASK-095`: 로비 서버가 `SurfaceAppearance.ColorMap`을 읽다가 `lacking capability Plugin`으로 죽지 않는다. 더미 에셋 목록은 메시·텍스처 ID만 담고, 클라이언트는 `SurfaceAppearance` 인스턴스 자체를 프리로드한다.
- Studio place version `67` (2026-12-16): `TrainingDummy_Lv1`(민무늬 참나무 과녁)와 `TrainingDummy_Lv2`(밧줄·삼베 과녁)를 다시 만들어 `ServerStorage.Prefabs`에 넣었다. 10종 모두 `VFX_Origin` / `UI_Overhead`가 있고, `FaceFrontAttachment`가 `-Z`면 `FrontYawDeg=0`, `+Z`면 `180`이다. `+Z`는 Lv6·Lv7·Lv9·Lv10. 관절은 Motor6D가 아니라 AnimationConstraint라 `Motor6DCount`는 0이다. 피격 스핀 코드는 아직 Motor6D를 찾는다.
- Studio place version `68` (2026-12-16): `TrainingDummy_Lv5`를 나무 마네킹(가슴 과녁, 나무 관절, 가죽 패드, 청동 한쪽 어깨)으로 교체하고 높이 약 5.2에 나무 `Post`를 붙였다. `PrimaryPart.PivotOffset`은 10종 모두 항등이다. 정면 라인업에서 기존 `FrontYawDeg`(0 또는 180)가 이미 가슴/얼굴을 카메라로 향하게 해서 각도는 바꾸지 않았다. `CaptureCage_G1`~`G5`를 속이 빈 창살+받침대와 뼈 기둥·랜턴·자물쇠·뿔·해골·크리스탈로 만들어 `ServerStorage.Prefabs`에 넣었다. `CarryGrip`은 바닥, `UI_Overhead`는 꼭대기 +0.55다.
- Studio place version `69` (2026-12-16): `CaptureCage_G4` 한가운데의 시안 `RuneBelt` 평면을 지웠다. G1–G5 `CarryGrip`은 바운딩박스 바닥, `UI_Overhead`는 꼭대기 +0.55다. `TrainingDummy_Lv5` 머리는 눈·코·입 없는 원목 블록이고, 양팔은 골반 쪽으로 내려 둔 A-Pose다.
- Studio place version `69` (2026-12-16): `CaptureCage_G4` 한가운데의 시안 `RuneBelt` 평면을 지웠다. G1–G5 `CarryGrip`은 바운딩박스 바닥, `UI_Overhead`는 꼭대기 +0.55다. `TrainingDummy_Lv5` 머리는 눈·코·입 없는 원목 블록이고, 양팔은 골반 쪽으로 내려 둔 A-Pose다.
- `TASK-097`: 로비에는 던전 버튼이 없고, 설정 기어는 로블록스 탑바 바로 오른쪽에 있다. Beasts는 화면 오른쪽 중앙의 정사각 발바닥 버튼이고, 보관 케이지가 있을 때만 그 아래에 가방 개수가 나온다. 좌하단은 테두리 없는 숫자 3줄(친구 보너스는 0명이면 숨김, 숙련 `0%`, 골드 `0`)이다. 하단 중앙 오브·PVP는 아직 `TASK-098`.
- `TASK-098`: 하단 중앙은 HP 오브, 레벨 다이아몬드, 10칸 경험치, Q/E/R/Shift, 무기색 에너지 오브, 로비 원형 PVP다. 터치에서는 가운데 스킬 칸이 사라지고 오른쪽 6버튼에 같은 쿨이 보인다. 무기 1–4 키는 없다. 헌터 레벨 속성은 세션 시작과 경험치 지급 때 붙는다. 던전 층 속성은 `ActiveDungeonFloor`다.
- `TASK-099`: 설정 기어는 로블록스 탑바 높이 안에 44×44로 붙고 화면 한가운데로 떨어지지 않는다. HP/에너지 오브는 사각형으로 튀어나오지 않고 아래부터 원형으로 찬다. PVP는 에너지 오브 왼쪽 아래에 있고 화면 밖으로 잘리지 않는다. 아틀라스 AssetId가 있으면 기어, 좌측 레일, Beasts, 좌하단 3줄, Q/E/R/Shift, 모바일 6버튼에 스프라이트가 보인다. 쿨다운 숫자(`2.4s`)는 스킬 아이콘 위에 하얗게 보인다.
- `TASK-100`: 설정 기어 밑변은 `[Roblox]`/`[Chat]`과 같다(44×44, 아이콘 30). Beasts 발바닥은 64 그대로다. 하단 바는 양 오브 사이를 둥근 Deep Slate 판이 잇고, HP는 맞으면 잔상이 0.28초 남으며 수면 하이라이트가 출렁인다. 에너지가 가득 차면 Q 테두리가 숨쉰다. 좌측 레일 글자는 `Equipment`/`Craft`/`Skills`가 잘리지 않는다. 던전 `로비로`는 휴대폰에서 `[Roblox]` 아래에 있다. 우측 상단 기본 HP 바는 없다. 모바일 6버튼은 글자 없이 원형 아이콘이다.
- `TASK-101`: HP/에너지 수치가 그대로면 오브 수면이 멈춰 있다. 맞거나 차면 이징·잔상·테두리 맥박은 남는다. 경험치 10칸은 가로 줄무늬가 아니라 한 줄의 세로 금색 베벨이다. PC에서 Q와 쉬프트는 양 오브와 약 25px 간격이다. `Carrying: Wyvern Capture Cage`, `Place in Pen`, `Store in Bag`, `Returning to Lobby`가 휴대폰에서도 잘리지 않는다.
- `TASK-108`: 장비 창을 연 채 우리 골드·더미 숙련이 올라가도 Staged Skills와 가방이 맨 위로 돌아가지 않아야 한다. 스크롤바는 보이지 않고, 행 오른쪽 가장자리에 흰 줄이 깜빡이면 안 된다. 휴대폰에서 `TOTAL STATS`가 `[Inspector | All Stats]`와 겹치지 않고, 빈 칸의 `Necklace` / `Earring`이 잘리지 않으며, Staged Skills 왼쪽 색 막대는 둥근 행 안에 들어와야 한다. Studio 플레이 확인은 이번 세션에서 하지 않았다.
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
