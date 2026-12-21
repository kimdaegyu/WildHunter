# TASK-137 — 환경 프리팹 실측과 변경 전 화면 기록

- **Owner** Codex
- **Recommended Model** `Codex`
- **Status** DONE. verify 804/804, EnvironmentProfiles 9/9, Studio 15컷.
- **Pillar** HackAndSlash
- **순서** [TASK-136](TASK-136.md) 완료 후 · [배경 개선 계획](../ENVIRONMENT_UPGRADE.md)

## 1. Goal
다리·게이트·프롭의 실제 크기와 충돌시킬 부위를 기록하고 비교용 화면을 확보한다.

## 2. Scope & Files
- `scripts/studio/inspect_environment.luau`
- `src/ReplicatedStorage/Shared/Config/EnvironmentProfiles.luau`
- `tests/unit/EnvironmentProfiles.spec.luau`
- `docs/references/environment-baseline/`

### Out of Scope
프리팹 수정·재업로드, 씬 저장, 실시간 배치 변경. 공통으로 튜토리얼 변경, 전투 수치, UI 변경, 저장·Remote·데이터 시트 변경, HANDOFF 수정, 게시와 git push를 제외한다.

## 3. Reference
`scripts/studio/normalize_env_prefabs.luau`, `assets/meshes/env/`, TASK-132~134. `docs/kds-index.md`에서 이 작업에 직접 이식할 모듈은 없다.

## 4. Specification & Data Contracts
- Codex가 Studio에서 읽기 전용으로 `ServerStorage.Prefabs.Environment`를 조사한다. Inspector는 scripts/studio에만 둔다. GLB 원본과 정규화 결과가 다르면 실제 복제본 기준으로 이름·pivot·로컬 축·경계·실측 근거를 남긴다. 측정 못한 값은 임의로 채우지 않는다.
- 순수 Config가 `export type Box = {x:number,y:number,z:number,w:number,h:number,d:number,yaw:number}`, `export type Profile = {boxes:{Box}, span:number?, deckWidth:number?, deckY:number?, yawFix:number?, endInset:number?}` 및 `get(name:string): Profile?`을 제공한다. 단위 studs, rad, pivot 기준 로컬 좌표. 모델 현재 크기를 1배로 정의한다.
- 다리 5종은 진행 방향을 로컬 Z로 맞추는 보정각, 상판 길이·폭·높이, 끝 기둥 보호 길이를 기록한다. 게이트 5종의 양 기둥, 나무 몸통, 바위, 바이옴 군집 4종, 화로·배너·토템·제단·분수·정자·운동기구 등 접근 가능한 고형 부분을 각각 1~3개 박스로 근사한다. 난간은 좌우 분리한다. 지붕·수관·문 구멍·상판 전체를 막지 않는다. 미대상 모델은 사유를 표로 남긴다.

## 5. Acceptance Criteria
- [x] 실제 resolver가 선택하는 5개 다리와 게이트 프로필이 존재하며 치수가 유한하고 양수다. deckY는 부호 허용, endInset은 0 이상 span/2 미만이다.
- [x] 프로필별 박스가 최대 3개이고 문 중앙이 비며 누락 이름은 nil이다. Config에서 Instance 접근 없음.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` 종료 코드 0. 순수 모듈에 엔진 전역 접근 없음.

### Codex 현장 확인
로비 Edit/Play와 B1·4·7·10·13F의 탑뷰 및 플레이 시점, B5F 세로 다리 근접 화면을 기록한다. 먼저 캐릭터가 서 있는 실제 층을 확인한다. 각 컷의 카메라 상대 좌표·FOV·해상도·그래픽 단계·부하 측정값을 baseline 폴더에 남긴다. 사용자 화면이 없는 Z4·5도 포함한다.

### 완료 기록
- [실측표 및 화면 15컷](../references/environment-baseline/README.md) · Studio 모델 31개 중 28개 프로필 등록. 원경 산맥 2개와 워프 도착판은 제외했다.
- 로비 Edit·Play와 B1·4·7·10·13F 두 시점, B5F 근접 화면을 확인했다. [B5F 세로 다리](../references/environment-baseline/b5-bridge.jpg)의 장식이 X축으로 돌아간 현상은 TASK-139·144의 확인 대상이다.
- 프리팹과 실시간 배치는 유지했다. 실제 충돌체 설치와 통과 검증은 TASK-145·149에서 진행한다.

## 6. Handoff Prompt (Copy & Paste)
```text
Codex로 docs/tasks/TASK-137.md 한 장만 진행한다. docs/ENVIRONMENT_UPGRADE.md의 공통 계약과 선행 결과를 확인한다.
Scope & Files와 계약을 지키고 Out of Scope는 수정하지 않는다. 기존 작업을 보존한다. 명시된 Studio 검수 결과와 미확인 항목을 구분한다.
반복 확인은 powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter EnvironmentProfiles -SkipContentCheck 로 한다.
마지막에 powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 을 실행하고 종료 코드 0 여부, 테스트 수, 변경 파일과 남은 문제를 보고한다.
```
