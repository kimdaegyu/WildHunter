# TASK-152 — 교량 단일화와 보스 관문 접합

- **Owner** Codex
- **Recommended Model** `Codex`
- **Status** DONE · verify.ps1 839/839 통과
- **Pillar** HackAndSlash

## 1. Goal
같은 횡단 구간에서 교량과 난간이 중첩되지 않게 하고 모든 보스 문의 축을 맞춘다.

## 2. Scope & Files
- Shared/Rules/{DungeonLayoutRules,LegoTerrainRules,EnvironmentPlacementRules}.luau, Server/Adapters/DungeonRuntimeAdapter.luau
- tests/unit/*{Terrain,Placement,Layout,Path,BridgeFit}Rules.spec.luau, tests/sim/EnvironmentRoutes.spec.luau

### Out of Scope
원본 프리팹 삭제, 보스 전투 규칙 변경 제외. 저장 데이터·보상·튜토리얼 변경, 게시, 커밋과 push, HANDOFF 수정 제외.

## 3. Reference
사용자 던전 캡처와 docs/ARCHITECTURE.md, TASK-149. docs/kds-index.md에서 직접 이식할 모듈 없음.

## 4. Specification & Data Contracts
- 바깥 슬래브와 물가 난간, 낙하 방지벽 유지. 안쪽 교량 메시·이중 바닥 및 난간 충돌체 중복 제거.
- BossWestBridge와 BossEastBridge의 z 중심은 arenaZ. 접합부 폭과 좌우 받침을 대칭화한다.
- computeArenaPerimeterSegments(layout, count?, height?, ...)의 벽 끝을 기둥 단면 안에 넣고 봉인 시 충돌 틈이 없도록 맞춘다. 기본 튜토리얼 폭 보존. 입구 안내판은 화로와 분리하고 문장·제단보다 높게 표지를 놓는다.

## 5. Acceptance Criteria
- 15층의 횡단로, 좌우 축, 벽·문 접점 및 통로·안전벽 검증.
- 순수 모듈 엔진 접근 없음. 전체 scripts/verify.ps1 종료 코드 0.

## 검수 기록
[Studio 1인 검수 및 캡처](../references/environment-followup/README.md)

## 6. Handoff Prompt (Copy & Paste)
```text
Codex로 docs/tasks/TASK-152.md 한 장만 구현한다.
Scope & Files와 계약을 준수하고 Out of Scope는 변경하지 않는다. 다른 작업은 보존한다.
powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 을 실행해 종료 코드와 테스트 결과, 변경 파일을 보고한다.
```
