# TASK-146 — 로비 광장·12개 진입로·화단 배치

- **Owner** Codex
- **Recommended Model** `Codex`
- **Status** DONE. verify 827/827, LobbyGardenRules 4/4.
- **Pillar** HackAndSlash
- **순서** [TASK-145](TASK-145.md) 완료 후 · [배경 개선 계획](../ENVIRONMENT_UPGRADE.md)

## 1. Goal
중앙 분수에서 각 펜까지 포장과 식재가 자연스럽게 이어지도록 재구성한다.

## 2. Scope & Files
- `scripts/studio/build_lego_lobby.luau`
- `src/ReplicatedStorage/Shared/Config/EnvironmentProfiles.luau` (새 화분 프로필만)
- `src/ReplicatedStorage/Shared/Rules/LobbyGardenRules.luau`
- `tests/unit/LobbyGardenRules.spec.luau`
- `src/ServerScriptService/Server/Adapters/LobbyWhiteboxAdapter.luau`

### Out of Scope
12개 펜·더미·스폰의 원래 좌표 변경, 포털 작동 범위·분수 기능 변경, 던전 배치. 공통으로 튜토리얼 변경, 전투 수치, UI 변경, 저장·Remote·데이터 시트 변경, HANDOFF 수정, 게시와 git push를 제외한다.

## 3. Reference
`docs/references/environment-before/현재로비.png`, `LobbyLayoutRules.computeAllPlots`, TASK-127·128·133·143·145. `docs/kds-index.md`에서 이 작업에 직접 이식할 모듈은 없다.

## 4. Specification & Data Contracts
- `LobbyGardenRules.plan(config:LobbyLayoutRules.LobbyLayoutConfig):Garden`. `export type Garden = {patches:{GroundPatchRules.Patch},props:{Prop}}`, `export type Prop = {name:string,pose:SceneryBoxRules.Pose}`. 기존 plot 계산과 실제 더미/스폰을 예약한다. 중심 반경 75, 기존 경로 반경 73~106, 폭 12를 기준으로 삼는다.
- 각 경로 각도 θ=(i−1)×2π/12. 광장 접점은 폭 16~20의 부채꼴, 중앙부는 12의 통행 폭, 잔디 쪽은 둥근 마감과 흩어진 디딤석으로 펜 진입부까지 잇는다. 기존 직사각형 끝이 노출되지 않게 한다. 경계에는 원호·짧은 사선·비대칭 잔디 패치를 섞는다. 기존 내륜과 포털은 보존한다.
- 길 사이 θ+π/12를 기준으로 ① 낮은 원형 화분과 풀 ② 바위와 소나무 ③ 낮은 화단과 빈 시야를 교차한다. 반경 82~100에서 ±4 stud 변주한다. 기존 화로·깃발과 겹치면 다른 반경으로 이동한다. 화분은 기존 재질로 단순 조립하고 몸통 1박스만 적용한다. 새 고형물은 `src/ReplicatedStorage/Shared/Config/EnvironmentProfiles.luau`에 등록한다.
- TASK-143·145 공용 모듈로 한 번만 생성한다. `WildHunterLobbyMap` 재빌드 시 이전 맵 교체, 런타임은 PortalPreview 제거 및 실제 분수 1개 유지. 화단과 길이 Edit·Play에서 이중 생성되지 않게 한다. 다른 Workspace 모델과 펜을 정리 대상으로 잡지 않는다.

## 5. Acceptance Criteria
- [x] 12개 진입로 폭 ≥ 12, 최소 3가지 배치 조합, 모든 고형물과 펜·스폰·더미·통로 예약 구역 교차 0. 회전·음수 좌표와 반복 결과를 검사한다.
- [x] 중앙 포털과 기존 판·펜 도면은 유지된다. 장식층은 최대 96개, 군집은 최대 12개다.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` 종료 코드 0. 순수 모듈에 엔진 전역 접근 없음.

### Codex 현장 확인
Codex가 Studio Edit에서 빌더를 두 번 실행해 중복 0을 확인한다. Play에서 빈 펜과 소유 펜, 포털 진입·복귀, 표지판·더미 접근, 카메라 가림과 화분 충돌을 비교한다. 자동 게시하지 않는다.

### 완료 기록
- 반경 73~106, 폭 12의 기존 통행판과 바닥 쿼리를 유지했다. 광장 접점의 설계 폭은 19.6이다. 둥근 포장과 디딤석, 사선과 비대칭 잔디를 배치했다. 화분·소나무와 바위·낮은 화단이 각각 4군집이다.
- Studio Edit의 이전 충돌 모듈 캐시를 피하기 위해 동기화된 최신 모듈의 임시 복사본을 불러왔다. 최종 빌더를 두 번 실행해 매번 맵 1개, 분수 미리보기 1개, 통행판 12개, 비충돌 장식판 96개, 식재 12군집을 확인했다. 임시 복사본은 실행 후 제거했다.
- Play에서 소유 펜 1개와 빈 펜 11개의 표지판 표시 상태, 입구 시야, 표지판 앞 이동과 더미 훈련 진입·종료를 확인했다. 12개 진입로에서 입구·더미·두 표지판으로 보낸 광선 48개 중 식재에 막힌 것은 0개였다. 캐릭터는 화분 몸통 앞에서 멈췄고 낮은 화단은 통과했다.
- 중앙 포털로 B1F를 5회 왕복했다. 매번 기존 스폰(X 96, Z −2)으로 복귀했고, 마지막에 정원 1개, 미리보기 0개, 실제 분수와 진입 프롬프트 각 1개를 확인했다.
- `WildHunterLobbyMap` 기준 Edit에서 BasePart 1,273개, MeshPart 432개, 활성 광원 54개, 충돌 가능 파트 485개(장식 박스 199개), 활성 Texture 0개였다. Play 서버와 클라이언트에서 미리보기 제거 후 각각 1,263개, 426개, 54개, 482개(장식 박스 196개), 0개였다. 별도 런타임 분수와 펜은 이 집계에서 제외했다.
- 전체 검증 91개 파일 827/827 통과, 종료 코드 0. 모바일 성능·다인 플레이·연결 수 추적은 [TASK-149](TASK-149.md)에서 확인한다. Studio 게시와 git push는 하지 않았다.

## 6. Handoff Prompt (Copy & Paste)
```text
Codex로 docs/tasks/TASK-146.md 한 장만 진행한다. docs/ENVIRONMENT_UPGRADE.md의 공통 계약과 선행 결과를 확인한다.
Scope & Files와 계약을 지키고 Out of Scope는 수정하지 않는다. 기존 작업을 보존한다. 명시된 Studio 검수 결과와 미확인 항목을 구분한다.
반복 확인은 powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter LobbyGarden -SkipContentCheck 로 한다.
마지막에 powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 을 실행하고 종료 코드 0 여부, 테스트 수, 변경 파일과 남은 문제를 보고한다.
```
