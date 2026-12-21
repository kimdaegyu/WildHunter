# TASK-136 — 15개 층 이동 경로와 지형 예산 회귀 테스트

- **Owner** Cursor (Codex 검토)
- **Recommended Cursor Model** `Grok 4.7 High`
- **Status** DONE. verify 795/795, EnvironmentRoutes 32/32.
- **Pillar** HackAndSlash
- **순서** 첫 티켓. 현재 작업 종료 후 시작 · [배경 개선 계획](../ENVIRONMENT_UPGRADE.md)

## 1. Goal
B1F~B15F의 이동·생성 기준을 지형 수정 전에 고정한다.

## 2. Scope & Files
- `tests/sim/EnvironmentRoutes.spec.luau`

### Out of Scope
src 전체, Studio, 기존 테스트의 기대값 완화. 공통으로 튜토리얼 변경, 전투 수치, UI 변경, 저장·Remote·데이터 시트 변경, HANDOFF 수정, 게시와 git push를 제외한다.

## 3. Reference
`tests/unit/DungeonTableLoader.spec.luau`의 loadTables, `LegoTerrainRules.spec.luau`의 연결성 검사, TASK-130~132. `docs/kds-index.md`에서 이 작업에 직접 이식할 모듈은 없다.

## 4. Specification & Data Contracts
- 공개 API 변경 없음. 테스트 안에 `checkFloor(floor: number, originY: number): ()`와 `reachable(map: LegoTerrainRules.DungeonWalkableMap, from: DungeonLayoutRules.Vec3, to: DungeonLayoutRules.Vec3): boolean`을 둔다.
- 실제 5개 생성 테이블을 기존 loader로 읽는다. `computeFloorLayout(row.floor, y, 500, row)`에 해당하는 세 옵션을 넘기고 `computeDungeonWalkableMap(layout, row.layoutVariant, true/false)`를 비교한다. 층 번호와 슬롯 높이를 분리한다.
- 시작점에서 중앙→South, 좌측→leftElitePos→West, 우측→rightShrinePos→East를 각각 검사한다. 격자 간격 2 studs, 4방향 탐색, 양 끝은 인접한 유효 격자에 연결한다. 이동선 중점도 판정한다. 아레나 내부·다른 레인의 다리를 경유한 우회는 제외한다. 문은 바깥에서 중심까지 별도 검사한다. 맞닿은 두 판의 공통 변을 각 판별 margin으로 깎아 단절시키지 않는다.
- 기존 맵의 실패는 층·구간·좌표와 함께 기록하고 원인부터 확인한다. 기존 결함을 통과로 하드코딩하지 않는다. 의도된 수정이 필요하면 해당 회귀 케이스를 TASK-141에서 수정과 동시에 활성화한다.

## 5. Acceptance Criteria
- [x] 15개 층, 9개 variant, 3개 arena가 모두 포함된다. 슬롯 -500 및 -1500에서 XZ 결과와 벽 제외 맵이 일치한다.
- [x] 다리 한 곳을 통째로 뺀 음성 대조군에서 해당 경로가 끊긴다. 수로는 보행 불가이며 clamp 결과는 육지다. 기존 지형 추정치 ≤ 240을 지킨다.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` 종료 코드 0. 순수 모듈에 엔진 전역 접근 없음.

## 6. Handoff Prompt (Copy & Paste)
```text
Cursor / Grok 4.7 High로 docs/tasks/TASK-136.md 한 장만 진행한다. docs/ENVIRONMENT_UPGRADE.md의 공통 계약과 선행 결과를 확인한다.
Scope & Files와 계약을 지키고 Out of Scope는 수정하지 않는다. 기존 작업을 보존한다. Studio 작업은 하지 않는다.
반복 확인은 powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter EnvironmentRoutes -SkipContentCheck 로 한다.
마지막에 powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 을 실행하고 종료 코드 0 여부, 테스트 수, 변경 파일과 남은 문제를 보고한다.
```
