# TASK-154 — Zone 1~5 보스장 뒤 좌우 통로 연결

- **Owner** Codex
- **Recommended Model** `Codex`
- **Status** DONE · 코드 검증 통과
- **Pillar** HackAndSlash

## 1. Goal
B1~B15에서 보스장에 들어가지 않고 양쪽 통로 북단을 걸어서 오갈 수 있게 한다.

## 2. Scope & Files
- Shared/Rules/{LegoTerrainRules,EnvironmentPlacementRules,BridgeFitRules}.luau
- tests/sim/EnvironmentRoutes.spec.luau, tests/unit/{BridgeFitRules,EnvironmentPlacementRules}.spec.luau

### Out of Scope
Studio 플레이·캡처는 사용자 검수로 남긴다. 보스 진입·전투 및 기존 입구 변경 제외. 저장 데이터·보상·튜토리얼 변경, 게시, 커밋과 push, HANDOFF 수정 제외.

## 3. Reference
사용자 뒷길.png 캡처와 docs/ARCHITECTURE.md, TASK-149. docs/kds-index.md에서 직접 이식할 모듈 없음.

## 4. Specification & Data Contracts
- computeDungeonWalkableMap(layout,variant,includeWalls)는 전체 던전의 북단에 RearBridge 1개를 추가한다. Z는 -216부터 -168까지, X는 좌우 북단의 안쪽 해안선까지다. 실제 다리 재질과 충돌은 기존 Bridge 보행판으로 처리한다.
- 양쪽 접합부에서 안전벽과 장식을 비운다. 바깥 물가 난간과 B15 왕관 공간, 보스장 3개 입구는 유지한다.

## 5. Acceptance Criteria
- 15층 2개 슬롯에서 통로를 따라 보행 폭과 벽 간섭, 덱의 단일성, 왕관 이격, 기하 예산을 검사한다.
- 순수 모듈 엔진 접근 없음. 전체 scripts/verify.ps1 종료 코드 0.

### 검수 기록
- 전체 verify.ps1 종료 코드 0, 92개 파일 840/840 통과. 보스장과 시작 광장을 제외한 지도에서 15개 층 모두 뒷길로 엘리트 구역과 제단 사이를 이동할 수 있었다. 뒷길을 뺀 대조군은 모두 단절됐다.
- 북쪽 외곽 난간을 한 줄로 잇고 WideCenter 안쪽 해안선을 1스터드 조정해 기존 벽 길이와 파트 예산을 유지했다.
- 사용자 현장 확인 대상은 B5F·B13F 섬 연결부의 실제 캐릭터 통과와 B15F 왕관 주변의 시야다. Studio 플레이와 화면 캡처는 생략했다.

## 6. Handoff Prompt (Copy & Paste)
```text
Codex로 docs/tasks/TASK-154.md 한 장만 구현한다.
Scope & Files와 계약을 준수하고 Out of Scope는 변경하지 않는다. 다른 작업은 보존한다.
powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 을 실행해 종료 코드와 테스트 결과, 변경 파일을 보고한다.
```
