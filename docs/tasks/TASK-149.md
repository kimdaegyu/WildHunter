# TASK-149 — 전후 화면·충돌·모바일 성능 통합 검수

- **Owner** Codex
- **Recommended Model** `Codex`
- **Status** TODO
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
- [ ] 통합 Lune 테스트가 15층별 경로·장식 개수·다리 축·박스 예약·물 레이어 계획을 함께 검증한다.
- [ ] 기존 지형 추정치와 추가 장식을 구분하고 예산 위반, 비정상 좌표, 중복 ID를 검출한다.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` 종료 코드 0. 순수 모듈에 엔진 전역 접근 없음.

### Codex 현장 확인
계획서의 현장 검수표를 모두 수행한다. B15F 왕관, 보스 전조·봉인, 4인 이동, 로비 왕복 5회, 효과 축소 전환, 낮은 그래픽에서의 깜박임을 포함한다. 확인하지 못한 항목은 완료로 표시하지 않는다.

## 6. Handoff Prompt (Copy & Paste)
```text
Codex로 docs/tasks/TASK-149.md 한 장만 진행한다. docs/ENVIRONMENT_UPGRADE.md의 공통 계약과 선행 결과를 확인한다.
Scope & Files와 계약을 지키고 Out of Scope는 수정하지 않는다. 기존 작업을 보존한다. 명시된 Studio 검수 결과와 미확인 항목을 구분한다.
반복 확인은 powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Environment -SkipContentCheck 로 한다.
마지막에 powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 을 실행하고 종료 코드 0 여부, 테스트 수, 변경 파일과 남은 문제를 보고한다.
```
