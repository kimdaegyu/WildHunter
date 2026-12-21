# TASK-141 — Zone별 섬 윤곽과 수로 재설계

- **Owner** Codex
- **Recommended Model** `Codex`
- **Status** DONE. verify 828/828, BiomeShoreRules 12/12, EnvironmentRoutes 32/32.
- **Pillar** HackAndSlash
- **순서** [TASK-140](TASK-140.md) 완료 후 · [배경 개선 계획](../ENVIRONMENT_UPGRADE.md)

## 1. Goal
다섯 지역의 실제 육지와 물길 형태를 바꾸고 서버 이동 판정과 일치시킨다.

## 2. Scope & Files
- `src/ReplicatedStorage/Shared/Rules/LegoTerrainRules.luau`
- `src/ReplicatedStorage/Shared/Rules/BiomeShoreRules.luau`
- `tests/unit/LegoTerrainRules.spec.luau`
- `tests/sim/EnvironmentRoutes.spec.luau`
- `tests/unit/BiomeShoreRules.spec.luau`

### Out of Scope
기존 스폰 수·웨이포인트 이동, 아레나 크기, 통로 추가, Studio 배치 및 색상만 바꾸는 대체 구현. 공통으로 튜토리얼 변경, 전투 수치, UI 변경, 저장·Remote·데이터 시트 변경, HANDOFF 수정, 게시와 git push를 제외한다.

## 3. Reference
계획의 Zone별 설계표와 `assets/ZoneImage/Zone1.png`~`Zone5.png`. `FieldMobDomain`은 includeWalls=false로 같은 맵을 사용한다. `docs/kds-index.md`에서 이 작업에 직접 이식할 모듈은 없다.

## 4. Specification & Data Contracts
- `computeDungeonWalkableMap(layout,variant,includeWalls)` 시그니처 유지. 벽 생성 전에 `BiomeShoreRules.reshape(floor:number,variant:string,rects:{Rect}):{Rect}`로 정규화한다. Rect는 기존 Rect2D와 동일한 구조 타입으로 순환 require를 피한다. floor→EnvironmentRules.resolveBiomeId. 비정상 층·로비·튜토리얼은 원형 보존.
- 시안별로 양옆 섬의 외곽과 내부 수로를 모두 조정한다. 기본 단위는 각 레인 긴 구간의 Z 비율 0, 0.22, 0.5, 0.78, 1. 측면 외곽을 |x|=222에서 안쪽으로 깎는 초기값은 Z1 [14,4,4,14], Z2 [4,18,6,14], Z3 좌 [6,22,8,18] 우 [18,8,4,12], Z4 [20,4,20,4], Z5 [18,6,6,18] studs. 이미 잘린 섬은 기존 경계 안에서 조정한다. 짧은 구간을 기계적으로 4등분하지 않는다.
- 안쪽 윤곽은 계획의 수로별 확폭 위치에서 6~12 studs 후퇴한다. 시작/다리 접점·문·목표물의 보호 폭을 우선하고 `CANAL_MIN=22`를 지킨다. 원래 Bridge ID·진행축·중심, StartPlaza 및 9개 variant의 특징을 유지한다. 같은 높이의 판은 공통 변만 공유하도록 병합·분할한다. 짧은 노출 변과 내부 이음매의 벽, 막힌 문을 검사한다.
- 안전벽 생성, isWalkablePoint/clampToWalkable, 실제 육지 판과 몹 이동에 같은 결과를 공급한다. 새 맵에 맞게 기존 `computeDungeonPropPlacements`의 해안 샘플을 보정하되 최종 장식은 TASK-144가 맡는다. 예산이 부족하면 인접 단면을 병합한다. 안전벽 삭제 금지.

## 5. Acceptance Criteria
- [x] 동일 Classic 입력으로 각 Zone 대표 층을 비교할 때 육지 단면이 5종이다. 실제 15층에서 안쪽·바깥쪽 수변이 모두 달라지고 두 운하와 외곽 해자가 유지된다.
- [x] TASK-136 전 구간, 9×3 호환 조합, FieldMobDomain, 안전벽·지형 240 예산 통과. 기존 ID를 참조하는 테스트는 동등한 공간 판정으로 교체하고 근거를 기록한다.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` 종료 코드 0. 순수 모듈에 엔진 전역 접근 없음.

### 완료 기록
- 5개 Zone × 9개 variant × 3개 arena에서 시작 광장과 다리의 ID·경계 보존, 판 중복 없음, 추정치 240 이하를 검증했다. 분할 섬은 같은 섬의 외곽을 한 직선으로 합치고 수로 쪽 굴곡은 유지했다.
- 레인 하나가 여러 판으로 나뉘므로 단일 판의 끝과 고정 X값을 사용하던 검사를 같은 Z의 양쪽 물가, 외부에 노출된 변, 프롭 반경 안의 해안선으로 교체했다. 공통 변은 몹 여백 2.5에서도 통과하며 수로 틈은 통과하지 않는지 검사했다.
- 실제 15층 두 슬롯의 3개 경로와 문을 확인했다. LegoTerrainRules 60/60, FieldMobDomain 12/12. Studio 배치와 현장 시각 검수는 이번 범위에서 제외했다.

## 6. Handoff Prompt (Copy & Paste)
```text
Codex로 docs/tasks/TASK-141.md 한 장만 진행한다. docs/ENVIRONMENT_UPGRADE.md의 공통 계약과 선행 결과를 확인한다.
Scope & Files와 계약을 지키고 Out of Scope는 수정하지 않는다. 기존 작업을 보존한다. 다음 배치 티켓은 시작하지 않는다.
반복 확인은 powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter EnvironmentRoutes -SkipContentCheck 로 한다.
마지막에 powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 을 실행하고 종료 코드 0 여부, 테스트 수, 변경 파일과 남은 문제를 보고한다.
```
