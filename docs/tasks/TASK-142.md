# TASK-142 — 15개 층의 길·노견·광장 패턴 생성

- **Owner** Cursor (Codex 검토)
- **Recommended Cursor Model** `Grok 4.7 High`
- **Status** DONE. verify 832/832, BiomePathRules 4/4.
- **Pillar** HackAndSlash
- **순서** [TASK-141](TASK-141.md) 완료 후 · [배경 개선 계획](../ENVIRONMENT_UPGRADE.md)

## 1. Goal
다섯 시안의 길과 가장자리를 얇은 표면 조각으로 변환한다.

## 2. Scope & Files
- `src/ReplicatedStorage/Shared/Rules/BiomePathRules.luau`
- `tests/unit/BiomePathRules.spec.luau`

### Out of Scope
어댑터, 다리·게이트 위치 수정, 길 자체의 물리 충돌. 공통으로 튜토리얼 변경, 전투 수치, UI 변경, 저장·Remote·데이터 시트 변경, HANDOFF 수정, 게시와 git push를 제외한다.

## 3. Reference
TASK-138, 141 및 계획의 층별 포장표. `DungeonLayoutRules.sampleLanePoint`와 실제 맵의 Bridge 중심을 참조한다. `docs/kds-index.md`에서 이 작업에 직접 이식할 모듈은 없다.

## 4. Specification & Data Contracts
- `plan(layout:DungeonLayoutRules.FloorLayout,map:LegoTerrainRules.DungeonWalkableMap):{GroundPatchRules.Patch}`. 입력을 수정하지 않는다. 길을 시작 광장·다리 착지점, 좌우 목표물, 보스 문 앞 순으로 연결한다. Center는 최단선 유지. 물 위 구간과 출발판은 기존 데크에 넘긴다. 섬이 분할된 층은 각 연결 다리의 양 끝을 반드시 경유한다.
- 길의 기준 폭은 Z1~5 순서로 14/12/14/16/14 studs. 외측 레인에서 착지점과 목표물 사이 1/3, 2/3 지점의 가로 변위는 진행 방향 바깥쪽 기준 Z1 (+10,−6), Z2 (−8,+12), Z3 좌 (+12,−10) 우 (0,+6), Z4 (+8,+8), Z5 (+12,+4). 폭 확보가 안 되면 변위를 반감 후 0까지 줄이고 안전한 중심선을 우선한다.
- layer 1은 폭+4의 흙·이끼·암반·서리 노견, layer 2는 길, layer 3은 원형 합류부·잘린 모서리·불규칙 패치다. 지형 바탕 Y는 `dungeonSurface(originY,"Island").topY`. 충돌하는 동일 층 면은 끝단 절단 또는 높이가 다른 연결 조각으로 정리한다. 길을 따라 규칙적으로 작은 판을 뿌리지 않는다.
- 조각을 육지 rect 합집합으로 제한한다. 각 변·중앙선을 1 stud 이하로 검사하고 내부 수로 구멍도 제외한다. 아레나·룬·Bridge·StartPlaza와 겹치는 부분은 잘라낸다. 필요하면 길을 나누고 선택 패치부터 줄인다. 층당 최대 72개. invalid map에는 빈 목록.

## 5. Acceptance Criteria
- [x] 15개 층 모두 좌·중·우 포장이 있고 물·룬·다리 위 장식 0개, 같은 입력의 결과가 동일하다. 각 지역에 2종 이상 도형과 3개 높이가 있다. 진행 방향을 따라 좁은 길로만 이동을 강제하지 않는다.
- [x] B5·13F 분할 섬, B7·11F 굴곡, B4·9F 문 오프셋에서 길이 육지 끝과 1 stud 이내로 연결된다. 동일 층 중복 면과 예산 초과가 없다.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` 종료 코드 0. 순수 모듈에 엔진 전역 접근 없음.

### 완료 기록
- `BiomePathRules.plan`이 시작 광장·다리 착지점, 좌우 목표물, 보스 문 앞을 층당 최대 72개의 얇은 조각으로 잇는다. Center는 X 직진이고, 외측 레인은 시안별 1/3·2/3 변위를 쓰되 폭이 안 들어가면 절반 뒤 0으로 줄인다.
- 물 위 구간·출발판·다리·아레나·룬은 기존 데크에 남긴다. 분할 섬은 연결 다리 양 끝을 경유하고, 같은 층 면이 겹치면 끝단을 자르거나 장식을 뺀다.
- Studio 배치와 렌더링은 TASK-143 범위다.

## 6. Handoff Prompt (Copy & Paste)
```text
Cursor / Grok 4.7 High로 docs/tasks/TASK-142.md 한 장만 진행한다. docs/ENVIRONMENT_UPGRADE.md의 공통 계약과 선행 결과를 확인한다.
Scope & Files와 계약을 지키고 Out of Scope는 수정하지 않는다. 기존 작업을 보존한다. Studio 작업은 하지 않는다.
반복 확인은 powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter BiomePath -SkipContentCheck 로 한다.
마지막에 powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 을 실행하고 종료 코드 0 여부, 테스트 수, 변경 파일과 남은 문제를 보고한다.
```
