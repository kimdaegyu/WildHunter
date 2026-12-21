# TASK-146 — 로비 광장·12개 진입로·화단 배치

- **Owner** Codex
- **Recommended Model** `Codex`
- **Status** TODO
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
- [ ] 12개 진입로 폭 ≥ 12, 최소 3가지 배치 조합, 모든 고형물과 펜·스폰·더미·통로 예약 구역 교차 0. 회전·음수 좌표와 반복 결과를 검사한다.
- [ ] 중앙 포털과 기존 판·펜 도면은 유지된다. 장식층은 최대 96개, 군집은 최대 12개다.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` 종료 코드 0. 순수 모듈에 엔진 전역 접근 없음.

### Codex 현장 확인
Codex가 Studio Edit에서 빌더를 두 번 실행해 중복 0을 확인한다. Play에서 빈 펜과 소유 펜, 포털 진입·복귀, 표지판·더미 접근, 카메라 가림과 화분 충돌을 비교한다. 자동 게시하지 않는다.

## 6. Handoff Prompt (Copy & Paste)
```text
Codex로 docs/tasks/TASK-146.md 한 장만 진행한다. docs/ENVIRONMENT_UPGRADE.md의 공통 계약과 선행 결과를 확인한다.
Scope & Files와 계약을 지키고 Out of Scope는 수정하지 않는다. 기존 작업을 보존한다. 명시된 Studio 검수 결과와 미확인 항목을 구분한다.
반복 확인은 powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter LobbyGarden -SkipContentCheck 로 한다.
마지막에 powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 을 실행하고 종료 코드 0 여부, 테스트 수, 변경 파일과 남은 문제를 보고한다.
```
