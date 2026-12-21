# TASK-139 — 다리 진행축과 양쪽 접합부 계산

- **Owner** Cursor (Codex 검토)
- **Recommended Cursor Model** `Grok 4.7 High`
- **Status** DONE. verify 812/812, BridgeFitRules 4/4.
- **Pillar** HackAndSlash
- **순서** [TASK-138](TASK-138.md) 완료 후 · [배경 개선 계획](../ENVIRONMENT_UPGRADE.md)

## 1. Goal
프리팹 치수와 실제 물길에 맞춰 다리 수량·간격·높이를 정한다.

## 2. Scope & Files
- `src/ReplicatedStorage/Shared/Rules/BridgeFitRules.luau`
- `tests/unit/BridgeFitRules.spec.luau`

### Out of Scope
기존 어댑터와 레거시 함수 교체는 TASK-144에서 진행. Studio·GLB 편집 제외. 공통으로 튜토리얼 변경, 전투 수치, UI 변경, 저장·Remote·데이터 시트 변경, HANDOFF 수정, 게시와 git push를 제외한다.

## 3. Reference
TASK-137 실측 Config, `LegoTerrainRules.computeBridgeDecorPlacements`, `computeDungeonWalkableMap`의 islands 함수. `docs/kds-index.md`에서 이 작업에 직접 이식할 모듈은 없다.

## 4. Specification & Data Contracts
- `export type Fit = {id:string,axis:"X"|"Z",x:number,z:number,y:number,yaw:number,scale:number,gapA:number,gapB:number}`. `fit(b:LegoTerrainRules.Rect2D,profile:EnvironmentProfiles.Profile,deckY:number,trimA:number,trimB:number):{Fit}`. trim은 진행축 min/max에서 잰 육지 중복 및 문 기둥 침범 길이다.
- StartWest/EastBridge, BossWest/EastBridge는 X축, Center/Left/Right의 North/SouthBridge는 Z축. 문자열 전체 ID로 매칭한다. 장변 추정 금지. TwinBridge의 비대칭 중심을 유지한다.
- `L=진행길이−trimA−trimB`, `W=가로폭`, `sMax=min(1.5,W/deckWidth)`, `n=max(1,ceil(L/(span*sMax)))`, `s=L/(span*n)`. s ≥ 0.75이고 상판 유효 폭 ≥ 12일 때만 n개 균등 배치. 각 중심은 min+trimA+(i−0.5)×L/n. `y=deckY−profile.deckY*s`, `yaw=yawFix+(X면 π/2, Z면 0)`. gapA/B는 각각 전체 구간의 앞뒤 남은 길이로 정확히 맞으면 0.
- 너무 짧거나 폭이 좁으면 빈 목록으로 낮은 접속판을 요청한다. 0·NaN·무한 치수, 음수 trim, 미등록 id, Bridge 외 형식, 프로필 누락값도 빈 목록. 양단 기둥 중복 방지는 TASK-144가 endInset과 실측 박스로 처리한다.

## 5. Acceptance Criteria
- [x] 폭 36·길이 22의 CenterNorthBridge와 폭 28·길이 22의 LeftSouthBridge가 Z로 놓인다. 시작 다리, 짧은 보스 연결부, 트림 비대칭, 잘못된 입력을 검증한다.
- [x] 5개 프로필과 실제 15개 층에서 상판 끝 오차 ≤ 0.05 stud, 구간 침범 0, XZ 회전 및 음수 pivot 보정을 검사한다. 긴 시작 다리가 모두 빈 결과로 빠지면 실패한다.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` 종료 코드 0. 순수 모듈에 엔진 전역 접근 없음.

## 6. Handoff Prompt (Copy & Paste)
```text
Cursor / Grok 4.7 High로 docs/tasks/TASK-139.md 한 장만 진행한다. docs/ENVIRONMENT_UPGRADE.md의 공통 계약과 선행 결과를 확인한다.
Scope & Files와 계약을 지키고 Out of Scope는 수정하지 않는다. 기존 작업을 보존한다. Studio 작업은 하지 않는다.
반복 확인은 powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter BridgeFit -SkipContentCheck 로 한다.
마지막에 powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 을 실행하고 종료 코드 0 여부, 테스트 수, 변경 파일과 남은 문제를 보고한다.
```
