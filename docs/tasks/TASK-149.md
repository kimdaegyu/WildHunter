# TASK-149 — 전후 화면·충돌·모바일 성능 통합 검수

- **Owner** Codex
- **Recommended Model** `Codex`
- **Status** REVIEW · [TASK-148](TASK-148.md) 수면 재검수 통과. 4인 테스트는 사용자 요청으로 보류. [남은 현장 검수](../ENVIRONMENT_REVIEW.md#remaining)
- **Pillar** HackAndSlash
- **순서** [TASK-148](TASK-148.md) 완료 후 · [배경 개선 계획](../ENVIRONMENT_UPGRADE.md)

## 1. Goal
로비와 다섯 지역을 같은 구도에서 비교하고 이동·전투·성능을 확인한다.

## 2. Scope & Files
- `docs/ENVIRONMENT_REVIEW.md`
- `docs/references/environment-after/`
- `tests/sim/EnvironmentRoutes.spec.luau`
- `scripts/studio/inspect_environment.luau`

### Out of Scope
신규 기능·자산·UI 추가, 검수 실패를 숨기는 허용치 완화, 기존 장면 덮어쓰기. 공통으로 튜토리얼 변경, 전투 수치, UI 변경, 저장·Remote·데이터 시트 변경, HANDOFF 수정, 게시와 git push를 제외한다.

## 3. Reference
`docs/references/environment-baseline/`의 카메라·비용과 계획서의 검수표. `docs/STUDIO_SMOKE_CHECKLIST.md`의 이동·전투 흐름. `docs/kds-index.md`에서 이 작업에 직접 이식할 모듈은 없다.

## 4. Specification & Data Contracts
- Codex가 baseline과 동일한 기기·해상도·그래픽·카메라·층·인원 조건을 맞춘다. Inspector에 `count(root:Instance):{parts:number,meshes:number,colliders:number,lights:number,flowTextures:number}`를 추가한다. 서버와 클라이언트 집계를 구분한다.
- 로비와 15개 층의 결과를 각 행에 PASS/FAIL/미확인으로 작성한다. 상대경로로 전후 캡처, 재현 절차, 비용, 실패 시 수정 담당 티켓을 연결한다. 6개 대표 장소는 탑뷰·플레이 시점을 한 쌍으로 둔다. 다리는 B5·B13F 및 각 Zone의 대표 접합부, 물은 0초와 5초를 추가한다.
- 텍스처·콜라이더·네트워크 갱신은 실제 Play 상태에서 확인한다. 모바일 시뮬레이터는 실기기와 구분한다. 미측정 수치는 추정치로 채우지 않는다. 이슈가 남으면 REVIEW로 두고 해당 티켓을 재개한다.

## 5. Acceptance Criteria
- [x] 통합 Lune 테스트가 15층별 경로·장식 개수·다리 축·박스 예약·물 레이어 계획을 함께 검증한다.
- [x] 기존 지형 추정치와 추가 장식을 구분하고 예산 위반, 비정상 좌표, 중복 ID를 검출한다.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` 종료 코드 0. 순수 모듈에 엔진 전역 접근 없음.

### Codex 현장 확인
계획서의 현장 검수표를 모두 수행한다. B15F 왕관, 보스 전조·봉인, 4인 이동, 로비 왕복 5회, 효과 축소 전환, 낮은 그래픽에서의 깜박임을 포함한다. 확인하지 못한 항목은 완료로 표시하지 않는다.

### 검수 기록
- 2026-12-21 전체 92개 파일 837/837 통과, 종료 코드 0. [보고서](../ENVIRONMENT_REVIEW.md)에 로비·15층의 비용과 판정, 대표 6곳의 전후 화면, 보행·전투·저화질 녹화와 성능 자료를 연결했다.
- [x] 로비와 15층의 흐름 Texture, 4개 타일 이음, 5초 이동, 효과 축소·복원과 서버 측 갱신 여부를 [재검수](../ENVIRONMENT_REVIEW.md#water)했다.
- [x] 1인 Play에서 캐릭터 복제본으로 150구간을 검사했다. 첫 시도 146구간 통과, B5F·B13F의 4구간은 다리 중앙으로 경로를 바꿔 통과했다. 장식판 588개의 속성과 하부 충돌체를 표본 검사했다.
- [x] B1F 장애물 앞 입력, B1F·B15F 전조와 봉인, B15F 왕관과 같은 방 리셋을 확인했다. 로비 5회 왕복을 반복해 복귀 직후 효과 파트 2개가 사라지고 이후 전체 인스턴스 수가 유지되는 것을 확인했다.
- [ ] 4인 동시 이동·문 통과는 사용자 요청으로 보류했다.
- [ ] 전 층 실제 플레이어의 목표물 상호작용과 연속 이동, 돌진 발동 중 충돌, 흑백 식별과 표본 밖의 깜박임, Studio 전체 연결 수, 실기기·동일 조건의 지형 개선 전후 성능 비교가 남았다.

## 6. Handoff Prompt (Copy & Paste)
```text
Codex로 docs/tasks/TASK-149.md 한 장만 진행한다. docs/ENVIRONMENT_UPGRADE.md의 공통 계약과 선행 결과를 확인한다.
Scope & Files와 계약을 지키고 Out of Scope는 수정하지 않는다. 기존 작업을 보존한다. 명시된 Studio 검수 결과와 미확인 항목을 구분한다.
반복 확인은 powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Environment -SkipContentCheck 로 한다.
마지막에 powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 을 실행하고 종료 코드 0 여부, 테스트 수, 변경 파일과 남은 문제를 보고한다.
```
